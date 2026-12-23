# Loadout, inventory and outfitting

**Status: phase L1 built (user approved, 2026-12-23). L2 to L5 not built. Open points in §12.**

## 1. Overview

A player buys parts, cores, weapons and modules at stations, keeps spare ones in station storage, and fits them to ships. Adding a weapon or module is adding a content folder; only a new kind of active ability needs code.

## 2. Decisions (user, 2026-12-22)

| # | Decision |
|---|---|
| 1 | Spare items are kept in **station storage**, per station and per player. |
| 2 | A fit is limited by **slot, size and power**. Mass changes handling. |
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
| Item | A part, core, weapon or module. Goods are not items; they stay in the cargo hold (`system-economy.md`). |
| Part | A visible piece of one ship class in one position (hull, engine, wing and so on). |
| Core | The generator. Fits every ship up to the ship's core size. |
| Kind | The role direction of a part. |
| Tier | The grade of a part: stats and module slot count. |
| Hardpoint | A weapon position on a ship (exists). |
| Module slot | `{id, categories, size}`, given by a fitted part. `ShipDefinition.module_slots` (exists) goes away. |
| Loadout | The parts, core, weapons and modules fitted to one ship. |
| Storage | A count per item id, per station key, per player. |
| Fit power | A fixed budget, given by the core, used only when fitting. It is not the capacitor (`power_capacity`, `power_regen`). |

## 4. Current state (read from code, 2026-12-22)

- Weapons are fitted from the loadout at spawn (`ShipFactory._configure_hardpoints`).
- `module_slots` and `default_loadout.modules` are data only. No code applies module stats.
- Two modules exist (`engine_standard`, `shield_standard`). Ships also have `powerplant` and `armor` slots with no module.
- The loadout is one per player (`PlayerRecord.loadout`), not one per ship.

## 5. Data

`ModuleDefinition` and `WeaponDefinition` get the same item fields:

| Field | Type | Meaning |
|---|---|---|
| `size` | String | `small` / `medium` / `large`. Weapons take it from the field, not only the folder name. |
| `power_draw` | float | Fit power used. |
| `mass` | float | Added to ship mass. |
| `price` | int | Credits at an outfitter. |
| `ability` | Dictionary | Modules only. Empty = passive. |
| `assets.icon` | String | Picture made with the `item-art` skill. |

**Part entry** (per ship class, one for each part node): the `part_stats` entry. Stat keys (with `mass`) stay as before, plus `tier`, `kind`, `power_draw`, `price`, `module_slots: [{id, categories, size}]` and `hardpoints: {hardpoint id: size}`. A **position** is one kit slot, named by its first category (`wing_l` is the wing pair). A part id is the kit id (`A01`). The loadout is `{parts: {position: id}, core, modules: {slot id: module id}, weapons, fire_groups}`.

**Core** (`content/cores/<id>/core.tres`): item fields plus `fit_power` (output). `ShipDefinition` gets `core_size`; a ship takes cores up to that size. The `powerplant` module slot goes away.

**Passive stats:** `stats` is added to the ship stats, the same way as `part_stats`. Order: base, fitted parts, core, modules. Additive only in the first version.

**Active ability:** `ability = {kind, power_per_use, cooldown, duration, params}`. `kind` selects one script in `gameplay/modules/abilities/`. A new module with an existing kind needs no code. An ability that moves the ship (boost) changes thrust force only, never velocity.

## 6. Fit rules (pure function, server and UI use the same one)

`Fit.check(ship_class, loadout, place, item_id) -> {ok, reason, loadout, removed}` (`gameplay/entities/Fit.gd`). `place` is `core`, `part:<position>`, `module:<slot id>` or `weapon:<hardpoint id>`. An empty item id removes the item; removal is always allowed.

1. The place (part position, core, module slot or hardpoint) exists.
2. A part fits only its own ship class and position. A module's category must be in the slot's `categories` list. A weapon goes only to a hardpoint.
3. Item size is not larger than the slot size; a core is not larger than `core_size`.
4. Total `power_draw` of parts, modules and weapons after the change ≤ the core's `fit_power`.

A part swap that removes slots or hardpoints returns the items in them in `removed`; they go to storage. A ship always has a core and one part in each position.

A fit that fails changes nothing.

## 7. Where refit is possible

- Docked at a station with a working `outfitting` service: buy, sell, store, fit.
- Docked in a larger ship (carrier): fit from the carrier's own storage. No buying. Carrier docking does not exist yet; this is the last phase.

## 8. Server and signals

The server owns storage, loadouts and credits.

| Request | Effect |
|---|---|
| `request_outfit_buy(station_key, item_id, n)` | Credits down, storage up. |
| `request_outfit_sell(station_key, item_id, n)` | Storage down, credits up. |
| `request_fit(ship_id, slot_id, item_id)` | Item moves storage → ship; the old item moves to storage. Empty id = remove. |

Owner events: `storage_changed(station_key, items)`, `loadout_changed(ship, slot_id, item_id)` (exists), `economy_result` kinds `outfit` and `fit`.

A refit applies when the ship is built again on undock, so no live stat change is needed.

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

The list for a module, part or weapon swap shows stored items first, then items for sale that can be bought and fitted in one step, with the stat changes.

**Module selection view** (user, 2026-12-23), in 2 sections:
- Top: the fitted module: what it is, its description and its effects.
- Bottom: 2 tabs. Left **OWNED**: owned modules that fit the slot. Right **FOR SALE**: modules that fit the slot and can be bought.

**In-flight ship menu:** similar to the loadout screen, but with no swaps (parts, modules, weapons and their state). The one action: the player can switch each module that uses power on and off. A module that is off uses no power and gives no effect. The player can also change the fire group of each weapon.

## 10. Phases

| Phase | Content | Check |
|---|---|---|
| L1 | Item fields, part entries, cores, `Fit.check`, ship built from the fitted parts, module stats applied at spawn | Headless: fit rules, stat sums, part swap |
| L2 | Loadout per ship, storage, requests | Headless: buy, fit, swap, refusals |
| L3 | Dock FLEET tab and loadout screen | Headless tab check, screenshot |
| L4 | Active abilities (first: one kind) | Headless: cost, cooldown |
| L5 | Carrier docking and refit | Separate spec |

## 11. Saved state

Ship loadouts and station storage: register row in `system-saving.md` §3.

## 12. Open

- The list of module categories.
- Number of tiers: not decided (user: 3 to 8, maybe E to SSS). Proposal (Claude): store a tier as an integer and keep the tier names in one data file, so the count can change. User: names could also be mark I to mark V, and could differ per faction; in that case each faction file holds its tier names.
- Which kinds of part exist, and how many tiers.
- Are the current `variants` kept as starting presets (proposal: yes)?
- First list of weapons, modules and cores.
- Which ability comes first.
- Do all stations sell all items, or does the station role decide?
- Outline colour meaning (`docs/ideas/item-art.md`).
- What happens to stored items when a station is destroyed.
