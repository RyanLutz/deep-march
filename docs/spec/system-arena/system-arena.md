# Arena and matches

*Tier 2 - System Spec. Status: written 2026-12-31, phases A1 to A5, flagship and carrier war built (§13), not reviewed. Items marked **(proposal)** are
Claude's and the user can change them. Idea: `docs/ideas/combat-arenas.md`.*

## 1. Purpose

A test tool to refine combat: arenas, game modes, bots, free loadouts. The user can ship it later (not decided).

## 2. User decisions (2026-12-31)

1. Arenas are locations. Modes test different combat mechanics.
2. An admin screen configures the arena, with allowed ship sizes (checkboxes, S0 to S7) and factions.
3. A player screen selects a hull (drawer: search, size filter, faction filter), parts, core, modules and weapons.
   Named loadouts can be saved, loaded and deleted. The load list shows a thumbnail of each.
4. Bots fill the empty slots until players take them. Setup asks for players per team (most modes).
5. Each mode may have its own options.
6. Asteroid haul: tow asteroids into an area or station door. A larger asteroid gives more points. Enemies can cut
   the tether and take it. Delivered asteroids are safe. A timer ends the match.
7. Flagship and carrier war are wanted. Blackout is shelved.
8. On a dedicated server, the first player who joins is the admin.
9. Friendly fire is a setup option.
10. First arenas: open space, asteroid belt, station ruins, hollow asteroid.
11. Bot behavior for objective modes comes after death match, team death match and the screens.

## 3. General systems

Could there be more things like this later? Yes: modes, arenas, objectives, presets are data.
Is there a similar system already? Yes, and the arena extends it:

| Need | Existing system |
|---|---|
| Arena space | Location (`system-locations.md`) |
| Teams, friend or foe | Faction stances (`FactionData.hostile`) |
| Bots | Commander groups (`system-ai_commander.md`), pilot skill levels (`system-pilots.md`) |
| Loadouts, fit rules, ship preview | `system-loadout.md`, `Fit.check`, `ShipPreview.gd` |
| Towing and cutting | Tethers (`TetherService`), which already hold asteroids |
| Boarding, carrier refit | `system-crew_and_boarding.md`, `system-carrier_docking.md` |

## 4. Data

**Arena** `content/arenas/<id>/arena.tres` (`ArenaDefinition`):

| Field | Meaning |
|---|---|
| `display_name` | Name in setup |
| `location` | A `LocationDefinition` (`location.tres` in the arena folder). It owns radius, backdrop, sites and spawn tables. The arena scene registers it in its own process only, so the main game does not list it |
| `team_a_spawns`, `team_b_spawns` | Spawn points of each team (Y = 0). A ship faces the arena centre |
| `free_spawns` | Spawn points for modes without teams |
| `points` | Named objective points: `{id, position, radius}` |
| `default_mode` | Mode id |

A mode can run on each arena that has the points the mode needs.

**Game mode** `content/game_modes/<id>/mode.tres` (`GameModeDefinition`):

| Field | Meaning |
|---|---|
| `teams` | 0 (each pilot alone) or 2 |
| `objective` | Script kind in `gameplay/match/objectives/`. A new mode with an existing kind needs no code |
| `options` | `{key, label, type, default, min, max}`. Setup builds its MODE RULES column from this |
| `required_points` | Point ids the arena must have |
| `score_columns` | Columns of the score screen |

**Match setup** (`MatchSetup`): arena, mode, duration, respawn delay, players per team (or total), bot skill
level, friendly fire, allowed sizes, allowed factions, mode option values. A saved match setup is a **preset**.

Defaults **(proposal)**, in `data/arena_config.tres`: 600 s, 5 s respawn, 8 per team, at most 16 per team.

`data/arena_config.tres` is the default setup (command line overrides, §14.5). `options` are
`{key, label, default, min, max, step}`; the values that differ are in `mode_options`. A setup is refused when the
arena lacks a required point. Objective scripts: `kills` (base class `ArenaObjective`), `haul`, `capital`.
`score_columns` is not built: every mode has one SCORE column.

## 5. Match flow **(proposal)**

`SETUP -> LOADOUT -> ACTIVE -> SCORE -> (rematch: LOADOUT | SETUP)`

- The admin starts the match from setup. The admin is the host, or on a dedicated server the first player who
  joins. If the admin leaves, the next player who joined becomes admin **(proposal)**.
- A player who joins picks a team, takes the place of a bot, then uses the loadout screen. That bot's ship is
  removed with no score.
- A player who leaves is replaced by a bot.
- Destroyed: the player sees the loadout screen with a countdown. SPAWN is off until the countdown ends.
  The ship spawns at a team spawn point (initial placement, allowed by the physics-only rule).
- A ship captured by boarding counts as destroyed, as in the main game.
- At the end of the duration the match stops and each client shows the score screen.

## 6. Teams, bots, spawns

- A team is a faction. `arena_blue` and `arena_red` are data factions that are hostile to each other.
- Team colours replace the colours of the ship class (`FactionData.overrides_class_colors`), also in the loadout preview (user, 2026-12-31).
- A mode with `teams = 0` creates one in-memory faction per pilot, hostile to all **(proposal)**. No change to
  hostility code.
- Friend or foe on screen comes from the faction relation to the viewer's ship. The `enemies` and
  `player_fleet` groups are relative to one player, so they cannot mark teams in multiplayer.
- Bots are commander groups, so they use faction relations. Bot skill is one `pilot_skill` id for all bots.
- A bot picks a random allowed hull and its faction weapon loadout **(proposal)**.
- Friendly fire is a match setting, default on **(proposal)**. When off, `DamageResolver` of the arena instance
  ignores damage from a ship of the same team. Ramming still damages **(proposal)**.

## 7. Loadouts in a match

- All items are free. There is no ownership, price or storage.
- `Fit.check` validates each change. The server checks the whole loadout, size and faction again on spawn.
- Saved loadouts are a general function (`system-loadout.md` §13).
- A hull or a saved loadout outside the allowed sizes or factions does not show (user, 2027-01-01).

## 8. Server and signals

`MatchService` is a node of the arena's `LocationInstance`. It owns the match state, timer, scores and respawns.
It listens to its `LocationEventBus` (`ship_destroyed`). Clients send requests through `RequestRouter` and read
signals on `GameEventBus`. Each new signal goes into `SIGNAL_CATALOG.md` when it is built.

| Request | Refused when |
|---|---|
| `request_match_start(setup)` | Sender is not the admin, not in setup, or the setup cannot start (§14.4) |
| `request_match_setup()` | Sender is not the admin, or the match has not ended |
| `request_match_preset_save(name, setup)`, `_delete(name)` | Sender is not the admin, not in setup, or empty name |
| `request_match_team(team)` | Team is full of players |
| `request_match_spawn(loadout)` | Countdown not ended, size or faction not allowed, fit invalid |

| Event | Content |
|---|---|
| `match_state_changed` | State, setup, end time |
| `match_score_changed` | Rows: pilot, team, bot, kills, deaths, mode columns, score |
| `match_respawn_started` | Peer of the dead pilot, delay in seconds, name of the killer |

`request_match_team(team)` works during the match for a player with no ship. `request_match_spawn(choice)` takes
`{class_id, variant, loadout}` (`{}` = the last choice). `request_match_loadout_save(name, choice)` and
`_delete(name)` manage saved loadouts. `match_loadouts_changed` carries `{peer, saved, choice, team, dropped,
reason}`. `request_match_rematch`, `request_match_setup` and the preset requests are for the admin.

`MatchService` wraps its tick in `PerformanceMonitor` metric `Match.update`.

## 9. Modes

A kill is credited to the last enemy that damaged the ship. No enemy damage: no kill, one death **(proposal)**.

| Mode | Teams | Score | Win |
|---|---|---|---|
| Death match | 0 | Kills | Most kills at time end |
| Team death match | 2 | Team kills | Most team kills at time end |
| Asteroid haul | 2 | Points of delivered asteroids | Most points at time end |

Equal scores at the end are a draw **(proposal)**.

**Asteroid haul.** Options: asteroid count, points for small, medium, large (the asteroid size tiers).
Points `goal_blue`, `goal_red`. An asteroid inside a goal scores for that goal's team and is removed; a new one
appears in the field. An asteroid that breaks by weapon fire scores nothing and is replaced **(proposal)**.
The score goes to the team of the goal, and the pilot column "Hauled" goes to the last tether holder of that team.

**Flagship and carrier war (proposal)** use one objective, `capital`. Each team has one capital ship, flown by a
bot, behind its spawn points. Every second bot of a team attacks the enemy capital. Options:

| Option | Flagship (`draugr_jarl`) | Carrier war (`civic_sovereign`) |
|---|---|---|
| Points to destroy / capture | 10 / 30 | 20 / 20 |
| Loss ends the respawns of the team | No: the capital returns after 30 s | Yes |
| Spawn at the capital | No | Yes |
| Repair near the capital | No | 15 HP/s in 400 m |

A match also ends when a team has no ship in space and cannot respawn. Carrier docking and refit at the carrier
are not used: a player changes loadout at respawn.

**Asteroid haul as built (proposal).** Every ship gets the tractor beam (stats of the `tractor_beam` module).
Every second bot of a team hauls; the others fight. An enemy hit on a ship releases its beam
(`hit_breaks_beam`): the beam has no cable that a laser can cut.

**Not built:** domination, capture the flag, sabotage.

## 10. UI

All screens use `UITokens`. Figma "Deep March - UI Design System", page Loadout.

| Frame | Screen |
|---|---|
| 7, 7b | Player loadout, hull drawer |
| 8 | Match setup: arena, mode, timer, players per team, preset load, Advanced button for the admin (A2) |
| 8b | Advanced options (admin): respawn delay, friendly fire, bot skill, ship sizes, factions, mode rules, preset save and delete. DONE returns to frame 8 (A2) |
| 9, 15 | Score: teams, no teams |
| 10, 11 | Join, respawn |
| 12 | Match HUD (only the arena items, over the pilot HUD) |
| 13 | Load loadout (thumbnail drawn by `ShipPreview.gd`) |
| 14 | Item swap (weapon, part, module, core): free items that fit, with stat changes |
| 16 | Load arena preset |

The score table also opens in a match while K is held **(proposal, key not checked; not in A1)**.
The tool runs from its own scene (`test/Arena.tscn`) **(proposal)**; the main game does not change.

## 11. Open

- Layout of the four arenas is a first draft. Bots have no avoidance for the hollow asteroid shell, so its spawns
  are on one side of the rock. Haul is not set up for that arena.
- Bots do not board a flagship. Only a player can capture it.
- The tractor beam turns the ship that holds it, so `PhysicsMotionCheck` reports spin over its bound in haul.
- Does the arena ship in the released game?

## 12. Saved state

Saved loadouts and arena presets: register rows in `system-saving.md` §3.

## 13. Phases

| Phase | Content | Check |
|---|---|---|
| A1 | Arena and mode data, `MatchService`, team factions, bots, death match and TDM | Headless: bots fight by team, scores, respawn, timer end |
| A2 | Setup screen, presets | Windowed pictures, headless refusals |
| A3 | Loadout screen with free items, saved loadouts | Headless: refusals, save and load; pictures |
| A4 | Join, respawn, HUD, score screens | `HostedSessionTest` style 2-player run |
| A5 | Asteroid haul with bot hauling behavior | Headless: tow, deliver, cut, steal |

### Main menu (user, 2027-01-01)
- The game starts at `ui/MainMenu.tscn`: MAIN GAME, COMBAT ARENA, QUIT (Figma frame 17).
- Command-line arguments after `--` skip the menu and start the main scene.
- Arena match setup and score screens have MAIN MENU. It ends the session.

### Pre-match countdown (user, 2026-12-31)
- A match starts in the state `prematch` for `ArenaConfig.prematch_s` (30 s). No ship is in space.
- Each player has the loadout screen with the countdown. SPAWN is off. A player can change the team.
- At the end of the countdown the state is `active`: the objective begins, bots spawn, and each open loadout screen sends its choice.
- `--autostart` sets the countdown to 0. `--prematch <s>` sets it.

## 14. The match loop (A1)

All of §14 is **(proposal)** unless it repeats a user decision of §2.

### 14.1 Death of a pilot

A death is: hull 0 from a weapon, explosion, collision or ram; capture by boarding; loss past the location
boundary; a ship destroyed by its own weapon.

| Question | Bot | Human |
|---|---|---|
| Kill credit | The last enemy that damaged the ship in this life. A ram by an enemy counts as damage. No enemy damage (own explosion, boundary, a rock, a team mate): no kill | Same |
| Death count | +1 for each death, with or without a kill. A team kill (friendly fire on) costs no points | Same |
| Wreck | The ship is removed at once with its normal death effect. No wreck body stays | Same |
| Cargo | Arena ships carry no cargo. No drop | Same |
| Shots and missiles in flight | They fly on and hit. A kill by them is credited to the dead pilot | Same |
| Beams and tethers | They end with the ship | Same |
| Capture by boarding | The captor gets the kill. The captured ship is removed | Same. The player ship dies through the boarding death path |
| Camera and HUD | - | The camera stays at the death position. The game goes to Pilot mode. The HUD ship name and weapon slots clear (the bars keep their last values). The respawn screen opens |
| Respawn | After `respawn_s` (5 s), by itself | The loadout screen opens 5 s after the death (`UITokens.ARENA_DEATH_DELAY_SEC`, user 2026-12-31). SPAWN is off until `respawn_s` after the death, then the player presses it |
| Loadout | The same hull and default loadout for the whole match (drawn at match start) | The loadout screen; the last choice stays over a rematch |
| Commander group | One group per bot life. The group frees itself. The new ship gets a new group. The pilot name and skill stay | - |
| Targets held on the dead ship | Other groups drop the contact at their next think. An attack order on it ends | Same |
| Death in the last seconds | A death before the timer is 0 counts in full. A pending respawn ends with the match | Same |

Two pilots that destroy each other both get the kill.

### 14.2 Spawn point

Team modes use the points of the team. Other modes use `free_spawns`. For each point the server tries
`spawn_tries` positions within `spawn_jitter_m`. It drops positions with a ship within `spawn_clearance_m`.
Of the rest it takes the one that is farthest from the nearest enemy. If none is free, it takes the one
farthest from any ship. The ship faces the arena centre. This is initial placement (physics-only rule).

### 14.3 Game end

| Question | Answer |
|---|---|
| When | The timer reaches 0 |
| Ships, shots, asteroids, effects | The server sets the arena instance to sleep: its processing stops and its physics space is inactive. All stand still. No position or velocity is written. They stay in the scene until the rematch |
| Damage and score | None. The match ignores all events after the end |
| Winner | Team modes: most team kills. Other modes: most kills. Equal top scores: a draw |
| Screen | The score screen (frames 9 and 15): winner or draw, rows per pilot, REMATCH |
| Dead player at the end | The respawn screen closes. The score screen opens. The pending respawn ends |
| Rematch | The admin only. The server frees the arena instance and builds a new one: scores, ships, asteroids, shots and tethers start again. The same preset applies. Hulls and spawn points are drawn again. All pilots spawn at once |
| Arena setup | The admin only. A button on the score screen opens the setup screen with the last setup |
| Join during the score screen | The player sees the score screen and takes a bot's place at the rematch |
| Leave during the score screen | The row stays on the screen. A bot takes the place at the rematch. If the admin leaves, the next player that joined is admin |

### 14.4 Match states

`SETUP -> ACTIVE -> SCORE -> (rematch: ACTIVE | arena setup: SETUP)`. There is no separate `LOADOUT` state: the
timer runs, and each player is on the loadout screen until SPAWN. With `--autostart` players spawn at once.
A join and a leave are as in §5; a player takes a bot of the team with the fewest players.

- The arena opens in `SETUP`: the instance is built, no ship exists. `--autostart` skips it.
- Start, rematch and arena setup each build a fresh instance. Only the admin can send them.
- A start is refused with a reason on screen: unknown arena, mode or bot skill, or no armed ship of the allowed
  sizes and factions. The server clamps all numbers to the limits of `data/arena_config.tres`.
- If the preset `human_ship` is not of an allowed hull, the human gets the first allowed hull **(proposal)**.
- Presets are saved by the server in `user://arena_presets.cfg` (`preset_file`) **(proposal)**.
- The MODE RULES column comes with the first mode that has options (A5).

### 14.5 Start

`Godot --path . res://test/Arena.tscn -- [--arena <id>] [--mode <id>] [--duration <s>] [--respawn <s>]
[--per-team <n>] [--players <n>] [--ff on|off] [--skill <level>] [--autostart]`

Arenas: `open_space`, `asteroid_belt`, `station_ruins`, `hollow_asteroid`.
