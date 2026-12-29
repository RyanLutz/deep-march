extends Resource
class_name InteractionTerms

## Makes the terms of an Interaction for one target (system-ship_interactions.md §2). Base: no terms needed.


## Terms for `target` (Dictionary). Empty: the interaction is not offered (result no_terms).
## `senders`: the sender ship nodes (some may be gone).
func make(_target: Ship, _senders: Array = []) -> Dictionary:
	return {"none": true}


## Lines the panel shows for `terms` (client).
func lines(_terms: Dictionary) -> Array[String]:
	return []
