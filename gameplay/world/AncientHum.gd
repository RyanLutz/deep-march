extends AudioStreamPlayer
class_name AncientHum

## The hum of an ancient gate (system-sites_ancient_gate.md §6.5): only a mood, no information to use. A stereo loop,
## slightly different in each ear, that grows as the local ship comes near. Each system has its own note, so the
## collapsed gate of a system hums the note of its working gate, out of tune.
## Not a 3D player: the camera is high above the play plane, and a 3D player would mix the two ears.

const GROUP := &"ancient_hum"
const _GATE := "res://assets/audio/ancient/gate_hum_loop.wav"
const _COLLAPSED := "res://assets/audio/ancient/collapsed_hum_loop.wav"
const _NOTES: Array[float] = [0.75, 0.84375, 1.0, 1.125, 1.265625]   # pitch, a pure pentatonic
const RANGE_M := 2500.0
const NEAR_DB := -10.0
const _SMOOTH := 2.5   # 1/s

var _body: Node3D
var _gain: float = 0.0


static func add_to(body: Node3D, collapsed: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var h := AncientHum.new()
	h.name = "AncientHum"
	h._body = body
	var w := (load(_COLLAPSED if collapsed else _GATE) as AudioStreamWAV).duplicate() as AudioStreamWAV
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = int(w.get_length() * w.mix_rate)   # frames; the import compresses the data, so its size is no measure
	h.stream = w
	h.volume_db = -80.0
	h.add_to_group(GROUP)
	body.add_child(h)


## Loudness 0..1 at `dist` m from the gate.
static func gain_at(dist: float) -> float:
	var k := clampf(1.0 - dist / RANGE_M, 0.0, 1.0)
	return k * k


func _process(delta: float) -> void:
	var ship := PlayerState.active_ship
	var want := 0.0
	if is_instance_valid(ship) and ship.get_parent() == _body.get_parent():
		want = gain_at(Vector2(ship.global_position.x - _body.global_position.x, ship.global_position.z - _body.global_position.z).length())
	_gain = lerpf(_gain, want, 1.0 - exp(-_SMOOTH * delta))
	if _gain < 0.001:
		if playing:
			stop()
		return
	volume_db = NEAR_DB + linear_to_db(_gain)
	if not playing:
		var inst := _body.get_parent() as LocationInstance
		if inst != null and inst.definition != null:
			pitch_scale = _NOTES[absi(hash(String(inst.definition.system_id))) % _NOTES.size()]
		play()
