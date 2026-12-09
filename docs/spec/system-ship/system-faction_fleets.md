# System Spec — Faction Ship Classes and Fleet Mix

Status: draft, not built (2026-12-09). Section 4 lists the open points.

Related: variant generation is tested on branch `feat/shipgen` (`docs/spec/system-shipgen/system-shipgen.md` on that branch).

## 1. Purpose

Each faction flies its own ships. What a system holds depends on the faction's strength there and on what the system needs. Players see new ship variants in each system and may want to capture them (a "collect them all" feel).

## 2. Terms

- **Class:** named and authored by hand, per faction (example: Sol "Luminary"). Holds a template ship, a role and the parameter ranges for the variant generator.
- **Role:** the broad job (fighter, transport, battleship...). Today this is `class_type` and the table in `system-ship.md` §13.
- **Variant:** the ship the generator builds from one class for one system. Unique per system. Variant seed = (galaxy seed, system id, faction, class id).

## 3. Decisions (user, 2026-12-09)

| # | Decision |
|---|---|
| 1 | Classes are named and authored by hand, per faction. Each class has a template ship and the parameters the generator uses. New classes are not generated. |
| 2 | The generator builds one variant of each class per system. |
| 3 | Each faction has its own classes. Roles can match another faction's roles, or not. This asymmetry is wanted. |
| 4 | Which classes appear in a system, and how many, depends on the faction's strength there and the system's needs. Example: a rich faction in a peaceful system has many trade and transport ships, large and small. At a war front, it has many large battleships. |
| 5 | A ship's shape does not need to show its role. Identification is by sensors and UI (`system-sensors/system-ship_identification.md`). |

## 4. Open points

1. **Term conflict with `system-ship.md` §1.** There, "class" is the broad category (fighter, corvette) and "variant" is a named configuration of parts, found in the world and reverse engineered for a blueprint. Here, "class" is a named per-faction design and "variant" is a generated per-system ship. Decide the terms, then update `system-ship.md`. The reverse-engineering idea there may become the capture design.
2. Inputs for the fleet mix: faction strength per system and system needs. These come from economy and war systems that are not built yet.
3. Formula: strength and needs to a list of (class, count).
4. Capture of ships: separate design, later. A captured variant must keep building the same mesh outside its home system (its variant seed travels with it). Capture is hard and not available at the start of the game.
5. Record of seen variants (codex). Do variants get names, or class name plus system?
6. Variant generation viability: depends on the `feat/shipgen` test.
