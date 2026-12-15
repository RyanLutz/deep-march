# Follow camera (Pilot) and free camera with lock (Tactical)

Status: raw (user 2026-12-13). An experiment: the user wants to compare it with the camera of today.

## User's idea

### Pilot mode: follow-behind camera
- The camera follows the player ship from behind and turns as the ship turns.
- The player still aims with the mouse (mouse look).
- The camera turns with the ship only while thrust is applied. A drifting ship can point left or right, and the camera does not follow that turn. When thrust starts, the camera turns to the ship's heading.
- Goal: feel how this compares with the camera of today.

### Tactical mode: free camera and camera lock
- Free camera in Tactical mode.
- Camera lock: double-click any friendly ship to lock the camera on it. Double-click anywhere else, or press W, A, S or D, to release it.
- A locked ship shows a mark: a ring, a pip, or the outline shader.
- When the player enters Tactical from Pilot, the camera locks on the player ship until something releases it.
- A lock only pans the camera to follow the ship (the camera does not turn with the ship).
- While a ship is locked, right-click drag orbits the camera around that ship.

## Conflicts with the specs (Claude's notes)
- `system-camera.md` §1, §4: the camera of today never turns. It looks from above with a fixed world direction, and the tilt goes to 90° (straight down) at the farthest zoom. A follow-behind camera and an orbit need a yaw on the camera, and an orbit at 90° tilt does nothing visible.
- `system-tactical_mode`: right click gives move and attack orders. Right-click drag for orbit must not also give an order (a drag threshold can separate them).
- Tactical W, A, S, D already pan the camera, so "WASD releases the lock" agrees with that.

## Open questions (Claude's)
- Pilot: when thrust starts, does the camera turn to the ship's heading at once or with a smooth turn? Does strafe thrust count, or main thrust only?
- Pilot: how does the cursor offset (camera lead toward the aim point) work with a camera that turns?
- Tactical: does the orbit change only the yaw, or the tilt too? Does the orbit stay after the lock is released?
- Tactical: can the player lock on a neutral or enemy ship, or only friendly?
- Should the follow camera be a setting (both cameras kept), so the experiment can be compared?
