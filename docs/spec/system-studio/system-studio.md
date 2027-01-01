# System Spec — Data Studio

**User 2027-01-01:** one place that groups the developer tools. Built 2027-01-01 (`ui/Studio.gd`).

## 1. Access

The main menu shows DATA STUDIO only in debug builds (`OS.is_debug_build()`).

## 2. Behaviour

The studio is a DATA STUDIO button at the bottom centre of all tool scenes. It opens a menu of the tools. It is a child of the window root, so it stays when the scene changes.
A tool button changes to the tool's own scene. MAIN MENU removes the studio and returns to the menu.
At each change the studio sets `Engine.time_scale` to 1, turns 3D drawing on and sets the window title.
Tools do not know about the studio, and each tool scene still runs alone.

## 3. Tools

| Tool | Scene |
|---|---|
| Weapon Lab | `test/WeaponLab.tscn` |
| Effects Lab | `test/EffectsLab.tscn` |
| Asteroid Lab | `test/AsteroidLab.tscn` |
| Station Builder | `ui/StationBuilder.tscn` |
| Ship Viewer | `scenes/tools/ShipViewer.tscn` |

A new tool is one entry in `Studio.TOOLS`.

## 4. Not in this version

Live data reload in a running game. Unsaved changes are not checked when you change tools.
