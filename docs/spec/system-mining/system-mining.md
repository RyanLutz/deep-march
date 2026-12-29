# Mining and refining (MVP: Civic Transit Union)

**Status: draft, 2026-12-25 (user interview). M1 to M6 built. The user has not play tested M5 and M6.** Idea: `docs/ideas/mining.md`. Parents: `system-locations/system-sites_natural.md`, `system-economy/system-economy.md`, `system-asteroids/system-asteroids.md`, `system-loadout/system-loadout.md`, `system-tactical_mode/system-fleet_command.md`.

Items marked **(proposed)** are Claude's choices. The user has not confirmed them.

> **Changed 2026-12-29 (user), built 2026-12-29.** Mining is a `mine` result with `mine_rate` and `mine_tier`; it replaces `mine_units_per_sec` (`../system-weapons/system-projectile_data.md` §5, §9, §9a). `data/mining_config.tres` `hardness` gives each asteroid type a tier (all 1 today). A beam with a lower tier gets no ore, and the HUD shows the needed tier (`mining_too_hard`, at most once per second).

## 1. Goal

A Civic Transit Union player can do the full loop in play:

1. Earn credits with the existing contracts and trade.
2. Buy a mining beam and fit it.
3. Find and scan asteroids.
4. Mine ore into the hold.
5. Refine the ore at a station.
6. Sell the refined materials.
7. Buy an Atlas and order it to transport ore.

The other factions and their mining methods are not in scope. Drones, plasma mining and refining on a ship are not in scope.

## 2. Decisions (user, 2026-12-24 and 2026-12-25)

| # | Decision |
|---|---|
| 1 | Ore types: metallic, crystalline, volatile, exotic. |
| 2 | Each type has three grades: low, medium, high. |
| 3 | There is no `iron_ore` good. |
| 4 | One asteroid has one ore type and one grade. |
| 5 | The rock look shows the type and richness. A scan gives the exact type and grade. |
| 6 | The player mines by aim and fire (Pilot) and by order (Tactical). |
| 7 | The Atlas transports ore only after an order. The player can order a repeated role or one trip. |
| 8 | Refining is a station service. |
| 9 | A new game gives one Civic shuttle, a few credits and no mining gear. |
| 10 | The first credits come from the existing contracts and trade. |
| 11 | A test scene has the full mining gear. |

## 3. Goods

Ores and refined materials are goods (`content/goods/<id>/good.tres`). Ore and material stacks use hold volume as other goods do.

### 3.1 Ores (12)

Ids: `<type>_ore_<grade>`, for example `metallic_ore_low`. Category `raw`. Display name, for example `Metallic Ore (Low)`. Ores are not sold at markets.

### 3.2 Refined materials (21)

Category `processed`.

| Ore type | Common | Uncommon | Rare |
|---|---|---|---|
| Metallic | `iron`, `nickel` | `titanium`, `copper`, `cobalt` | `platinum`, `iridium` |
| Crystalline | `silicon` | `quartz`, `lithium` | `diamond`, `neodymium` |
| Volatile | `water`, `ammonia` | `hydrogen`, `methane` | `deuterium`, `helium_3` |
| Exotic | `voidglass` | `echo_salt` | `cold_ember` |

First values **(proposed)**: volume 1.0 for ores and 0.5 for materials. Base price: common 25, uncommon 80, rare 250. Exotic prices are 4 times these.

Ore base price (not sold; the data needs a value): low 10, medium 20, high 40, exotic 4 times these. Mass: metallic 3.0, crystalline 2.0, volatile 1.5, exotic 2.0, the same for an ore and its materials.

### 3.3 Changes to existing goods **(proposed)**

| Old | New |
|---|---|
| `iron_ore` | Deleted. Recipes and role targets use `iron`. |
| `water_ice` | Deleted. Recipes and role targets use `water`. |
| `strange_crystal` | No change. |
| `scrap_metal` | No change. It is salvage, not ore. |

The station extraction lines then make `iron` and `water`.

## 4. Asteroids

### 4.1 Type

| Body | Ore type |
|---|---|
| `rock` asteroid | `metallic` or `crystalline`, by a site weight **(proposed: 0.65 / 0.35)** |
| `ice` body (ice pocket) | `volatile` |
| `strange` asteroid | `exotic` |

The very large asteroid follows its look type. Debris pieces give no ore. The rocks in a debris field are `rock` asteroids and have ore.

The weights are in `MiningConfig.body_ore_types`. One value applies to all sites. A rock of the `asteroids` spawn table of an authored location has ore too (M2): `LocationSpawner` gives it a look without a site key, with its own RNG, the location richness and the drops of the `asteroid_field` site.

### 4.2 Grade **(proposed)**

The asteroid richness `r` (`system-asteroids.md`, Richness) sets the grade: `r < 0.45` low, `r < 0.75` medium, else high. The look already follows `r`, so the look and the scan agree. The thresholds are data.

### 4.3 Seed and data

The server and each peer compute type and grade from the site stream and the object index. `look` carries `ore_type` and `grade`. The game saves nothing new.

### 4.4 Quantity

A mineable body holds `SiteBody.harvest_units()` units of ore. When the units reach 0, the body is destroyed. The site population rules then apply (`system-sites_natural.md` §4). A partly mined body is full again after the location reloads **(proposed)**.

The ice pocket stays indestructible by weapons. A mining beam can take its units. At 0 units it is removed. The very large asteroid follows the same rule.

Built (M2): `SiteBody.units_left()` is `look.units`, or `harvest_units()` before the first mined unit. `take_ore(n)` writes `look.units`, so a late joiner gets it with the spawn message. A mined out body emits no `resource_dropped`. An `AsteroidField` keeps the units of each partly mined rock while the instance lives, because it frees and remakes bodies.

### 4.5 Look

The rock colour and surface show the ore type. Visible metal or crystal shows the richness. Metallic keeps the metal shell. Crystalline uses crystals with a plain colour, without the strange glow.

Built (M2): `Mining.look_type(look)` gives `crystalline` for a rock with crystalline ore. It uses the crystal mesh set (the strange set), `crystal_color`, a small tint of the rock (`crystal_tint`) and no glow. A poor rock hides more of each crystal (`crystal_sink`). The values are in `AsteroidGenConfig`. Volatile keeps the ice look and exotic the strange look.

### 4.6 Scan

The existing scan (`request_scan`, `system-discovery.md`) also marks each mineable body within `scan_range_m`. A marked body shows its ore type, grade and units on hover and on the local map. Marks clear on location entry.

Built (M2): the server keeps the scan positions (`PlayerRecord.ore_scans`) and sends them with `client_set_scan`. `SiteBody.is_scanned(centres)` tests a body against them on the server and on the client. Thus a rock whose body is made later is also marked. A scan less than 1 km from an earlier scan adds no mark. Marks are not shared with a group. `OreHover` shows the text under the mouse in Pilot and Tactical mode. The local map draws marked bodies in the accent colour. A field rock has no body when no ship is within 1 km, so the map shows no data for it.

## 5. Mining beam

A weapon: `content/weapons/mining_beam-small/`, archetype `energy_beam`, small slot. It fits the Civic shuttle turret. It needs a model, an icon and a beam effect.

New weapon stat `mine_units_per_sec` (float, 0 for other weapons). First values **(proposed)**: 0.5 units per second, range 300 m, damage 5 per second against ships, price 1,500 credits.

On each beam tick the `DamageResolver` of the instance checks the hit body. If the body is mineable:

1. It takes the units from the body. Fractions add up per ship, so two beams mine twice as fast.
2. It adds the units to the hold of the firing ship.
3. The beam takes no units when the hold has no room for one unit. The HUD shows `HOLD FULL` (`mining_hold_full`, at most once per second).
4. The beam does not damage the body. A body without ore takes the normal damage.

Built (M2): green beam, the beam laser model, heat 8 per second and power 4 per second (less than the cooling and regeneration of the Civic shuttle, so it can fire without a stop), `power_draw` 6. Each mined unit emits `ore_mined(ship, body, good, units_left)`; a client replica takes `units_left` from it.

There are no ore pickup entities in the MVP. Other weapons destroy rocks as now and give no ore.

## 6. Orders (Tactical)

All orders use the server request path (`system-netcode.md`). Ships move only by thrust.

| Order | Target | Behavior |
|---|---|---|
| Mine | Asteroid (right-click) | Each selected ship with a mining beam flies into range and mines that body. Then it takes the nearest scanned body of the same type within 1,000 m **(proposed)**. It stops when its hold is full. Uses the existing `request_tactical_mine`. |
| Ore transport | Own ship (context menu on the hauler) | Repeated role: follow the target ship, take its ore when within 200 m, fly to the nearest refinery station when full, unload, return. It ends on a new order or Stop. |
| Unload at station | Station (context menu on the hauler) | One trip: take ore from the followed ship, fly to the station, unload, return. The followed ship is the target of the current ore transport, else the player's ship. |

The distances are data **(proposed)**. The ore moves between holds at 10 units per second **(proposed)**.

**Unload** puts the ore into the player's goods storage at that station. A hauler works inside one location in the MVP, so the location must have a refinery station that the player knows.

**Unload without docking (M5).** The Atlas is a frigate, and ordinary refinery stations have no frigate berth. Thus a hauler does not dock. It holds beside the station, within `unload_range_m` of the station circle, and the ore moves to the storage at the transfer rate. Any ship can do this at any refinery station.

Built (M5): `MiningOrders` (server, one per location instance) decides the target, the hold point and the beam. It pushes a work goal (`request_work_goal`) and `AIPilot` flies it by thrust: a path around rocks and stations, auto cruise on a long path, then it holds the point with the nose on the target.

- The router drops ships without a mining beam from a Mine order.
- The order fires only the mining beams (`HardpointComponent.order_fire`), not the other weapons of the same fire group.
- A miner holds `mine_standoff_m` from the rock surface, at an angle with a clear line to the rock. Two ships do not use the same place.
- A miner with a full hold stops. If a hauler has an ore transport order for it, the miner waits and continues when it has room.
- The hauler holds `follow_distance_m` from the ship and moves only when the ship is out of the take range. When the ship is docked, the hauler waits.
- A Stop, a new order, a dock or pilot thrust ends the order. Attacked ships follow their stance, then continue.
- `work_order_changed` tells the owner the start, the end and each unload. The HUD shows a toast.
- A location with a ship of a connected player is not freed after the sleep time (`system-locations.md` §5.4). It sleeps, so an idle or working hauler stops there until the player returns.

## 7. Refining

A station with a working module with the `ore_processing` function offers the `REFINE` tab.

- The tab lists the ore in the docked ship's hold and in the player's storage at this station.
- The player selects an ore and a quantity, then pays a fee per unit **(proposed: 5 credits)**.
- One ore unit gives one material unit. The result is immediate.
- The server rolls the rarity for each unit. Then it picks one material of that rarity with equal chance.
- The materials go to the place the ore came from. Materials that do not fit in a hold go to station storage.
- The station screen shows the result as a list.
- Built (M3): the tab lists the ore of every own docked ship, not only the flown ship, and the ore in storage. `request_refine(station_key, source, ore, units)`; source 0 is storage. Goods in storage are `PlayerRecord.goods_storage`, apart from the item `storage`.

| Grade | Common % | Uncommon % | Rare % |
|---|---|---|---|
| Low | 90 | 10 | 0 |
| Medium | 70 | 25 | 5 |
| High | 50 | 35 | 15 |

The player sells the materials in the `MARKET` tab. Stations with the `ore_processing` function buy all 21 materials. A material that no line uses has a role target, so it has a price.

Built (M3): the material targets are in the `economy` of the `mining` and `start_hub` roles. A station with `ore_processing` also has the `market` service, and its ore processing modules have a `MARKET` tab. `SELL` takes units from the holds first, then from station storage, so stored materials are not stuck.

## 8. Buying the Atlas

The game cannot sell a ship today (`system-loadout.md`, SHIPYARD tab not built). The MVP adds the minimum: a station with a shipyard function sells the Civic Atlas with its default fit **(proposed: 30,000 credits)**. The new ship is docked at that station. The full SHIPYARD tab stays in the loadout spec.

Built (M4): the shipyard function is the module function `construction`, and its tab is `SHIPYARD`. The price is `EconomyConfig.ship_prices` (`data/economy_config.tres` can override it). The station needs a landing berth for a frigate (the capital dock). The new ship is not in the escort queue. It leaves the bay when the ship that bought it undocks, then it holds its place until an order.

## 9. New game

- One Civic shuttle (`civic_shuttle_a`) with its current default weapons.
- No mining beam, no Atlas and no starting escorts **(proposed: remove `player_starting_escorts`)**.
- Starting credits: 2,000 (`EconomyConfig.starting_credits`).
- The start location system has an asteroid field, a refinery station, a station that sells the mining beam and a station that sells the Atlas.

Built (M4): one station does all three. The first station of the start location has the role `start_hub` (weight 0, so it is never drawn). The start role applies at a station site of any core size. `StationRoleDefinition.modules` places its fixed modules: capital dock, landing pad, market hub, ore processor, yard gantry, repair bay, fuel depot, storage depot. A searched start location also gets an `asteroid_field` site (`SiteGenerator`, density at least 0.5). The authored start `sol_start/planet_2` uses its `asteroids` spawn table.

## 10. Data

`data/mining_config.tres` (`MiningConfig`): grade thresholds, type weights, rarity chances, refine fee, order distances (`mine_standoff_m`, `follow_distance_m`, `unload_range_m`, `work_clearance_m`), transfer rate. All numbers above are data.

## 11. Server, signals, performance

- The server owns units, holds, storage, rolls and fees. Clients send requests and show results.
- New signals go in `SIGNAL_CATALOG.md` before code: ore mined, hold full, refine request, refine result, buy ship request, transport orders.
- Metrics: `Mining.beam`, `Mining.refine`, `Mining.orders` (add to `core_spec.md` §7).
- Saved state: goods storage per station. Add a row to `system-saving.md` §3.

## 12. Build phases

| Phase | Scope | Check |
|---|---|---|
| M1 | Goods, recipe change, `MiningConfig`, type and grade of bodies, refine roll (pure) | Headless: determinism, chances, all goods load |
| M2 | Mining beam, body units, hold, scan marks, asteroid looks | Headless mining check, live look |
| M3 | `REFINE` tab, goods storage, market rows | Headless trade and refine check, screenshot |
| M4 | Buy the Atlas, new game start | Headless purchase check |
| M5 | Mine, ore transport and unload orders | `test/MiningOrdersCheck.tscn`, also in `PhysicsMotionCheck` |
| M6 | `test/MiningLiveTest.tscn`: Civic shuttle with mining beam, Atlas, field, refinery, credits | Automated full loop (`-- --auto`, also `--new-game`), then the user plays it |

## 13. Open

- Balance of all values.
- Icons for 33 goods and the beam (`item-art` skill).
- A use for materials in station recipes other than `iron` and `water`.
- Where `strange_crystal` comes from, next to exotic ore.
- Ore transport between locations.
