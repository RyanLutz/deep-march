extends RefCounted
class_name EffectPool

## The runtime nodes of one atom. A node comes back with its `finished` signal. When none is free the oldest one plays
## again: a missed spark is not visible at speed. The nodes live under EffectsService (system-effects.md §5).

var atom_id: String = ""
var _free: Array[Node] = []
var _busy: Array[Node] = []   # oldest first


## `materials`: the ones that effect layers put on this atom.
func build(count: int, parent: Node, atom: AtomResource, materials: Array = []) -> void:
	for i in count:
		var n := atom.make_node()
		if n == null:
			return   # atom produces no node (reserved): leave the pool empty
		parent.add_child(n)
		n.connect(&"finished", _on_finished.bind(n))
		for m: Material in materials:
			n.own_material(m)
		_free.append(n)


func acquire() -> Node:
	if size() == 0:
		return null
	var n: Node = _free.pop_front() if not _free.is_empty() else _busy.pop_front()
	_busy.append(n)
	return n


func _on_finished(n: Node) -> void:
	if not n.is_alive() and _busy.has(n):   # not when the late signal of the engine meets a new play
		_busy.erase(n)
		_free.append(n)


func free_all() -> void:
	for n in _free + _busy:
		n.queue_free()
	_free.clear()
	_busy.clear()


func size() -> int:
	return _free.size() + _busy.size()


func count_active() -> int:
	return _busy.size()
