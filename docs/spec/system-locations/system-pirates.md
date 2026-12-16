# Pirates
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. First scope built (S6). Parent: `system-sites.md` (§5.1 `pirate_hideout`, §10 spawns). Source: user decisions (`docs/ideas/pirate-presence.md`, `docs/ideas/faction-pirate.md`; ideas, not authoritative).*

Rules of the parent spec apply here: sites are hidden until found (§6), sites use their own RNG stream (rule 7), every count is data set in play, and ships move by thrust only. Fleshing out is in `docs/todo.md`.

## Scope

The pirate faction (`data/factions/pirate.tres`) in the world: where pirates live, what spawns, and later the raids out of their hideouts.

## Decided and built (S6, placeholder values)

- **Hideout.** Location kind `pirate_hideout` (`system-sites.md` §5.1 S6): rare (`chance` 0.1 per system), owner `pirate` fixed by the kind (`LocationKind.owner`), one small pirate station, a black market marker, a minefield placeholder, a small asteroid cluster, a debris field for the wreck graveyard. Never the arrival, never the start location.
- **Raiders at home.** The hideout spawns 4 raiders (chance 0.8) at its pirate station: the one placeholder raider (`axum-fighter-1`, `axum_fighter_patrol`, AI profile `default`). They loiter at the station and engage players in detection range. Existing AI only.
- **Belt raiders.** Unowned belts keep the 60 % chance of 3 raiders. Owned belts spawn none (spawn-table `owner: "none"`, `system-locations.md` §4.4).

## Open (to flesh out)

- Raids (`pirate-presence.md`): pirates warp from their controlled systems into nearby lawless or unsecured systems. Open: spawn rules, the cap per region, which systems are sources and targets, when a system counts as unsecured.
- Hideout placement "far from civilization": needs the `lawlessness` stat (`system-sites.md` §12 point 14); then an `any_of` condition replaces the flat chance.
- More ship roles from the Corsair kit (`faction-pirate.md`: skiff to man-o'-war) to replace the placeholder raider.
- Pirate station behaviour: docking rules for players, black market (`system-sites.md` §12 point 10), turret platforms, patrol checkpoint.
- Minefield damage (`system-sites_hazard.md`).
- Faction relations: hostility is the `enemies` group and the `player` detection group today, not faction data.

## To confirm: raider repopulation (user idea, 2026-12-16)

Raiders at a hideout may refill by economy tick, capped, with the same catch-up count as natural sites (`system-sites_natural.md` §4). Saved state: `system-saving.md` §3. Confirm when pirate presence is fleshed out.
