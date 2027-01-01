# Loadout, inventory and outfitting

**Status: phases L1 to L3 built (user approved, L3 on 2026-12-24). L4, L5, the SHIPYARD tab is not built. The in-flight menu is built (2026-12-24). Open points in §12. Changed 2026-12-24 (decision 1): ship holds keep items too (built 2026-12-24).**

> **Changed 2026-12-29 (user). Built in phase 1:** weapon `size` as a number (placeholder 1, 2, 3), ammunition as a hold item, the loaded projectile (`"projectiles"`: hardpoint id to projectile id) with its buttons in the ship menu (§9). **Built in phase 2:** one energy supply (§5), module tier and type, weapon modules (`system-weapon_data.md` §4b). **Built 2026-12-29:** the weapon size scale (`system-weapon_data.md`, "Hardpoint sizes").
>
> The notes of this date are now part of the sections below.

## 1. Overview

A player buys parts, cores, weapons and modules at stations, keeps spare ones in station storage or in ship holds, and fits them to ships. Adding a weapon or module is adding a content folder; only a new kind of active ability needs code.

## 2. Decisions (user, 2026-12-22)

| # | Decision |
|---|---|
| 1 | Spare items are kept in **station storage** (per station and per player) **and in the cargo hold of a ship** (user, 2026-12-24). The **Sell** list combines the inventories of all the player's ships docked at the station, and station storage (storage in this list proposed by Claude). |
| 2 | A fit is limited by **slot type**; a weapon by its hardpoint **size**; a core by the ship's core size. Mass changes handling. (2026-12-29: the power budget and module sizes are removed.) |
| 3 | Refit at **stations**; also for a **smaller ship docked in a larger ship**. |
| 4 | Modules give **stat changes and active abilities**. |
| 5 | **All parts can be swapped** (hull, cab, engines, wings, nacelles, core). This replaces the old rule that a variant fixes the parts. |
| 6 | Parts are **ship specific**, except **cores**. Modules are not ship specific. |
| 7 | Every ship has a **core** (generator). It is the source of power. Cores have **sizes**. |
| 8 | **Parts use power too**, not only modules and weapons. |
| 9 | **Module slots come from the parts.** |
| 10 | Parts have **kinds** and **tiers**. A kind changes the role to a degree. A higher tier gives better stats and more module slots. |
| 11 | A module has **one category**. A module slot lists **one or more categories** that it accepts. The part definition sets the list. There is no per-category limit for a ship; the part design controls overlap. |

## 3. Vocabulary

| Term | Meaning |
|---|---|
| Item | A part, core, weapon or module. Goods are not items. Goods stay in the cargo hold (`system-economy.md`). |
| Part | A visible piece of one ship class in one position (hull, engine, wing and so on). |
| Core | The generator. Fits every ship up to the ship's core size. |
| Kind | The role direction of a part. |
| Tier | The grade of a part: stats and module slot count. |
| Hardpoint | A weapon position on a ship (exists). |
| Module slot | `{id, categories}`, given by a fitted part. `categories` are the module types it takes. `ShipDefinition.module_slots` (exists) goes away. |
| Loadout | The parts, core, weapons and modules fitted to one ship. |
| Storage | A count per item id, per station key, per player. |
| Hold inventory | A count per item id in the cargo hold of one ship. |
| Energy | One supply. The core (and the ship's generator stat) makes `power_regen` per second, the capacitor (`power_capacity`) stores it, parts and modules that are on draw `power_draw` per second. |

## 4. Current state (read from code, 2026-12-22)

- Weapons are fitted from the loadout at spawn (`ShipFactory._configure_hardpoints`).
- `module_slots` and `default_loadout.modules` are data only. No code applies module stats.
- Two modules exist (`engine_standard`, `shield_standard`). Ships also have `powerplant` and `armor` slots with no module.
- The loadout is one per player (`PlayerRecord.loadout`), not one per ship.

## 5. Data

`ModuleDefinition` and `WeaponDefinition` get the same item fields:

| Field | Type | Meaning |
|---|---|---|
| `tier` | int | Grade of the item. It does not restrict a fit. Weapons also have `size` (a size name, `system-weapon_data.md` "Hardpoint sizes"); modules have none. |
| `power_draw` | float | Modules only: energy per second while on. Weapons have no constant draw (`shot_power` per shot). |
| `mass` | float | Added to ship mass, fitted or in a hold. |
| `volume` | float | Hold space used when the item is in a hold (proposed by Claude). |
| `price` | int | Credits at an outfitter. |
| `ability` | Dictionary | Modules only. Empty = passive. |
| `assets.icon` | String | Picture made with the `item-art` skill. |

**Part entry** (per ship class, one for each part node): the `part_stats` entry. Stat keys (with `mass`) stay as before, plus `tier`, `kind`, `power_draw` (energy per second), `price`, `module_slots: [{id, categories}]` and `hardpoints: {hardpoint id: size}`. A **position** is one kit slot, named by its first category (`wing_l` is the wing pair). A part id is the kit id (`A01`). The loadout is `{parts: {position: id}, core, modules: {slot id: module id}, weapons, fire_groups}`.

**Kinds** (user, 2026-12-24: the variants are role based). `kind` is the role name of a part. All tiers of a shape have the same kind. The parts list shows it: `CAB COMBAT B01`. The civic shuttle is a class with plots, with one tier:

| Position | A | B | C | D |
|---|---|---|---|---|
| hull | standard | | | |
| cab | exploration (`sensor_range`) | combat (hull, mass) | trade (cargo) | transport (crew) |
| engine | exploration (top speed) | transport (power) | trade (thrust) | combat (side, reverse thrust) |
| side pair | wing (`sensor_range`, turn) | passenger (crew) | tank (cargo) | sponson (one fixed OMF90 each) |
| nose | sensor (`sensor_range`) | deflector (shield capacity) | scanner (`cargo_scan`) | gun (two fixed OMF60) |

The civic shuttle parts and numbers come from `assets/blender/shipgen/civic_plot_kit.py`. Change them there, then run it. All numbers are first values (proposed by Claude). The default is cab A, engine A, tank, gun nose.

**Classes with plots** (`system-shipgen.md` "Hull with plots"). No new loadout rules: each plot (or mirrored pair of plots) is one position in `kit.slots`, and a player swaps its part like any other. New part stats: `sensor_range` (needs the detection spec, `docs/ideas/detection-scanning-evasion.md`) and `cargo_scan` (needs a scan spec). Both have no effect until those systems are built.

The old civic shuttle (turret, wings, nacelles) is in `assets/archive/civic_shuttle/` (user, 2026-12-29). The new one has no turret and no OMF120 mount, so it takes no mining beam, EMP or grapple (user, 2026-12-29: accepted).

**Default of a kit variant** (2026-12-24): the parts of a kit variant count as fitted. `ShipFactory.resolve_loadout(def, override, variant_id)` takes them first, so the ship keeps the default weapons and modules of its own mounts and slots.

**Core** (`content/cores/<id>/core.tres`): item fields plus `stats.power_regen` (energy it makes per second). `ShipDefinition` gets `core_size`; a ship takes cores up to that size. The `powerplant` module slot goes away.

**Energy** (built 2026-12-29, `Ship._update_power` / `Ship.has_power`):
- Each physics tick the capacitor gains `power_regen` (only while the `power` system is on) and loses `power_draw`.
- Shots take `shot_power`; the tractor beam, cables, a running jammer and the warp charge take their own rates on top.
- When the capacitor runs empty, weapons cannot fire and modules stop (module shields do not protect or recharge, the jammer switches off, the tractor beam drops, counter and command scan stop). Parts and modules draw nothing then. All return when the capacitor is at `power_restart_fraction` (`GameplayBalance`, 0.1, placeholder).
- Placeholder values: core `power_regen` 15 / 20 / 30 (small, medium, large). Part and module `power_draw` keep their old fit numbers, now per second. No kit variant drains itself (`KitClassCheck`).

**Module types that replace sizes:** `jammer_medium` (medium sensor slots), `jammer_large` (frigate medium sensor slots), `jammer_capital` (Civic Atlas sensor slots). The tractor beam is a `utility` module.

**Passive stats:** `stats` is added to the ship stats, the same way as `part_stats`. Order: base, fitted parts, core, modules. Additive only in the first version.

**Active ability:** `ability = {kind, power_per_use, cooldown, duration, params}`. `kind` selects one script in `gameplay/modules/abilities/`. A new module with an existing kind needs no code. An ability that moves the ship (boost) changes thrust force only, never velocity.

## 6. Fit rules (pure function, server and UI use the same one)

`Fit.check(ship_class, loadout, place, item_id) -> {ok, reason, loadout, removed}` (`gameplay/entities/Fit.gd`). `place` is `core`, `part:<position>`, `module:<slot id>` or `weapon:<hardpoint id>`. An empty item id removes the item; removal is always allowed.

1. The place (part position, core, module slot or hardpoint) exists.
2. A part fits only its own ship class and position. A module's category must be in the slot's `categories` list. A weapon goes only to a hardpoint.
3. A weapon has the size of the hardpoint, not larger and not smaller (2026-12-29); a core is not larger than `core_size`. A module needs no size: its type restricts it.

A part swap that removes slots or hardpoints returns the items in them in `removed`; they go to station storage. A ship always has a core and one part in each position.

A fit that fails changes nothing.

## 7. Where refit is possible

- Docked at a station with a working `outfitting` service: buy, sell, store, fit, and move items between storage and holds.
- Docked in a larger ship (carrier): fit from the carrier's own hold. No buying. Carrier docking does not exist yet; this is the last phase.

## 8. Server and signals

The server owns storage, hold inventories, loadouts and credits.

| Request | Effect |
|---|---|
| `request_outfit_buy(station_key, item_id, n)` | Credits down, storage up. |
| `request_outfit_sell(station_key, source, item_id, n)` | `source` is storage or an own docked ship. Items leave it, credits up. |
| `request_item_move(station_key, from, to, item_id, n)` | Moves items between storage and holds. Refused (`hold_full`) without space. |
| `request_fit(station_key, ship_id, place, item_id)` | Item moves to the fitted place; the old item moves to storage. The source is storage, then the hold of `ship_id` (proposed by Claude). Empty id = remove. `place` as in §6. |

Owner events: `storage_changed(station_key, items)`, `cargo_changed` (`system-economy.md`), `loadout_changed(ship, place, item_id)` (`ship` is null: a docked ship has no node), `economy_result` kinds `outfit` and `fit`.

A refit applies when the ship is built again on undock, so no live stat change is needed.

Built 2026-12-23:
- Only the controlled ship can be fitted: the loadout is one per player. A loadout per ship comes with ship trading.
- Every module, weapon, core and part with a price above 0 is for sale at every station with `outfitting`. Selling pays `outfit_sell_fraction` of the price (`EconomyConfig`).
- A part item id is `<ship class>/<position>/<part id>`. Civic shuttle parts have a base price (user, 2026-12-24); economy rules may change the price later.
- A fit that would leave less cargo space than the cargo uses is refused (`cargo_full`).
- A fit result has `{ship_id, place, item_id, loadout}`.
- `outfitting` is a function of the market hub, the hangar bay and the capital dock.

## 9. UI (user, 2026-12-23)

Replaces the earlier OUTFIT tab proposal.

**Station dock module**, 2 tabs:
- **SHIPYARD** (name proposed by Claude): buy and sell ships.
- **FLEET:** one list item for each ship of the player docked at this station. Left: ship picture. Middle: ship title and primary details. Right: action buttons, one of them **Loadout**.

**Loadout screen** (opened by the Loadout button):
Three columns: weapons on the left, preview in the centre, parts on the right.
- Left: the weapon mounts and their weapons. Weapons are changed here.
- Centre: preview of the ship from the top, with all its parts. Hover on a part, or on its list item, shows a label that points to the part. It uses the same part highlight as the station overview.
- Right: parts list. Each item has the part name and its module slots. A slot shows empty, or the module picture.
- Click on a module slot (empty or filled): swap the module.
- Click on the part name, or on a swap button: change the part. A part change clears its modules (they go to station storage, decision 1).

The list for a module, part or weapon swap shows owned items (storage and hold) first, then items for sale that can be bought and fitted in one step, with the stat changes.

Preview highlight and hardpoints (user, 2026-12-31), for every use of the preview:
- The highlighted part gets a translucent accent tint. It replaces the outline on parts, which broke on hard edges and thin geometry.
- Each hardpoint of the fitted parts shows a dim marker in the warning colour with a short line in the direction that it points. Hover or selection makes it bright. A click opens the weapon list of that hardpoint.

Built 2026-12-24 (L3):
- The `outfitting` service tab of a module window is the FLEET tab.
- The docked info carries `ships` (`ship_id`, `class_id`, `variant_id`, `faction`, `controlled`, resolved `loadout`) and `storage`. The server sends it again after each outfitting request.
- Item lists replace the parts column. The lists use `Fit.check`; the header shows the energy balance per second; the in-flight menu shows it too.
- LOADOUT is off for ships without a kit and core. A ship that the player does not fly shows its loadout but cannot be changed.
- Ship pictures are drawn from the fitted parts (`ui/station/ShipPreview.gd`); there are no ship icon files.

Built 2026-12-24 (hold inventory):
- Items are entries in the ship's cargo dictionary, so warp, loss, mass and hold space work as for goods.
- Volumes (proposed by Claude): module, weapon, core 2; part 5 (`EconomyConfig.part_volume`).
- FLEET tab: **HOLD** button on each ship moves one item between that hold and station storage.
- MARKET tab: **ITEMS** view sells owned items (storage first). The goods **SELL** draws on all own docked ships, the flown ship first. **BUY** still loads the flown ship.
- Fitting takes the item from storage first, then from the hold of the fitted ship.

**Module selection view** (user, 2026-12-23), in 2 sections:
- Top: the fitted module: what it is, its description and its effects.
- Bottom: 2 tabs. Left **OWNED**: owned modules that fit the slot. Right **FOR SALE**: modules that fit the slot and can be bought.

**In-flight ship menu:** similar to the loadout screen, but with no swaps (parts, modules, weapons and their state). The one action: the player can switch each module that uses power on and off. A module that is off uses no power and gives no effect. A module with no draw and no weapon change cannot be switched. The player can also change the fire group of each weapon.

Built 2026-12-24 (in-flight menu, `ui/pilot/ShipMenu.gd`):
- Key I opens it, I or Esc closes it (key proposed by Claude). The ship keeps flying.
- `request_ship_setting(place, value)` applies to the controlled ship in space; `ship_setup_received` answers.
- Off modules are listed in `loadout.off`. An off module keeps its mass. Hull, shield and power keep their values.
- A newly fitted module starts on. Settings last for the session, the same as the loadout.

## 10. Phases

| Phase | Content | Check |
|---|---|---|
| L1 | Item fields, part entries, cores, `Fit.check`, ship built from the fitted parts, module stats applied at spawn | Headless: fit rules, stat sums, part swap |
| L2 | Loadout per ship, storage, requests | Headless: buy, fit, swap, refusals |
| L3 | Dock FLEET tab and loadout screen | Headless tab check, screenshot |
| L4 | Active abilities (first: one kind) | Headless: cost, cooldown |
| L5 | Carrier docking and refit | Separate spec |

## 11. Saved state

Ship loadouts, station storage and hold inventories: register row in `system-saving.md` §3.

## 12. Open

- The list of module categories.
- Number of tiers: not decided (user: 3 to 8, maybe E to SSS). Proposal (Claude): store a tier as an integer and keep the tier names in one data file, so the count can change. User: names could also be mark I to mark V, and could differ per faction; in that case each faction file holds its tier names.
- Which kinds of part exist, and how many tiers.
- Are the current `variants` kept as starting presets (proposal: yes)?
- First list of weapons, modules and cores.
- Which ability comes first.
- Do all stations sell all items, or does the station role decide?
- Outline colour meaning (`docs/ideas/item-art.md`).
- Items in a destroyed ship are lost, the same as cargo (proposed by Claude, `system-economy.md` A5).
- What happens to stored items when a station is destroyed.

## 13. Saved loadouts (user, 2026-12-31; built for the arena)

A player saves the loadout on the screen with a name, loads it and deletes it. A saved loadout is
`{name, class_id, loadout}`, with `loadout` as in §5. The server owns the list, by pilot name (`user://arena_loadouts.cfg`). Loading applies
each item through `Fit.check`; an item that does not fit any more is left empty and reported. The load list shows
a picture of each ship (`ShipPreview.gd`). First use: the arena (`system-arena/system-arena.md`), where items are
free. A station use can come later and then loads only owned items **(proposal)**.

Saved state: register row in `system-saving.md` §3.
