# Deep March (All Space)

Space combat and trade game. Godot 4.8 (.NET), GDScript. Docs start at `docs/agent_brief.md`; specs are in `docs/spec/`.

## Play in the hand-authored test system

`test_hub` has 17 hand-placed locations that cover every location kind and site type. `test_gates` holds the gate partner. Both are test-only: the map, the start search and the gate pass never pick them.

```
/Users/ryan/Applications/Godot_4.8_mono.app/Contents/MacOS/Godot --path . res://Main.tscn -- --start test_hub
```

- Start at another location: add `--start-location test_hub/belt_2`.
- The gate system: use `--start test_gates`.
- With this flag the system map lists every location of the system as known.
- Details: `docs/spec/system-locations/system-start_systems.md`.

## Normal start

Run `res://Main.tscn` without flags. The game starts in a system found by the start search (`data/world_config.tres`, `start_mode`).
