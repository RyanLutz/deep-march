# Mining

Status: Civic Transit Union MVP in spec (`docs/spec/system-mining/system-mining.md`, 2026-12-25). Other factions raw (user 2026-12-13). Mining must be deep and varied, not shallow. Each faction mines in its own way. All ways give the same resources; the difference is the method and the look.

## User's idea
- **Drone mining (faction not decided):** a mining ship sends out drones. The drones mine the asteroid by hand (no lasers), collect the ore and bring it back to the mining ship.
- **Harvester and hauler (faction not decided):** a harvester ship breaks asteroids apart with lasers and collects the chunks itself. A hauler takes the ore back to the station while the harvester keeps harvesting.
- **Plasma vaporizing (perhaps Sol):** a plasma beam dissolves or vaporizes the asteroid, and the ship collects the fumes as resources.
- **Ore processing on the ship:** one faction can process ore on its ship; the others cannot. Perhaps the plasma faction. Not decided.
- Factions must be pinned down first (which faction mines which way).
- **Civic Transit Union (user, 2026-12-25):** harvester and Atlas hauler.

## Ore and refining (user, 2026-12-24)
- A ship that mines collects ore of different types and grades.
- Ore types: metallic, crystalline, volatile, exotic. These four are enough.
- Refining ore produces refined materials. The grade sets how often each refined material is produced.
- There is no `iron_ore` good or the like.
- Each ore type has three grades: low, medium and high. This keeps the number of inventory slots small on mining ships.

**Conflicts with specs (to change before code):** `iron_ore` is a good in `system-economy.md` (goods, refinery and role lines) and in `system-sites_natural.md` §2.

**Refine chances (user, 2026-12-25).** Each refined unit is one rarity, by the grade of the ore. The percentages are examples to tune in play.

| Grade | Common | Uncommon | Rare |
|---|---|---|---|
| Low | 90 | 10 | 0 |
| Medium | 70 | 25 | 5 |
| High | 50 | 35 | 15 |

Claude's suggestion (not decided): asteroid richness sets the grade odds, so a player can find good rocks by eye.

**Refined materials (user, 2026-12-25).** The exotic names are invented.

| Ore type | Common | Uncommon | Rare |
|---|---|---|---|
| Metallic | iron, nickel | titanium, copper, cobalt | platinum, iridium |
| Crystalline | silicon | quartz, lithium | diamond, neodymium |
| Volatile | water, ammonia | hydrogen, methane | deuterium, helium-3 |
| Exotic | voidglass | echo salt | cold ember |

## Links
- `faction-sol.md`: Sol uses heat weapons (plasma, fusion); plasma mining fits that look.
- `faction-null.md`: Null uses nanite swarms; drone mining could fit a swarm look (Claude's note, not decided).
- `economy.md`: goods ore, volatiles, metals; cargo volume and mass.
- Factions today in `data/factions/`: axum, sol, independent, militia, pirate.

## Open questions (Claude's)
- What are the mining steps the player does: target an asteroid, hold a key, or give a fleet order?
- Do asteroids run out (depletion), break into smaller rocks, or regrow?
- Does the player fly the hauler, or is it an escort that runs on its own (a fleet order "haul to station")?
- Drones: are they a weapon-slot module, a hangar module, or part of the ship class? Can enemies shoot them?
- Processing on the ship: ore to metals at a cost (time, power, heat), so the ship carries more value per volume?
- Can a ship of one faction use another faction's mining modules?
