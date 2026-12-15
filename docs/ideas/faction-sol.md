# Sol faction

Status: decided (user, 2026-12-08). Faction data built; the rest is not built.

Faction data: `data/factions/sol.tres`. Model style: `assets/blender/README.md` § Sol.

- A sun-worshiping cult that harnesses the power of the sun.
- Ships are slower and harder: more hull points and more mass. No armour system.
- Weapons are mostly plasma and fusion, and they do heat damage.
- Standing depends on what the player does. The player may be able to join Sol later.

Heat damage has two parts. Both need the weapons spec interview first ([todo](../todo.md)).
1. Damage types `plasma` and `fusion`: strong against hull, weak against shields.
2. Heat collects on the target and causes an effect (for example damage over time, or weapons that stop).

First two weapons (concepts only, not built):
- **Plasma cannon** (small): slow, heavy bolts. High damage per hit, easy to dodge at long range.
- **Fusion beam** (small): short range, high damage over time, high weapon heat.

Standing needs a design (user, 2026-12-08).
