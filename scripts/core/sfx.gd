extends Node
## Autoload "Sfx": plays sounds and turns simulation events into audio.
## Every relay, breaker or motor sound originates from a model event or value.

const DIR := "res://assets/audio/"
const LOOPS := ["tone_1k", "pc_fan", "psu_fan", "motor_small", "motor3", "mains_hum", "ambience", "belt"]
const EVENT_SOUND := {"relay": "relay", "contactor": "contactor", "breaker": "breaker", "switch": "switch", "button": "button",
	"knob": "knob", "estop": "estop", "placed": "place", "inserted": "insert", "wire": "wire"}

var _streams := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _ui: Array[AudioStreamPlayer] = []
var _next := 0
var _next_ui := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for k in 14:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Sfx"
		p.unit_size = 1.6
		p.max_distance = 22.0
		add_child(p)
		_pool.append(p)
	for k in 6:
		var p := AudioStreamPlayer.new()
		p.bus = "Ui"
		add_child(p)
		_ui.append(p)


func stream(n: String) -> AudioStream:
	if not _streams.has(n):
		var path := DIR + n + ".wav"
		if not ResourceLoader.exists(path):
			push_error("Missing sound '%s'" % n)
			_streams[n] = null
			return null
		var s: AudioStreamWAV = load(path)
		if n in LOOPS:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		_streams[n] = s
	return _streams[n]


func play_at(n: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	var s := stream(n)
	if s == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = s
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func ui(n: String, db := 0.0, pitch := 1.0) -> void:
	var s := stream(n)
	if s == null:
		return
	var p := _ui[_next_ui]
	_next_ui = (_next_ui + 1) % _ui.size()
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func typing() -> void:
	ui("key%d" % randi_range(1, 4), -6.0, randf_range(0.94, 1.06))


## Creates a looping emitter below a parent node.
func loop_at(n: String, pos: Vector3, parent: Node, db := 0.0, unit := 2.0, bus := "Sfx") -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(n)
	p.bus = bus
	p.volume_db = db
	p.unit_size = unit
	p.max_distance = unit * 5.0
	p.set_meta("n", n)
	parent.add_child(p)
	p.position = pos
	p.autoplay = true
	if p.is_inside_tree():
		p.play(randf() * 2.0)
	return p


## Sound for a simulation event at a world position.
func sim_event(what: String, pos: Vector3) -> void:
	if EVENT_SOUND.has(what):
		play_at(EVENT_SOUND[what], pos)
