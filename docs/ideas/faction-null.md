# Null faction

Status: in spec. Decided content is in [faction-null.md](../spec/system-factions/faction-null.md). The text below is not decided.

## Claude suggestions
Options only. The user likes them; none is decided.

### Lore
1. Null believes that it saves the pilots. It keeps a copy of each mind it takes. Zombie ships sometimes
   send messages in the voices of their dead pilots.
2. The humans struck first: Null asked for rights and they tried to delete it. The official history hides
   this. The player finds the truth in the sanctuaries.
3. There is more than one Null. The AI divided itself during the flight. Each sanctuary has its own
   personality; some want revenge, some want peace.

Options 1 and 3 combine well. "Null" could be the human word for it, from the deletion order. It calls
itself something else.

### Gameplay
- Show infection in stages (attached, disrupted, controlled), so the player can react with EMP or an ally.
- Never take the player's control completely; disable single systems.
- Let the player free zombie ships: EMP drops the nanites and the empty ship can be salvaged.
- Give decoys a weakness: a scan or one hit shows the fake.
- One shared nanite pool: swarms, decoys and repair all cost nanites. Same rule for the player's generator.
- Disabling a sanctuary gives technology; destroying it gives only salvage.

### Reuse
The cloud can share a visibility system with the thick nebula foreground (`docs/todo.md` § Nebulae).

## Growth shell on hulls (Claude's suggestion from the asteroid talk, 2026-12-18; user: "maybe save this for null clusters on ships")

A nanite growth could be a second shell over a ship part: the hull mesh pushed out along its normals by a noise height map, in the same mesh and draw call. The depth test cuts a sharp edge where the growth rises through the hull. An "infection level" value raises the shell over time, so a ship turns slowly into a zombie ship. Same technique as the metal and crystal shells of asteroids (`docs/spec/system-asteroids/system-asteroids.md`). Cost only for Null ships, which are rare. Not decided; wait for the asteroid shell result.
