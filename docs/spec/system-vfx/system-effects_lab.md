# Effects lab

**Status: APPROVED for build (user, 2026-12-31).** Design: Figma file "UI", page "Effects Lab" (library, editor, add atom, new composite, color popover).
Related: `system-effects.md` (data), `../system-weapons/system-weapon_lab.md` (projectiles).

## 1. Goal

See, change and make composite effects. A composite is the unit that a projectile, a ship or a surface uses by its id.

- The **effects lab** owns the composites: atoms, layers, timing, look.
- The **weapon lab** owns the projectiles: which composite each slot plays, and the values that this projectile overrides.

**Systems protocol.** *More things like this later?* Yes: any new composite or atom shows without code, because names, members, defaults and users
come from the resources. *A similar system already?* Yes: the Effects tab of the weapon lab. Its code moved here; both labs share the file code,
the controls and the color popover.

Start: `Godot --path . res://test/EffectsLab.tscn`. `-- --open <id>` opens one composite. `-- --shots <dir>` saves a picture of each screen.

## Shared patterns with the weapon lab (user 2027-01-01)

- **Buttons** (`../system-ui/system-ui_design.md`): primary (filled) for the main action of a view (+ NEW COMPOSITE, EDIT, SAVE, CREATE, ADD),
  danger for DELETE, tertiary for `< LIBRARY`, icon buttons for copy layer, remove layer, back to default and close.
- **Lists** (composites, atoms) are flat rows with a line below. The type filters are a tab row.
- **Form rows:** label, one field area of equal width (a value with its ± shares it), one last column for the icon button of the row.

## 2. Library

- **List:** one row per composite: id, description, atoms, number of users. A click selects it.
- **Search:** id, description and atoms. **Filters:** the first word of the id. A word with one composite only is under OTHER.
- **Details:** description (can be edited), preview with PLAY and LOOP, atoms, users by name, and EDIT, DUPLICATE, DELETE.
- **+ NEW COMPOSITE:** a name and an optional description. It starts blank and opens in the editor. A name has `a-z`, `0-9` and `_`, starts with a
  letter, and is not in use.
- **DUPLICATE:** asks for a name, copies layers and overrides, shares the atoms, and opens the copy.
- **DELETE:** names all users and asks again. It does not change the users: they lose the effect.
- **SAVE and RESET** show here only when something is not saved. New, copied and deleted composites change the files at SAVE. A deleted folder goes to the
  system trash.

## 3. Editor

- **Top bar:** < LIBRARY, the name, a warning when two or more users share the composite, RESET, SAVE AS COPY, SAVE.
- **SAVE** and **RESET** work on the open composite and the atoms of its layers (user 2027-01-01). In the library they work on all that is not saved.
- **SAVE AS COPY** asks for a name, writes the edits of this composite to the new one, and puts the first one back to its file.
- **Timeline = layers.** One row per layer, in order: number, atom, delay, bar. There is no other layer list. Drag the bar: delay. Drag the row: order.
  A click selects the layer. A dim bar to the right edge runs until stop.
- **+ ADD ATOM:** a list of all atoms on the left, the members of the selected atom with their defaults on the right, ADD. The new layer is last.
- **Layer panel** (right): a header with the layer name and icon buttons for copy and remove, then the values in the groups timing, look and motion. Only values that do something show.
- **Value style (user, 2026-12-31):** all titles and values are in normal bright text, because grey reads as disabled. A value that is set on this layer has
  an accent border, and a reset icon at the end of its row that puts it back. A default has a plain border and no icon.
- **Random per play (user, 2026-12-31):** a `±` field is on the row of its value: delay, scale, life, offset, count, speed (on speed max; it moves both).
  It shows only where the atom has the value. `chance` is the first row of timing. `spin` is in motion. The reset icon of a row puts back the value and its ±.
  A line names the layers that roll together (`system-effects.md` §4 Random per play).
- **Timeline:** a faded block shows the range of the delay. The percent at the right end shows a chance below 100.
- **Atom** (closed, below the values): change the atom of the layer, and the base values of the atom. A warning gives the number of composites that share it.

## 4. Preview

- The game's renderer, compositor and environment (`data/space_environment.tres`), seen from above. The view fits the composite. The wheel zooms.
- PLAY, LOOP, 0.25x and 1x (time of the whole lab), GRID.
- **MOVING SHOT:** a real shot plays the composite, through the projectile code of the game. The lab takes the first projectile that uses the composite,
  without its triggers and without its slot overrides, so that the composite shows as it is. No projectile uses it: a body or a streak flies as `coast`,
  a `beam` atom as `instant`, all others as the trail of a `thrust` shot. It starts on for composites with a body, a streak, a trail or a beam, because a
  still play shows nothing of them, or not enough.
- `data/effects_lab.tres` (`EffectsLabConfig`) has the speed of the shot, the view sizes and the grid step. The speed is slow, so that the shot can be seen.
- An edit shows at once: a running effect starts again.
- **Offset range:** a dashed circle shows where the selected layer can land. Not on a moving shot.
- **HOLD ROLL:** each play repeats the last random result, also after an edit, until the button is off or another composite opens. The corner of the preview shows
  the number of the roll. The view fits the full range.

## 5. Color

- The panel shows a swatch. A click opens a popover: preview bar, and sliders for R, G, B and A.
- Each slider goes from 0 to 4 with a mark at 1. Above 1 the color glows (HDR). A value above 4 in a file stays until its slider moves.
- Colors above 1 are saved as they are. The gradient editor uses the same popover for its points, and so does the weapon lab.

## 6. Two labs at the same time

Both labs can be open. Each looks at the files of effects, weapons, projectiles and modules one time per second, and before each SAVE.

- **A file changed on disk and has no edit here:** the lab loads it again, at once.
- **A file changed on disk and has an edit here:** SAVE does not write it. A warning names it: KEEP MINE (the next SAVE writes it) or LOAD THE FILE (the edit
  is lost).
- The same rules hold for new and deleted files, and for a change by the Godot editor or by git.
- **Open in effects lab** (weapon lab): starts the effects lab, or sends the id to the one that this weapon lab started before.

## 7. Files

`test/EffectsLab.gd` (screens), `EffectsLabEditor.gd` (layer panel), `EffectsLabTimeline.gd`, `EffectsLabStage.gd` (preview),
`core/resources/EffectsLabConfig.gd`. Shared with the weapon lab: `test/WeaponLabFiles.gd` (new, delete, save, reset, changed files, users),
`WeaponLabPanel.gd`, `WeaponLabColor.gd`, `WeaponLabLifeField.gd`, `WeaponLabEffects.gd` (rows).

`test/EffectsLabCheck.tscn` (headless) checks the list, new, duplicate, delete, drag, reset, a color above 1 after a save, and the changed file rules,
the random values (in their range, HOLD ROLL repeats, zero changes nothing, a burst stays together).

Saved state: none.
