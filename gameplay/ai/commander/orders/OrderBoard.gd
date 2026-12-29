extends CommanderOrder
class_name OrderBoard

## Board the target (system-crew_and_boarding.md §5): attack it with the order's fire groups (guns take the
## shield down, grapples hook); each ship whose grapple holds the target and that boards nothing yet sends
## request_board with the default party once the target is boardable (the server rule, Boarding.boardable)
## and the party is strong enough: party strength >= min_odds x defender strength x defender bonus.

## Odds the party needs before it boards (1 = even fight; 0 = always board).
@export var min_odds: float = 1.0


func issue(cmd: Commander, key: StringName, ships: Array) -> void:
	if not cmd.has_focus():
		return
	if cmd.focus_seen():
		cmd.send_attack(key, ships, cmd.focus_id)
	else:
		cmd.send_move(key, ships, cmd.focus_pos())
	var t := cmd.focus_ship()
	if t == null:
		return
	for s: Ship in ships:
		if cmd.grapple_on(s.net_id, cmd.focus_id) and not cmd.boarding(s.net_id) and Boarding.boardable(s, t) == "":
			var party := Boarding.default_party(s.crew, s.crew_limits)
			if Boarding.heads(party) > 0 and Boarding.strength(party) >= min_odds * Boarding.strength(t.crew) * Boarding.CFG.defender_bonus:
				cmd.request_board(s, party)
