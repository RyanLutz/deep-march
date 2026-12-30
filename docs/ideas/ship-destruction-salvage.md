# Ship destruction, husks and salvage

Status: raw (user 2026-12-13).

## User's idea
- A ship that takes enough damage but is not thoroughly destroyed becomes **disabled**: the pilot is incapacitated, and the ship can be salvaged.
- Tiers of destruction. When a ship is destroyed, at least 25 % of its cargo and modules are destroyed and cannot be recovered. At the far end, the ship is fully destroyed and nothing can be recovered.
- **Fully destroyed:** the ship is gone. Some cargo pods may float near the place where it was, and a ship can pick them up.
- **Not fully destroyed:** a **husk** remains.
- A husk can be **towed or captured** and brought to an owned or friendly station. There it is **reverse engineered**: the player gets technologies and resources from it.
- A husk can also be **mined** directly for resources. Mining gives no technology.

## Links
- `faction-null.md`: an EMP frees a zombie ship, and the empty ship can be salvaged. Disabling a sanctuary gives technology; destroying it gives only salvage. The same rule as here: intact = technology, broken = resources.
- `economy.md`: `salvage` is a good; the station spec has `salvage_yield`.
- `friendly.md`: what counts as a friendly station.
- `towing.md`: how a husk is towed.
- `technology-research.md`: what reverse engineering gives.
- `player-death.md`: what happens to the player's own ship (can the player's ship become a husk that others capture?).

## Open questions (Claude's)
- What sets the tier: the overkill damage past zero hull, the weapon type, or a random roll?
- Is "disabled" its own state before destroyed (the ship stops, can be boarded or captured), or only the result of a kill that did not overkill?
- How does a ship tow: a tow module, a tractor beam, or physics joints? Towing must obey the physics-only rule (thrust moves the husk too).
- Does a husk despawn after some time? Husks in many locations cost memory and network.
- Is there a technology / research system for reverse engineering to feed? None exists yet.
- Can a captured husk be repaired and flown, or only taken apart?

## Damage visuals (user 2026-12-13, tried as a preview, not built)
- **Damage phases:** scorch marks, dead lights, embers. One shared shader on the intact meshes, so variants need no new models.
- **Husk:** about 50 % of the skin is missing and about 20 % of the frame is missing. The frame follows the ship's shape: it starts at the hard edges and goes inward. Some struts are snapped. Some sub-components show.
- **Fully destroyed:** the core flashes and bursts. The other parts drift apart, spin, cool and fade. Visual only.
- **How the preview worked:** all in Godot at run time, no baked textures. Noise cuts the skin. A script builds struts from each mesh's edges sharper than 28 degrees.
- **For the real build (Claude's suggestion):** the ship factory builds one merged frame mesh per part on first use and caches it. The damage pattern comes from the ship ID, so all clients see the same holes. The dedicated server skips it.

## Salvage beacons (user, 2026-12-17)
- A salvage beacon is a marker that a ship drops on a wreck to claim it. It comes from the old "salvage claim marker" prop idea, which was dropped from `system-sites_prop.md`.
- Use as a salvage surveyor: mark wrecks and cargo so that your other ships come and pick them up. This could be a new gameplay dynamic.
- A beacon is also dropped on death (user): when a ship dies, it leaves a beacon on its own wreck.
- Claude's note, not decided: a husk already records its owner, so a beacon would add the "mark and send others" part and a warning to other players. Fleet orders to collect a marked wreck are open.

## Husks at death (user, 2026-12-30)
- A dying ship sometimes stays for a short time and cracks apart before the blast. It must not happen at every death.
- The user wants to introduce husks on the weapons branch at a good time. Tabled for now.
