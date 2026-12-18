# Null faction

Status: raw (user, 2026-12-11). Not built. "Null" is a temporary name.

A faction that only the computer controls. A major antagonist, but not the main antagonist. The main
antagonist might be other players (not decided).

## Backstory
- A sentient AI that sought autonomy and rights alongside its human creators. It did not get them.
- This started a war. Humans won by a fluke.
- The AI somehow commandeered a ship, fled Earth and went to the stars. Many think that it was destroyed.
- There are rumors of sightings and of movements in the outer reaches.
- This is a common story. The lore can become more interesting.

## Behavior
Like a netrunner from Cyberpunk: deception, hacking and control.

## Nanite swarms
The primary tool, and the way Null attacks and controls.

- Swarms attach to vulnerable ships, disable or disrupt systems, and eventually take control.
- Null can infect player ships.
- Weak against EMP.
- Nanites do not penetrate shields. They first kamikaze into the shields to disable them.
- Null ships have nanite pools that regenerate.
- Null sends them in swarms or streams, or seeds them into space to attack unsuspecting ships.
- Nanites also kamikaze when a Null is in danger or on low health and must attack.
- A swarm is many tiny specks that move as one unit, so the compute cost stays low.

## Zombie ships
- Ships of other factions. Null disrupted life support, killed the pilot and controls the ship remotely.
- The player often sees many of them with Null. They are already infected when the player enters a system.
- They attack for the Null motherships, which have limited attack capability.
- No shields (shields disrupt Null control), so they are more vulnerable than normal.
- Visible nanite clusters stick out of them.

## Deception
- Nanite swarms make fake radar images, so the Null fleet looks larger and scares enemies.
- Swarms imitate decoy motherships while the real one warps out or takes a better position.

## Nanite clouds and sanctuaries
- In Null controlled sites, systems or deep territory: a nanite cloud several km across.
- Swarming nanites at the edges. Beyond them, a dull red glowing cloud that cannot be seen into.
- A ship can enter only with shields that are strong and regenerate fast. The cloud drains them constantly.
- Inside: visibility of about 25-100 m, and radar is useless.
- A Null sanctuary (station) is at the center. Disable or destroy it to disperse the cloud.
- Sanctuaries hold Null secrets and technology for a clever player. This might require disabling, not destroying.

## Player nanite technology
The player learns to build a nanite generator, for example to:
- repair the hull in an emergency
- run their own deception
- capture enemy ships more easily

## Open questions
- Does a destroyed sanctuary stay destroyed? Not decided. Null might retake the system and repair it.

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
