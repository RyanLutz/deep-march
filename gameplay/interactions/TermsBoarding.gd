extends InteractionTerms
class_name TermsBoarding

## Terms of the boarding win (system-crew_and_boarding.md §4): the boarded ship is the first sender; the target
## is the boarding ship. Gives "can_<choice>" flags for OutcomeBoarding and AIRuleBoarding.


func make(_target: Ship, senders: Array = []) -> Dictionary:
	var t := senders[0] as Ship if not senders.is_empty() and is_instance_valid(senders[0]) else null
	if t == null:
		return {}
	var prize := Boarding.heads(t.boarders)
	var need := int(t.crew_limits.get("required", 0))
	return {"ship": t.display_name, "survivors": t.crew_heads(), "cargo": TradeEncounters.ship_cargo_value(t),
		"prize": prize, "prize_needed": need, "can_take_cargo": not t.cargo.is_empty() or t.has_meta(&"cargo_drop"),
		"can_take_crew": t.crew_heads() > 0, "can_capture": prize >= need, "can_leave": true}


func lines(terms: Dictionary) -> Array[String]:
	return [UITokens.BOARD_TERMS_SHIP % String(terms.get("ship", "")).to_upper(),
		UITokens.BOARD_TERMS_SURVIVORS % int(terms.get("survivors", 0)),
		UITokens.BOARD_TERMS_CARGO % int(terms.get("cargo", 0)),
		UITokens.BOARD_TERMS_PRIZE % [int(terms.get("prize", 0)), int(terms.get("prize_needed", 0))]]
