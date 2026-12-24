class_name CircuitElement
extends RefCounted
## One primitive element of the electrical network.
##
## Component models (resistor, LED, Arduino pin...) are expanded into these
## primitives by [NetBuilder]. The solvers only know primitives, which keeps the
## numerical code independent from the component library.
##
## Sign convention: [member i] is the current that flows from node [member a]
## to node [member b] THROUGH the element. [member v] is V(a) - V(b).

enum Kind {
	RESISTOR,        ## ohms = value
	VSOURCE,         ## ideal source, a = plus. Adds one MNA branch current
	VSOURCE_R,       ## source with series resistance r, solved as Norton equivalent
	ISOURCE,         ## value amps flowing a -> b inside the source
	CAPACITOR,       ## value farads, backward-Euler companion model
	INDUCTOR,        ## value henries, backward-Euler companion model
	DIODE,           ## a = anode, b = cathode. Shockley + optional breakdown
	BJT,             ## a = collector, b = base, c = emitter. Ebers-Moll transport form
	MOSFET,          ## a = drain, b = gate, c = source. Level-1 square law
	REGULATOR,       ## a = in, b = out, c = gnd. Linear / buck / boost
	LIMITED_SOURCE,  ## bench supply with CV / CC crossover
	AC_SOURCE,       ## phasor domain: value Vrms, phase degrees, series r
	AC_LOAD,         ## phasor domain: series r + jx
}

enum Domain { DC, AC, ANY }
enum RegMode { LINEAR, BUCK, BOOST }

const VT := 0.025852          ## thermal voltage at 300 K
const GMIN := 1e-12

var kind: Kind
var domain: Domain = Domain.DC
var owner_id := ""            ## component instance id, for diagnostics
var tag := ""
var a := -1
var b := -1
var c := -1
var value := 0.0
var r := 0.0
var x := 0.0                  ## reactance (AC_LOAD)
var phase := 0.0              ## degrees (AC_SOURCE)
var enabled := true
var changed := true           ## parameters changed since last solve

# Nonlinear model parameters
var i_sat := 1e-14
var n_ideality := 1.0
var v_breakdown := 0.0        ## 0 = no breakdown modelled
var polarity := 1.0           ## +1 NPN / NMOS, -1 PNP / PMOS
var beta_f := 200.0
var beta_r := 2.0
var v_threshold := 2.0
var k_gain := 0.5
var v_dropout := 1.5
var i_limit := 1.0
var efficiency := 0.9
var reg_mode: RegMode = RegMode.LINEAR
var cc_mode := false          ## LIMITED_SOURCE / REGULATOR in current limit

# Periodic waveform attached to a source. Empty = plain DC value.
# {type: "pwm"|"sine"|"square"|"triangle", freq, duty, hi, lo, amp, offset}
var wave: Dictionary = {}

# Dynamic state
var v_prev := 0.0             ## capacitor voltage at previous accepted step
var i_prev := 0.0             ## inductor current at previous accepted step
var _v1 := 0.0                ## junction voltage of last Newton iteration
var _v2 := 0.0

# Results
var v := 0.0
var i := 0.0
var p := 0.0
var ib := 0.0                 ## base current (BJT) / input current (REGULATOR)
var v_im := 0.0               ## imaginary parts, phasor domain only
var i_im := 0.0
var v_rms := 0.0
var i_rms := 0.0


func set_value(nv: float) -> void:
	if value != nv:
		value = nv
		changed = true


func set_source(nv: float, nr: float) -> void:
	if value != nv or r != nr:
		value = nv
		r = nr
		changed = true


func set_enabled(on: bool) -> void:
	if enabled != on:
		enabled = on
		changed = true


func set_wave(w: Dictionary) -> void:
	if wave != w:
		wave = w
		changed = true


func set_impedance(nr: float, nx: float) -> void:
	if absf(r - nr) > 1e-6 * maxf(1.0, absf(nr)) or absf(x - nx) > 1e-6 * maxf(1.0, absf(nx)):
		r = nr
		x = nx
		changed = true


func is_nonlinear() -> bool:
	return kind == Kind.DIODE or kind == Kind.BJT or kind == Kind.MOSFET \
		or kind == Kind.REGULATOR or kind == Kind.LIMITED_SOURCE


func is_reactive() -> bool:
	return kind == Kind.CAPACITOR or kind == Kind.INDUCTOR


## Instantaneous value of an attached waveform.
func wave_at(t: float) -> float:
	var f: float = wave.get("freq", 1.0)
	var ph := fposmod(t * f, 1.0)
	match wave.get("type", ""):
		"pwm":
			return wave.hi if ph < float(wave.duty) else wave.lo
		"sine":
			return float(wave.offset) + float(wave.amp) * sin(TAU * ph)
		"square":
			return float(wave.offset) + (float(wave.amp) if ph < float(wave.get("duty", 0.5)) else -float(wave.amp))
		"triangle":
			return float(wave.offset) + float(wave.amp) * (4.0 * ph - 1.0 if ph < 0.5 else 3.0 - 4.0 * ph)
	return value


func save_dynamic() -> Array:
	return [v_prev, i_prev, _v1, _v2, value, cc_mode]


func load_dynamic(s: Array) -> void:
	v_prev = s[0]
	i_prev = s[1]
	_v1 = s[2]
	_v2 = s[3]
	value = s[4]
	cc_mode = s[5]
