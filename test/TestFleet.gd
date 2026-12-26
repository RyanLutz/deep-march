class_name TestFleet

## The new game gives no escorts (system-mining.md §9). A test that needs a fleet calls
## add_escorts() before it loads Main.

static var _cfg: WorldConfig   # held so the cached resource keeps the change


static func add_escorts() -> void:
	_cfg = load("res://data/world_config.tres") as WorldConfig
	var list: Array = []
	for offset in [[-60.0, 60.0], [60.0, 60.0], [0.0, 120.0]]:
		list.append({"ai_profile": "fleet_default", "offset": offset, "ship_class": "axum-fighter-1",
			"variant": "axum_fighter_patrol"})
	_cfg.orchestrator["player_starting_escorts"] = list
