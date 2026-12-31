extends Node

## Plays one composite in the weapon lab without a weapon (system-weapon_lab.md §11). It also keeps which composite is
## open, because the panel is built again often.

const PLACES: Array[String] = ["target", "point"]
const DIRECTIONS: Array[String] = ["forward", "up"]
const GAP_S := 0.6   # between two plays of a loop

## Id of the open composite; "": the tab shows the projectile.
var composite := ""
var loop := false
var place := "point"
var direction := "forward"
## Gives [place, forward direction] for the name of a place; set by the lab.
var where: Callable

var _handle: Variant = null
var _wait := 0.0


func play() -> void:
	stop()
	var effect := ContentRegistry.get_composite(composite)
	if effect == null:
		return
	var at: Array = where.call(place)
	_handle = EffectsService.spawn(effect, at[0], Vector3.UP if direction == "up" else at[1])
	_wait = _seconds(effect) + GAP_S


func stop() -> void:
	if _handle != null:
		_handle.release()
	_handle = null


## The data changed: a sustained effect holds the old values.
func refresh() -> void:
	if _handle != null:
		play()


func _process(delta: float) -> void:
	_wait -= delta
	if loop and composite != "" and _handle == null and _wait <= 0.0:
		play()


## Longest time until a layer is gone.
static func _seconds(effect: EffectResource) -> float:
	var out := 0.0
	for layer in effect.layers:
		if not layer.atom.has_node():
			continue
		var v := EffectsService.layer_values(layer)
		var tail := 1.0 - clampf(v.get(&"burst", 1.0), 0.0, 1.0)
		out = maxf(out, layer.delay + layer.stop_at + float(v[&"lifetime"]) * (1.0 + tail))
	return out
