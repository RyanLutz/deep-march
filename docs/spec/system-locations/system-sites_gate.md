# Gate Sites
*Tier 3 — Starter spec for the sites system. Status: starter, written 2026-12-15. Not built. Parent: `system-sites.md` (rules, resources, generation). Source: user design session 2026-12-15 (`docs/ideas/jump-gates.md`).*

Rules of the parent spec apply here: sites are hidden until found (§6), natural sites ignore local population and population-driven sites follow it (§4.1, §5), sites use their own RNG stream (rule 7), and every count is data set in play. Placeholder content is allowed first; fleshing out is in `docs/todo.md`.

## Scope

Gates between systems. Two kinds, both location kinds (`system-sites.md` §5.1): the common `jump_gate` and the very rare `ancient_gate`. Plus the ancient ruin that gives codes. Category `gate` for the gate sites (add to `SiteDefinition.category`).

## Decided

| | Common jump gate | Ancient gate |
|---|---|---|
| Count | About 2 000 for now (about 1 000 pairs) | About 100 |
| Link | A pair: each gate has one partner | A network: a gate can lead to many gates |
| People | Populated, patrol, traffic | None. No people, hidden mysteries |
| Range | A little beyond the normal jump radius; faster and cheaper than a jump | Far across the galaxy |
| Access | Free | Access codes |

- Placement is a galaxy-level pass, not a per-system chance (`jump-gates.md`).
- Codes: a code unlocks one destination gate for good. When the player activates a gate they see the list of discovered codes and pick one. Visiting a gate gives its code. A code alone is enough to travel there. The player never types a code. Each ancient ruin points to one gate, fixed by the generator.
- Common gate partner is within a little more than the normal radius; the generator picks it by seed.

## Placeholder first

A gate is a ring mesh with a pair id. Use sets the destination by id and uses the warp transition (`system-warp_transition.md`).

## Open (to flesh out)

- Cost and speed of the common jump (fuel, time, credits).
- The ancient gate network graph: how many links per gate, spread, any hub gates.
- The warp effect and arrival at a gate.
- What the ancient mysteries are (events, ruins, lore).
- Galaxy map change: gates as extra links, and the reach of 3 to 6 systems (`galaxy-population-density.md`).
