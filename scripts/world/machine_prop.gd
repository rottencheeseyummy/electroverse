class_name MachineProp
extends Node3D
## Floor-standing machine that follows the first three-phase motor wired on an
## industrial panel. It never moves unless the simulated motor turns.

const BELT_M_PER_REV := 0.02
const BELT_FROM := -0.7
const BELT_TO := 0.75
const SENSOR_AT := 0.25               ## piece position seen by proximity sensors

var bench: Bench
var kind := ""
var _part: Node3D
var _snd: AudioStreamPlayer3D
var _pos := BELT_FROM


func setup(b: Bench, node: Node3D, p_kind: String) -> void:
	bench = b
	kind = p_kind
	_part = AssetLib.find_node(node, "dyn_rotor" if kind == "motor" else "dyn_piece")
	if kind == "motor":
		_snd = Sfx.loop_at("motor3", node.global_position + Vector3.UP * 0.3, self, -4.0, 6.0)
		_snd.stop()


func rpm() -> float:
	var list := bench.sim.graph.of_model("motor3")
	return float(list[0].model.visual().get("rpm", 0.0)) if not list.is_empty() else 0.0


func _process(dt: float) -> void:
	var r := rpm()
	if kind == "motor":
		_part.rotate_object_local(Vector3.BACK, r / 60.0 * TAU * dt)
		if absf(r) > 20.0:
			if not _snd.playing:
				_snd.play()
			_snd.pitch_scale = clampf(absf(r) / 1450.0, 0.25, 1.3)
		elif _snd.playing:
			_snd.stop()
		return
	if absf(r) > 1.0:
		_pos += r / 60.0 * BELT_M_PER_REV * dt
		if _pos > BELT_TO:
			_pos = BELT_FROM
		elif _pos < BELT_FROM:
			_pos = BELT_TO
		_part.position.x = _pos
	bench.part_present = 1.0 if absf(_pos - SENSOR_AT) < 0.09 else 0.0
