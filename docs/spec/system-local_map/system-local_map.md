# System Spec — Local Map

Status: approved and built 2026-12-04.

## 1. Purpose

The local map shows the current location (radius 100 km). The radar shows only 1 km.
It is the third map view: **LOCAL**, SYSTEM, GALAXY.

## 2. Decisions (user, 2026-12-04)

| # | Decision |
|---|---|
| 1 | The local map is a full screen map. There is no corner minimap. |
| 2 | The player can give orders on the map. |
| 3 | ~~All objects in the location are always known. There is no sensor range.~~ Changed 2026-12-17 (Build 10, `system-discovery.md`): bodies are contacts; names and kinds follow discovery. A body (asteroid kind) of an unknown site, flotsam or a loose asteroid shows only within `SitesConfig.contact_range_m` of the controlled ship; a body of a known site shows at any distance. Stations show only when their site is known. Ships are unchanged (sensors not designed). |

## 3. Window

- The local map is a view in the `SystemMap` window. It uses the same panel and view switch.
- `ui/local_map/LocalMapView.gd` (new) draws the map and handles the mouse.
- `SystemMap.gd` gets the LOCAL button and swaps the view and the side list.
- Key: M opens the map window on this tab; 1 shows it from another tab. M or Esc closes the window (`system-galaxy_map.md §4.1`). The window fills the screen.
- The window emits the existing `system_map_toggled`. Thus ship input is neutral while the map is open.
- The map is client UI. It reads the shown instance's `EntityRegistry`, as `Radar` does.
  The server already replicates all ships and asteroids of the location. There is no netcode change.

## 4. View

- North up: world X is right, world -Z is up. This agrees with the radar.
- The map opens centred on the controlled ship, with a half-height of `LOCAL_MAP_START_HALF_M` (5 km).
- Mouse wheel: zoom at the cursor, from 1 km half-height to the full location.
- Middle drag: pan.
- It draws: the location boundary, a scale bar, asteroids, stations, and ships; the contact range ring
  around the controlled ship (`BORDER`) and, while a scan runs, the scan range ring (`TAC_ACCENT_DIM`).
- Site bodies: a body of a known site is a filled `TEXT_SECONDARY` dot named `<site name>   [<category>]`;
  a contact (unknown site) is a hollow `TEXT_MUTED` ring named `Contact   [unknown]`. Loose asteroids stay
  filled `TEXT_MUTED`. A scan-marked ore body is a filled `ACCENT_DIM` dot named `<ore> (<grade>)   <n> units`
  (`system-mining.md` §4.6). Hidden types (`hidden_until_scanned`: mines, hidden flotsam) show only after a scan.
- SCAN button (top right, `UITokens.style_button`) and the `scan` action (C): `request_scan` (`system-discovery.md` Build 10).
- Ship colors: own ships `TAC_ACCENT`, controlled ship `ACCENT`, hostile `STATUS_DANGER`,
  all others `TEXT_SECONDARY`. Stations `TEXT_PRIMARY`. Asteroids `TEXT_MUTED`.
- A marker has a minimum pixel size. A station draws at its true radius when that is larger.
- Own ships with a move order show their path line (`group_path_changed`).
- Names show on hover, on a clicked object, and on a single selected ship. A group selection shows
  rings only, because its names overlap.
- The side list shows stations first, then own ships. A row click selects and centres the object.
- The hover or selection text shows name, type, and distance from the controlled ship.

## 5. Selection and orders

The controls agree with Tactical mode. The map keeps its own selection.
When the map opens, all own ships are selected.

| Input | Result |
|---|---|
| Left click on an own ship | Select it. Shift adds or removes it. |
| Left drag | Box select own ships. |
| Left click on another object | Show its data. The ship selection does not change. |
| Right click on empty space | `request_tactical_move(ids, point, "replace")` |
| Right click on a station | `request_tactical_dock(ids, station_key)` |
| Right click on a hostile ship | `request_tactical_attack(ids, id, "replace")` |
| Right click on an asteroid | `request_tactical_mine(ids, id, "replace")` |
| `tactical_stop` key | `request_tactical_stop(ids)` |

- The requests are the existing ones. The server does the ownership checks.
- A move point outside the boundary is clamped to the boundary.
- In Pilot mode, pilot control cancels the order of the controlled ship (N-20). Thus an order that
  includes the controlled ship first changes the mode to Tactical (user, 2026-12-04). Tab returns
  control to the player and cancels the order.
- During an own warp transit, the LOCAL button is disabled.

### Station DOCK button (user 2026-12-08)

A click on a station shows a DOCK button next to it. The button emits `request_dock(station_key)`:
the controlled ship and its escorts dock, as with the dock key. Beyond `dock_request_range_m` the
button is disabled and shows the distance. Right-click orders do not change.

## 6. Performance and style

- `_draw()` only. The view redraws each frame while it is visible.
- Metric: `LocalMap.draw`.
- All colors and sizes come from `UITokens`. It reuses the `MAP_*` tokens.

## 7. Not in this version

Corner minimap, sensor range for ships, order queue (Shift right click), context menu for own ships, waypoints.

## 8. Check

`test/LocalMapCheck.tscn` (headless):

- World to view and view to world agree after zoom and pan.
- Each right click target emits the correct request with the selected ids.
- A move point outside the boundary is clamped.

The contact and known tiers are checked in `test/DiscoveryCheck.tscn` (`LocalMapView.tier_of`).

## Pan and window (user 2026-12-21)

Pan on LOCAL and SYSTEM: right drag, middle drag or a trackpad two-finger gesture (SYSTEM also left drag). On LOCAL, a right click without a drag still gives an order (on release). The window background is `MAP_BG_ALPHA` (80 %) opaque. The list is narrow (`MAP_LIST_WIDTH`), laid over the right side of the map, with no background of its own.
