# Godot 4.7.2 to 4.8 migration (2026-12-18)

Source: https://docs.godotengine.org/en/4.8/tutorials/migrating/upgrading_to_godot_4.8.html

## Done
- `Deep March.csproj`: `Godot.NET.Sdk/4.8.0`. net10.0 already set. `--build-solutions` succeeds.
- `project.godot`: feature tag "4.8"; `gui/common/auto_focus_strategy=0` (Legacy) written explicitly.
- Binary: `/Users/ryan/Applications/Godot_4.8_mono.app/Contents/MacOS/Godot`. 4.7.2 is legacy.

## Applies to us
- Focus strategy: default Balloon applies to new projects only. We keep Legacy (value 0). Try Balloon later in a UI pass.
- .NET 10 minimum: met.

## Does not apply (grepped, no use)
- `Image.compress` / `compress_from_channels` (`astc_format` to `profile`), `generate_mipmaps`: not used outside tools.
- MSDF scaling fix: all fonts import with MSDF off, so `msdf_legacy_scaling` is not needed.
- `Node3D._enter_world/_exit_world`, `ClassDB.can_instantiate` global classes, DisplayServer cutouts/safe area/orientation, Skeleton3D, BlendSpace2D `triangles`, GDScript inner-class inheritance, GDExtension shadowing, `access_resolved_depth`.
- New defaults for new projects only (multi-bounce AO, joypad unfocused ignore): not in our `project.godot`, so unchanged.
- New built-in fullscreen shortcut (Alt+Enter, Ctrl+Cmd+F on macOS). Setting `display/window/size/enable_toggle_fullscreen_shortcut` can disable it. We have no fullscreen toggle of our own.
- Gamepad gyro auto-calibration: no gyro use.
- No Jolt entries on the page.

## Add-ons
- `addons/godot_ai` 4.4.2 uses `ClassDB.can_instantiate` and `AnimationNodeBlendSpace2D.triangles` (read via `get("triangles")`, safe). Editor-only tooling. See results below.
- `addons/godot_dotnet_mcp` 1.3.0 is present but not enabled.

## Results (4.7.2 baseline vs 4.8, 54 headless checks plus windowed runs)
- All checks match 4.7.2 (pass/fail counts), except `StanceCheck` (see below). `PhysicsOnlyCheck` StarField 4 vs 3 unchanged.
- New at exit only: `ObjectDB instances were leaked at exit` warning and 1 to 2 more leak lines. No new SCRIPT ERROR or Parse Error.
- `StanceCheck` "repeat attack, same target" (extra TACTICAL_ATTACK entries) failed 2 of 4 runs on 4.8, 0 of 4 on 4.7.2. Timing sensitive AI test; not traced.
- `LocationWarpTest`: 4.7.2 had 5 FAIL (4 brake, 1 formation), 4.8 has 4 FAIL (4 brake). Same known fails.
- `PhysicsMotionCheck`: Cruise 0 over, Traffic 0 over (contacts skipped 512 to 1247).
- `PerfProbe`: fps 119 to 120, proc 9.1 to 9.8 ms (4.7.2: 9.4 to 10.4 ms). VRAM reads 902 MB on 4.8 vs 482 MB on 4.7.2.
- `StationViewLiveTest` screenshots: no visible difference (text, planet, sky).
- godot_ai 4.4.2: loads in the 4.8 editor; editor use not tested here (headless only).

## Follow-up (2026-12-18)
- StanceCheck "repeat attack, same target": 10 runs each, 4.7.2 0 fails, 4.8 5 fails. Cause: an escort shot hits the player ship (victim 7, attacker 8, an escort), so the Defensive fan-out orders every escort to attack escort 8: TACTICAL_ATTACK re-entered with a new target. Not an engine break: no friendly-fire filter exists; 4.8 timing changes how often the escort lines up on the player. Todo line added.
- VRAM 482 MB (4.7.2) vs 902 MB (4.8): the Godot counter `RENDER_VIDEO_MEM_USED` changed. Process memory (ps rss) was about 909 MB on both, fps 119 to 120 on both. Not a real increase.
