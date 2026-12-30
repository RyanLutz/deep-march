extends Node3D
class_name MuzzleFlashPlayer

## Local muzzle-flash adapter. Attached as a child of WeaponModel by ShipFactory;
## called directly by WeaponComponent (`play()`) — no GameEventBus interaction.
## It does not own its own particles: it asks EffectsService (a direct autoload
## call, not a bus signal) to fire the weapon's muzzle composite from pooled atoms
## at the Muzzle marker. No slot or an empty id = graceful no-op.
## See docs/spec/system-vfx/system-effects.md §2, §6.
##
## A slot that overrides `sustained` with true plays attached to the muzzle marker, so the
## effect follows the weapon until stop().

var slot: EffectSlot = null   # set before the first play()
var _muzzle_marker: Node3D = null
var _effects: Node = null
var _sustained_handle: EffectsService.SustainedHandle = null   # kept: the next shot plays the same nodes
## Flashes started in this process (diagnostics, HostedSessionTest).
static var plays: int = 0


func _ready() -> void:
	_muzzle_marker = get_parent().find_child("Muzzle", true, false) as Node3D
	_effects = EffectsService


func play() -> void:
	if slot == null or slot.id.is_empty() or _effects == null:
		return
	plays += 1
	if slot.value(&"sustained", false):
		if _sustained_handle != null:
			_sustained_handle.play()
		else:
			_sustained_handle = _effects.spawn_attached(slot.id, _muzzle_marker if _muzzle_marker != null else self, slot)
	else:
		var pos: Vector3 = _muzzle_marker.global_position if _muzzle_marker != null \
			else global_position
		_effects.spawn(slot.id, pos, -global_basis.z, slot)


func stop() -> void:
	if _sustained_handle != null:
		_sustained_handle.stop()
