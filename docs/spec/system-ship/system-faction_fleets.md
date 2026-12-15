# System Spec — Faction Ship Classes and Fleet Mix

Status: draft, not built (2026-12-09). Section 4 lists the open points.

Related: variant assembly is in `docs/spec/system-shipgen/system-shipgen.md`, Kit assembly in the game.

## 1. Purpose

Each faction flies its own ships. What a system holds depends on the faction's strength there and on what the system needs. Players see new ship variants in each system and may want to capture them (a "collect them all" feel).

## 2. Terms

- **Class:** named and authored by hand, per faction (example: Sol "Luminary"). Holds a part kit and a role.
- **Role:** the broad job (fighter, transport, battleship...). Today this is `class_type` and the table in `system-ship.md` §13.
- **Variant:** the ship Godot assembles from the class kit for one system. Unique per system. Variant seed = (galaxy seed, system id, faction, class id).

## 3. Decisions (user, 2026-12-09)

| # | Decision |
|---|---|
| 1 | Classes are named and authored by hand, per faction. Each class has a kit of Blender parts. New classes are not generated. |
| 2 | The generator builds one variant of each class per system. |
| 3 | Each faction has its own classes. Roles can match another faction's roles, or not. This asymmetry is wanted. |
| 4 | Which classes appear in a system, and how many, depends on the faction's strength there and the system's needs. Example: a rich faction in a peaceful system has many trade and transport ships, large and small. At a war front, it has many large battleships. |
| 5 | A ship's shape does not need to show its role. Identification is by sensors and UI (`system-sensors/system-ship_identification.md`). |

## 4. Open points

1. **Terms (user 2026-12-14).** `system-ship.md` §1 stays correct: a variant is a combination of parts. Godot assembles it from the seed (`system-shipgen.md`, Kit assembly in the game). Reverse engineering a variant into a blueprint stays, and may become part of the capture design.
2. Inputs for the fleet mix: faction strength per system and system needs. These come from economy and war systems that are not built yet.
3. Formula: strength and needs to a list of (class, count).
4. Capture of ships: separate design, later. A captured variant must keep the same parts outside its home system (its variant seed travels with it). Capture is hard and not available at the start of the game.
5. Record of seen variants (codex). Do variants get names, or class name plus system?
