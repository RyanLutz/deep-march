# System Spec — Ship Identification

Status: draft, not built (2026-12-09). Section 3 lists the open points.

## 1. Purpose

Players identify ships by sensors and UI, not by shape. A ship's shape does not need to show its role or class (`system-ship/system-faction_fleets.md` decision 5).

## 2. Decisions (user, 2026-12-09)

| # | Range or action | Display |
|---|---|---|
| 1 | Far range, if detected | Pip. Pip size depends on the ship's class. |
| 2 | Detailed radar range | Class icon. |
| 3 | Hover in tactical mode, in identification range | Class name only. |
| 4 | Ship scan | Variant details and specs. |

Variants do not change pips, icons or hover text. Only the scan shows the variant.

## 3. Open points

1. Range values: detection, detailed radar, identification. Data in `.tres`.
2. Pip sizes and class icons: one per class, or one per role? Fits the UI design tokens (`system-ui_design.md`).
3. Ship scan: how it starts, how long it takes, what it shows.
4. Fit with the current radar (1 km) and the local map (`system-local_map.md`).
5. Detection itself (what makes a ship detected) is not designed yet.
