# Sol "Zenith" class — build journal

Files: `ship.blend` (model), `zenith.py` (template script, parameters at top), `journal/` (screens).
Method: build freely in Blender first, flag Godot problems, rebuild within Godot limits later.

## Faction rules (Sol)

- Every Sol ship starts with a round core, or cores, visible at the centre.
- The core is where fusion happens. Sol has perfected fusion power.
- Core size depends on the class.

## Step 1 — Core (2026-12-10)

![core](journal/01-core.png)

User: "This Zenith class should have a core radius of 3 meters. I'm thinking a uv sphere with 32 segments and 16 rings."

Built: UV sphere, radius 3 m, 32 segments, 16 rings, smooth shading, 960 triangles. Object `core_1-orb`.

Why UV sphere, not icosphere: straight rings and segments give clean lines for colour bands and grooves.

| Parameter | Zenith value | Changes between variants? |
|---|---|---|
| Core radius | 3 m | No. Set by class. |
| Core count and arrangement | 1, centre | No. Set by class. |
| Core colour | secondary (gold) | No. |
| Core decorations | none yet | Maybe (Detail level). |

Godot: no problem. It is a revolved half circle.

### Colour and variance

User: core is secondary. "The variance arrangement are by class only. No variance of core within a class except for decorations maybe."

![core in Sol colour](journal/01-core-gold.png)

## Step 2 — Nose, first form (2026-12-10)

![nose](journal/02-nose.png)

User: "create another uv sphere centered on x0 y3 z0 ... select all the vertices, rotate 90 degrees around the y-axis so the sphere is essentially tilted on its side, and then scale it down to where about 1m of core sphere is visible on either side." Colour: primary. More steps to follow.

Built: UV sphere at (0, 3, 0), radius 3 m (agent assumption: the radius was missing from the message), turned 90° about Y, scaled along X only to 4 m wide. Result 4 × 6 × 6 m (width × length × height). Object `appendage_1-nose`.

| Parameter | Zenith value | Changes between variants? |
|---|---|---|
| Nose centre, forward | 3 m | open |
| Nose radius (length and height) | 4 m | open |
| Core showing on each side | 1 m | open |

Godot: no problem. A scaled sphere that overlaps the core; no boolean.

### Correction: nose radius

User: "Make that radius 4m, or 8m tall and 4 wide."

![nose, radius 4](journal/03-nose.png)

Now: radius 4 m, result 4 × 8 × 8 m (width × length × height). The nose is taller than the 6 m core. Width still comes from "1 m of core showing on each side".

## Step 3 — User edits the nose by hand (2026-12-10)

The agent compared the mesh before and after each step.

1. **Deleted the back half** of the nose (box select, delete vertices). Left: the front half, from its centre (Y = 3) forward, open at the back.
2. **Extruded the open back edge** 3 m straight back (loop select, extrude). The nose now reaches the core centre (Y = 0). Size 4 × 7 × 8 m. The back is still open.

| Parameter | Zenith value | Changes between variants? |
|---|---|---|
| Nose extrude length (back from its centre) | 3 m | open |

Godot: no problem. Half a sphere plus a straight band.

## Step 4 — Nose becomes a shell around the core (2026-12-10)

![shell](journal/04-shell.png)

User: "I'm not an expert modeler, so I'll describe what I want. This part should look like its some sort of shell with a thickness of about 0.05m and it should bend around the sphere and have about a 0.1m gap between itself and the sphere."

Built: the user's shape from step 3 (half sphere + 3 m extrude), with the back cut along a curve that stays 0.1 m from the core, and a 0.05 m wall. Closed mesh. The hand-edited mesh is kept in `ship_step3_user_edit.blend`.

| Parameter | Zenith value | Changes between variants? |
|---|---|---|
| Shell thickness | 0.1 m | open |
| Gap to core | 0.1 m | open |

Godot: no problem. No boolean: each lengthwise strip of the shell stops where it would come closer than the gap.
Lesson: space the strips evenly along the cut edge. With even angles, the edge cut into the gap where it turned fast.

### Correction: thicker shell

User: "I like this. Can you make the thickness 0.1m instead? Did you use a modifyer to get the thickness?"

![shell 0.1](journal/05-shell.png)

No modifier. The script builds an outer wall, an inner wall and the rim that joins them. In Blender by hand, the same result comes from the Solidify modifier. Godot has no modifiers, so the script's way is the one that carries over.

## Step 6 — Rounded tails (2026-12-10)

![tails](journal/06-tail.png)

User: "on the rear sides of the shell it should be rounded like i just did except I should not have moved the vertices except the edge one, but I couldn't think of another way."

The user's edit (kept in `ship_step6_user_edit.blend`): proportional editing pulled the top and bottom back ends 1.2 m rearward in a round curve. It dragged 160 vertices.

Built: only the edge follows the curve. The rows of the surface re-space evenly up to it, so the surface keeps its shape.

| Parameter | Zenith value | Changes between variants? |
|---|---|---|
| Tail length past the core centre | 1.2 m | open |

Godot: no problem.
Lesson: to change an outline, move where each strip ends, not the points of the surface.

Wireframe screens (the user reads shape better this way; use them from now on):

![wire](journal/06-wire.png)

Decision (user): keep the small bend where each tail meets the core curve. "It's smooth enough for the distance that this ship will be seen at."

## Step 7 — Infill (2026-12-10)

![infill](journal/07-infill.png)

User: "Before we get into the part where we talk about how this particular part varies, we need to do one more thing. Going from the top to the bottom and inset about 0.2 meters, there should be a solid infill."

Built (agent reading, not yet confirmed): a wall that closes the back of the shell from top to bottom, set 0.2 m in from the back edge. It dishes around the core. Its edges are buried in the shell wall. One sheet, visible from the back only.

| Parameter | Zenith value | Changes between variants? |
|---|---|---|
| Infill inset from the back edge | 0.2 m | open |

Godot: no problem. Rows of points across the shell.

### Correction: flat infill face

User: "No, not quite. So this just goes as if you had a ring going around the inside edge of the shell about 2.2 meters back, and then you drew a face between the top and bottom vertices of that ring. This new shape would intersect the sphere, and that's fine. That's how they connect. It's just the lip, the shell that we made, that needs to be offset from the sphere by whatever offset we said earlier."

![flat infill](journal/08-infill.png)

Built: a flat upright face from the top of the shell to the bottom, 2.2 m forward of the rearmost tip (Y = 1; agent assumption for where "2.2 back" is measured from). About 2.9 m wide, 7.9 m tall. It passes through the core. Replaces the curved infill of step 7.

Rule: only the shell keeps the 0.1 m gap to the core. Inner parts may pass through the core; that is how they connect.

| Parameter | Zenith value | Changes between variants? |
|---|---|---|
| Infill position, forward of the rearmost tip | 2.2 m | open |

### Infill removed

User: "Forget about the infill right now. I don't think anybody's going to be able to see it." The ship is back to the step 6 shape.

Lesson: do not model what the player cannot see.

## Variance 1 — Nose profile (2026-12-10)

User: "So I wanted to vary in how pointy the nose can be, or how blunt the nose can be, or how far out extruded the nose can be. That is variance 1. This rounded version is at the middle of all of those."

Two parameters, both Proportion level. The ranges are agent proposals, not yet approved.

| Parameter | Low | Middle (hero) | High | Script name |
|---|---|---|---|---|
| Nose length, centre to tip | 2.5 m | 4 m | 5.5 m | `NOSE_LENGTH` |
| Nose shape (superellipse exponent) | 1.3 pointy | 2 round | 3.5 blunt | `NOSE_FULLNESS` |

Top view:

![nose variants, top](journal/09-nose-variants-top.png)

Side view:

![nose variants, side](journal/09-nose-variants-side.png)

Godot: no problem. Both are numbers in the formula for the dome.

### Correction: what length and pointedness mean

User: "I'm not talking about the length of the point itself ... when I talk about length, I'm talking about the offset from the start of the curve of the point. So everything behind the point is the length. And for pointedness, we either go from close to flat to pushing the point fairly far out in front of the ship, but not too far. And it has a gentle curve out to it."

This replaces the table above.

| Parameter | Low | Middle (hero) | High | Script name |
|---|---|---|---|---|
| Body length (core centre to where the point starts) | 2.6 m | 3 m | 4.5 m | `BODY_LENGTH` |
| Pointedness | -1: almost flat (0.8 m deep) | 0: round (4 m) | 1: gentle point (6 m) | `NOSE_POINT` |

The body cannot get much shorter than 2.6 m: the shell's cut around the core reaches 2.45 m.

![variants, top](journal/10-nose-variants-top.png)

![variants, side](journal/10-nose-variants-side.png)

Godot: no problem. The front profile is (1 - u²)^k, so it always joins the body without a ridge.
Lesson: ask what a word like "length" is measured from before building the range.

Approved by user: "Length is how far the start of the curve is pushed away from the core. What you sent is right." Ranges above are final for variance 1.

## Variance 2 — Sol glow decorations (2026-12-10)

User: "the next variance is decorations for the [nose]. And this kind of decoration ... will carry on to other SOL ships as well. This decoration is how glows get put on the ship ... a raised, really long pointed mesh that spans from the back all the way up to the front where it's at its widest, and then all the way to the back again. And it's raised on the edges, gently sloping to the body, but in the center it is flat ... that's where the glow vertices are mapped." "The glow is inset a little bit from the rest of the raised area, but not so inset that the body below shows." "This is just one variant. We can have rings of raised region with a flat inset glow."

The agent paraphrased this with a sketch; the user confirmed: "Yes, this type of decoration is only on primary colored body parts, so it would be primary bronze."

### Style 1: the band

![band](journal/11-band.png)

Faction rule: Sol glow decorations go only on primary parts. The rim is primary; the flat centre is glow.

| Parameter | First value (agent guess) | Script name |
|---|---|---|
| Width at the front | 1.6 m | `BAND_WIDTH` |
| Rim height above surface | 0.12 m | `BAND_RISE` |
| Glow height above surface | 0.07 m | `BAND_GLOW_RISE` |
| Share of width that glows | 56 % | `BAND_GLOW_SHARE` |

### Style 2: ring

See "Variance 2, style 2: glow ring" below.

Godot: no problem. Built in the script as a strip with a fixed cross-section, laid on the surface. (User first thought of geometry nodes; those do not run in Godot.)

### Correction: flatter glow, softer rim

User: "This is good, except the glow region should be just a little bit narrower and flat from right to left. And the curve of the outside rim should kind of more gently melt into the body."

![band](journal/12-band.png)

![cross-section](journal/12-section.png)

- Glow: now flat from side to side (before, it bent with the nose). Narrower: about 0.66 m at the widest, was 0.9 m.
- Rim: the outside now eases down in a curve and ends flat against the body.
- `BAND_WIDTH` 1.6 → 1.9 m (more room for the slope), `BAND_GLOW_SHARE` 56 % → 38 %.

Lesson: "flat" means a straight line in the cross-section, not a surface that follows the body at a fixed height.

### Hard edges and the game look

User: "Can you send which would emulate how it would look in Godot? Also, the only hard edge marks should be on the edge of the glow that borders glow to primary."

![game look](journal/13-game-look.png)

- Hard edges on the decoration: only the two lines where glow meets primary. Rim and slope are smooth. The shell keeps its own hard edge around its back lip.
- Band edge raised 8 mm above the nose. When it dipped in, the render showed a jagged line.
- The screen is a Blender approximation (`render_game` in `zenith.py`) with the Sol materials from `data/factions/sol.tres`, not a Godot render.

Faction rule: on Sol glow decorations, hard edges only between glow and primary.

### Fewer polygons

User: "Since the glo[w] plane is flat, it does not need all those edges on the inside, just the ones going from right to left. And we probably don't need as many edge rings on the curvy primary part either. So the line profile can be a little bit simpler. Just trying to save performance."

![fewer polygons](journal/14-fewer-polys.png)

- Glow: only its two edges and the cross lines.
- Each outer slope: 4 cuts, was 8. Along the band: 64 cuts, was 96.
- Band: 4,608 → 1,664 triangles.

Rule: a flat surface gets no inner edges. Curves get only as many cuts as the game view needs.

### Simpler shell

User: "Yes and we probably don't need all of the inside shell."

![simpler shell](journal/15-lowpoly.png)

- Inside wall: only a 0.8 m strip behind the back lip. The rest is not built.
- Straight body: one face from the curved front to the back edge.
- 48 points around, was 64. 8 cuts along the front, was 12.
- Nose (shell + band): 7,296 → 2,672 triangles. Ship with core: 3,632.

The shell is now open on the inside, so it is not a closed solid. Hitboxes come from the template numbers, so this does not affect them.

## Step 8 — Flare at the back ends (2026-12-10)

![flare](journal/16-flare.png)

User: "I did forget a thing when we were building the shell ... I want there to be a tiny bit of flare at the ends of the shell. This might add a few more polygons. I don't care, it'll look cool."

Built: the top and bottom back ends bend outward in a curve, 0.3 m at the tips, starting 1.2 m forward of the core centre. The glow band bends with them. Nose: 2,672 → 3,044 triangles.

| Parameter | Zenith value | Changes between variants? |
|---|---|---|
| Flare at the tips (`NOSE_FLARE`) | 0.3 m | open |
| Where the bend starts (`NOSE_FLARE_START`) | 1.2 m | open |

Godot: no problem. A formula that moves points outward near the ends.

Approved by user: "That is freaking beautiful and perfect."

## Variance 2, style 2: glow ring

User: "glow rings ... in the same manner that we built the glow line, I would want a glow ring
circumnavigating the nose of the craft. That is a decoration variant, and the size of the ring and
how far back it sits can be parameters as well."

Built: closed loop around the nose. Same cross-section as the line (flat glow, raised rim, rim melts
into the body, hard edges only between glow and primary). Awaiting user approval.

| Parameter | Value | Tested | Meaning |
|---|---|---|---|
| DECORATION | "band" | "band", "ring" | which glow style |
| RING_WIDTH | 1.2 m | 0.8 .. 1.8 | total width of the ring |
| RING_POSITION | 0.3 | 0 .. 1 | 0 = back (clear of the side cut), 1 = near tip |

Nose triangles: 2628 with ring, 3034 with band.
Godot: no problem. The ring is the same strip math as the line.

![ring](journal/17-ring.png)
![ring variants](journal/17-ring-variants.png)

Ring approved by user: "No this is perfect the limits you have are fine."

## Variance 2, style 3: glow circle at the tip

User: "a glowing circle with the same lip right at the tip, varying sizes."

Built: round, flat glow disc on the point of the nose. Same lip as the strips. The lip eases into the
body. Awaiting user approval.

| Parameter | Value | Tested | Meaning |
|---|---|---|---|
| DECORATION | "band" | "band", "ring", "tip" | which glow style |
| TIP_SIZE | 2.2 m | 1.2 .. 3.0 | total width. The glow is 38 % of it. Max 3.0 (recommended): larger pinches the tip into a neck. |
| TIP_AROUND | 32 | | points around the circle |

Nose triangles with tip circle: 1796.
Godot: no problem. Rings of points around the nose axis.

![tip](journal/18-tip.png)
![tip sizes](journal/18-tip-sizes.png)

![tip max](journal/19-tip-max.png)

User: "Show me the disc on the pointiest shape. We might need to limit disc size relational to pointless."
On a pointed nose a large disc turns the tip into a nozzle. User approved a limit.

![tip pointed](journal/20-tip-pointed.png)

| Nose (NOSE_POINT) | Max disc |
|---|---|
| 0 or less (round, flat) | 3.0 m |
| 0.5 | 2.3 m |
| 1 (pointiest) | 1.6 m |

Parameters: TIP_MIN = 1.2, TIP_MAX = (3.0, 1.6). The script clamps TIP_SIZE.
Lesson for the generator: some parameter ranges depend on other parameters.

![tip limit](journal/21-tip-limit.png)

## Decoration system: dot + circle + lines

User sent five front-view drawings (nose unrolled) and rules. This replaces the three separate styles
above: the tip circle became the dot, the ring became the circle, the band became one line.

Rules (user approved: "Lines do not have to spread evenly, just symmetrically. All the rest sounds good."):
1. Any mix of dot, circle and lines, all centred on the nose point. Max one dot, one circle.
2. 1 to 4 lines. Each passes through the point, thickest there, pointed at both ends.
3. A line reaches the shell edge or stops short, never below a minimum.
4. All lines and the circle share one max thickness. Dot size is separate.
5. No lines inside the circle. The dot may sit inside.
6. Shapes that meet merge with a small rounded corner.
7. Left and right mirror. One line always runs top to bottom.

Because of rule 7 the line sets are: vertical; + horizontal; + a mirrored pair at any angle; or all four.

| Parameter | Value | Meaning |
|---|---|---|
| DOT | 0 = none | glow diameter. DOT_MIN 0.45, max 1.15 (round) .. 0.6 (pointiest) |
| CIRCLE | None / 0 .. 1 | none, or small .. as far back as it fits |
| LINE_WIDTH | 0.6 m | thickest glow of lines and circle |
| LINE_V, LINE_H, LINE_PAIR | 0 = none, 0.4 .. 1 | each line's length, as part of the way to the shell edge |
| PAIR_ANGLE | 25 .. 70 | degrees from vertical |

Method: all shapes are one distance field on the nose surface. Outlines are traced at the glow edge and
at each lip step, triangulated between, then stood off the body.
Godot: possible. Needs a constrained triangulation; Geometry2D has triangulate_delaunay and polygon
offset/merge, but no constrained Delaunay. Check this at the rebuild.
Nose triangles: 3067 .. 5862 for the five drawings.
Fixed: body poked through the glow where lines cross at the point (added points inside the glow there).

![pattern](journal/22-pattern.png)
![pattern wireframe](journal/22-wire.png)

User: "These look good! You can cut the polys a bit. Also, after, can I see some random variants on a
blunt and a pointy nose?"

Polygons cut about 30 % (fewer lip steps, coarser outer slope): nose 2400 .. 3900 triangles for the
five drawings. `random_decoration(rng)` picks the decoration parameters inside the class rules.

![wire after cut](journal/23-wire.png)
![random blunt](journal/23-random-blunt.png)
![random pointy](journal/23-random-pointy.png)

Fixed after: the dot is round again (small outlines are traced finer). Shapes crossing a sharp tip
now sit on a small flat cap and their faces all point outward. Open: a slight kink remains where lines
cross the sharpest tip.

![fixes](journal/25-fixes.png)

User: "Sure! These are quite good looking though! And commit."

## Engine, first proof

User: "Next part will be the back side or the engine. It'll be the same color as the nose and roughly the same shape. Except horizontal instead of vertical. On its sides it will have spicky halos. There will be a block with a rounded from that passes through the core to connect it and around that block is the shell. The shell is constructed in much the same way as the nose. The height of the shell should be 3 meters, width 8 to 10 meter, and length 8 to 10 meters."

Built:
- **Shell** (`appendage_2-engine`): the nose shell code with other numbers, then rotated. Sides reach 1.2 m forward past the core centre. Top and bottom stop 0.1 m short of the core. Core shows 1.5 m above and below. 1388 triangles.
- **Block** (`structure_1-block`): outline seen from above with a half-round front, pulled up into a slab. 56 triangles. It overlaps the core. No boolean.

| Parameter | Value | Range |
|---|---|---|
| ENGINE_HEIGHT | 3.0 | fixed |
| ENGINE_WIDTH | 9.0 | 8 .. 10 (before the 0.3 m flare each side) |
| ENGINE_LENGTH | 9.0 | 8 .. 10 |
| ENGINE_DOME | 4.0 | not given |
| ENGINE_TAIL | 1.2 | not given |
| BLOCK_WIDTH / HEIGHT | 4.0 / 1.8 | not given, guess |
| BLOCK_FRONT / BACK | 3.4 / 6.0 | not given, guess |

Lesson: the nose function made the engine with only new numbers and one rotation. "Shell" is a reusable part type for the generator.

Godot: nothing here needs a Blender-only operation.

Open: with the shell on, the block is almost fully hidden. Spiky halos come later.

![engine](journal/26-engine.png)

Shell removed, to show the block:

![block](journal/26-engine-block.png)

## Weapon faces, wider engine

User: "The shell shape minimum needs to be wider. In the pockets under the shell in the front, the will be flat, vertical facing surfaces that weapons mount on to. That surface needs to be at least 2m x 2m"

- Added `structure_2-weapon-faces`: one flat wall per side, 1.5 m aft of core centre, facing forward. 34 triangles.
- The oval cross-section was too low at the outer edge for a 2 m tall face (needed about 13.6 m width). The engine cross-section is now boxier (`ENGINE_SQUARE = 4`). The nose stays oval.
- The 2 m square sits fully outside the core silhouette, so a weapon has a clear shot forward.
- ENGINE_WIDTH 9 -> 11.5, range 11.3 .. 13. The build fails if the square does not fit.
- The inside wall of the engine shell is deeper, so it reaches the weapon faces.

Lesson: a gameplay need (weapon size) sets the minimum of a shape parameter. The generator must check it.

![weapon faces](journal/27-mounts.png)

## Weapon mount variants

User: "Ok the mount is too big. I over estimated. Make it 1.5m x 1.5m minimum. [...] Variation can include the number and size of weapon mounts. So do one with 1.5 size weapon mounts, and another variant with 1.5 mounts on the inside and 1m weapon mounts on the outside like the attached picture."

![drawing](journal/28-user-drawing.jpg)

- New parameter `MOUNTS`: sizes per side, from the core outward. A = `(1.5,)`, B = `(1.5, 1.0)`.
- `ENGINE_WIDTH` is back to 10 (range 8 .. 10). The engine grows by itself when the mounts need more room: A = 10 m, B = 12.1 m.
- `ENGINE_SQUARE` 4 -> 3: rounder pocket ends, closer to the drawing.

Lesson: for the generator, pick the mounts first, then derive the hull width.

![mount variants](journal/28-mount-variants.png)

## Rear curve of the engine

User: "Toward the rear where the curve starts, we need to make pull that start of the curve a little forward to the end of the core to make the rear curve more rounded. Rounded like a perfect circle is the middle of the range for the engine part."

- The curve now starts 3 m aft of the core centre (`ENGINE_BODY`), at the end of the core.
- New variance `ENGINE_ROUND`: -1 flatter, 0 perfect half circle seen from above, +1 longer. Curve depth = half width x 0.6 / 1.0 / 1.4. The two end values are my guess.
- `ENGINE_LENGTH` and `ENGINE_DOME` are removed. Length now follows from width and roundness: A = 9.2 m, B = 10.25 m.
- Block rear moved to 4.5 m, so it stays inside the flattest engine.

![rear curve](journal/29-rear-curve.png)

## Flatter low end, peaked high end

User: "We could go about 0.8m flatter on the flattest and how about past round or longer it starts to turn into a peaks and the concave curves leading out to the peak? I'm not sure if I'll line it but let's try it." (Trial: user may drop the peak.)

- Flattest: curve depth 3.0 m -> 2.2 m (`ENGINE_FLAT_DEPTH = 0.44` of half width).
- 0 .. +1 now pulls a peak out of the circle: `y += peak * (1 - across)^4`. Sides curve inward toward the point. Full peak reaches 0.55 x half width past the circle.
- The earlier "longer oval" high end is removed.
- Godot: one extra term in the same curve. No problem.

![flat to peak](journal/30-rear-peak.png)

## Peak becomes a vertical ridge

User: "Make the peak a ridge that runs vertically instead of a point."

- The rear now closes to an upright line, not a point. Seen from above the outline is the same.
- `ENGINE_RIDGE = 0.6`: ridge height at full peak, as part of engine height (1.8 m of 3 m). It grows with `ENGINE_ROUND` from 0.
- Godot: the same curve with one more row of vertices. No problem.

![ridge](journal/31-ridge.png)

From the side:

![ridge side](journal/31-full-side.png)

## Rounded ridge, smoother engine

User: "But the ridge profile on the side should be rounded And add a few more edge loops along the sides to make the rounding smoother."

- The top and bottom of the ridge sit forward of its middle, along a half circle (`ENGINE_RIDGE_ROUND = 1.2` m at full peak).
- Engine only: points around 48 -> 64 (`ENGINE_AROUND`), cuts along the rear curve 12 -> 16.
- Engine shell: 1808 -> 3040 triangles. The nose has about 4000.
- Godot: no problem.

![rounded ridge](journal/32-ridge-round.png)

## Forked engines

User: "This will be a doozy. Let's see if we can pull it off. The attached image is a front profile without the nose. The top 2 are shapes we have already done, the last 2 are new."

![drawing](journal/33-user-drawing.jpg)

How it works:
- The cross-section is now either the oval formula (A, B) or an outline blended from **arms**. `ENGINE_ARMS` = one entry per arm: (angle, distance to mount, mount size).
- The arm end is sized to its mount. The notch between arms is rounded (`ARM_FILLET`).
- The same shell code sweeps either cross-section, so all rear shapes (flat, circle, ridge) work on forked engines.
- The build fails if a mount pokes through an arm or sits behind the core.
- A and B build exactly as before (checked vertex by vertex).

| Variant | ENGINE_ARMS | Width x height | Triangles |
|---|---|---|---|
| C | (15, 4.5, 1.0), (-15, 4.5, 1.0) | 10.5 x 4.6 m | 4608 |
| D | (17, 4.2, 1.0), (-20, 4.8, 1.5) | 11.5 x 5.4 m | 4672 |

Godot: all point math. No boolean, no Blender-only step. The wall behind the mounts is one concave polygon per side; `Geometry2D.triangulate_polygon` covers that.

Lesson: describe a cross-section as "arms with mounts" and the gameplay layout and the hull shape come from the same numbers.

![front](journal/33-fork-front.png)
![angles](journal/33-fork-angles.png)
![rear shapes](journal/33-fork-rears.png)

## Forked arms fade out

User: "A few adjustments. The lobes should not carry all the way to the point. They should transition out about half way into the curve. Thoughts?"

- Along the rear curve the forked cross-section now blends into the plain oval of variants A/B (3 m high). Done at half the curve depth (`ARM_FADE = 0.5`).
- Straight part and mounts are unchanged. Works with flat, circle and ridge rears.
- Observation: the arms end fairly quickly, so there is a visible shoulder where they finish. A larger ARM_FADE (0.7) would make it more gradual.

![fade](journal/34-fade.png)
![fade rears](journal/34-fade-rears.png)

## Longer arm fade

User: "Try 75%. 50 is far too abrupt"

- `ARM_FADE` 0.5 -> 0.75.

![fade 75](journal/35-fade75.png)
![fade 75 rears](journal/35-fade75-rears.png)

## Notch pocket becomes a long swoop

User (with red circles on the notch): "There is still this tiny pocket that annoys me. I want that to swoop back further. Why does it dig so much?"

![markup](journal/36-user-markup.jpg)

Cause: the whole forked cross-section blended to the oval on one schedule. The notch kept full depth early in the curve, then filled over a short distance. That short fill made a wall.

Fix: the notch has its own fade. The arms still blend by `ARM_FADE = 0.75`. The notch gets shallower from the start of the curve and ends at `ARM_NOTCH = 0.95`. The build makes a second copy of the cross-section with the notch bridged (`filled_ring`) to know how deep the notch is at each point.

Result: gone on circle and ridge rears. The flat rear is better but still shows a short step, because its curve is only 2.2 .. 2.7 m deep.

![swoop](journal/36-swoop.png)
![swoop rears](journal/36-swoop-rears.png)

## Engine shape finished

User: "Better you could even bring it more to a point or just a hair further back. And then the shape is done. There will be no width variation, just those 4 lobe styles with their hardpoints and the pointiness and that is all for the shape of the engine."

- Notch now thins evenly to a point and reaches the tip (`ARM_NOTCH = 1.0`).
- Width variation is removed as a variance.

**Engine shape parameters (complete):**

| Parameter | Values |
|---|---|
| `ENGINE_STYLE` | A (one 1.5 mount), B (1.5 + 1.0 side by side), C (forked, 1.0 + 1.0), D (forked, 1.0 above 1.5) |
| `ENGINE_ROUND` | -1 flat .. 0 half circle .. +1 vertical ridge |

Width follows from the style: A 10, B 12.1, C 10.5, D 11.5 m.

![all engine shapes](journal/37-engine-all.png)

## Thrusters: bars and circles

User: "The outsides of the engine will have the same profile as the glow but larger and deeper. There will be 2 shapes the engines can be: Bar and circle. The bars are straight and how rounded caps. The circles protrude out, their normal always points straight back. [...] If 0.5 pointiness is a round back, that is the maximum limit for the crescent you described. Beyond that there can be bars on either side but only circle types can be on the point after 0.5 and up if there is one there at all. Bars can also be oriented in series vertically kinda looking like an old radio or a truck grill. Circles Can be different sizes but their placement must be symmetrical and on the crest of the lobes."

Then the user drew 12 layouts, seen from behind:

![drawing](journal/39-user-drawing.jpg)

How it works:
- One primitive: a line with a radius. A bar is a line, a circle is a line of zero length.
- Same lip idea as the nose glow: flat glow, wall, rim, slope into the shell. Deeper (`THRUSTER_DEPTH = 0.22`).
- Bar: follows the shell surface. Circle: flat face pointing straight back, set just behind the rearmost shell under it.
- A separate mesh (`appendage_3-thrusters`) laid over the shell. Glow faces use the ENGINE colour code.
- `THRUSTER_LAYOUT` picks one of 12 named layouts in `THRUSTER_LAYOUTS`. Each lists its shapes; anything right of the middle is mirrored.
- 700 .. 2500 triangles per layout.

Godot: no boolean. It needs one thing the engine does not do by itself: "where is the shell surface behind this point" (a ray against triangles, `Geometry3D.ray_intersects_triangle`, or computing it from the shell formula).

Open: which layouts are allowed at which pointiness and style (only the drawn combinations are tested).

![all layouts](journal/39-thrusters.png)
![bar and circle](journal/39-bar-and-circle.png)

## Thrusters: rules, not fixed layouts

User: "Those layouts were meant to derive rules from, not be hard layouts. Which is better, hard layouts or rules? Also, the circles overlap in one."

Decision: **rules**. Fixed layouts give 12 engines, rules give hundreds, and rules can guarantee no overlap.

User, on the proposed rules: "Lobes can have up to 2 circles each as well. When doing an upright (vertical oriented grill lines) grill, if the bars are large an long there can be 1 per side, if they are smaller they need to be 2 or 3 per side depending on size. [...] If engines are on the side and not the center, they ones further out can be the same size or smaller but not larger."

**Thruster rules** (`random_thrusters(rng, style, pointiness)`):

| # | Rule |
|---|---|
| 1 | A thruster is a circle or a bar. Left mirrors right. |
| 2 | No overlap (`THRUSTER_GAP`), nothing past the shell edge. No circle under 0.2 m radius. |
| 3 | Further out = same size or smaller. |
| 4 | Middle: empty, or one large circle. A bar may cross the middle only when pointiness <= 0 (no ridge). |
| 5 | A and B sides: a row of 1..3 circles, or an upright grill, or 1..2 flat bars. |
| 6 | Upright grill: bar radius > 0.36 gives 1 per side, > 0.27 gives 2, thinner gives 3. |
| 7 | C and D: every lobe gets the same kind: 1 circle, 2 circles, or 1 bar along the lobe. Bigger lobe, bigger thruster. |

The generator picks sizes at random and throws away any set that breaks rule 2.

The 12 fixed layouts are removed.

![random sets](journal/40-random-thrusters.png)
![two per lobe](journal/40-two-per-lobe.png)

Lesson: pick the *kind* first, then retry sizes. Picking both again on every failure made tight kinds (2 circles per lobe) almost never appear.

## Ray halos

User: "Now what I want to do for the spiky halo, let's now call it a ray halo." Drawing: blade counts, shifted and skewed target arcs, ray and arch profiles, three ways to attach.

![user drawing](journal/41-user-drawing.jpg)

User answers: horizontal in this class (maybe vertical in others). The glow stays on the arch. "Let's see what 5m looks like attached to the ship."

One halo on each side of the engine, mirrored. Blade tips are spaced evenly by distance on the target arc, and every blade points at the centre dot.

| Parameter | Template | Range |
|---|---|---|
| `HALO_BLADES` | 7 | 5, 7, 9 (odd on every Sol ship) |
| `HALO_REACH` | 5 m from engine side | 5 is the maximum |
| `HALO_ARCH` | 1.2 m radius (now 2.4) | up to about 2 (now 1.4 .. 2.4) |
| `HALO_WIDE` | 1.0 | 0.7 narrow .. 1.3 wide |
| `HALO_SHIFT` | 0 | -1 aft .. 1 forward |
| `HALO_THICK` | 1.0 | 0.7 .. 1.4 (arch and blades together) |
| `HALO_LEGS` | both | fore, rear, both |

About 1050 triangles for both halos. Godot can copy it: swept cross-sections only, no booleans. Blade bases and legs sink into their neighbours. The leg length needs one ray against the engine shell, as the thrusters do.

![top](journal/42-halo-top.png)
![close](journal/42-halo-close.png)
![game look](journal/42-halo-game.png)
![variants](journal/43-halo-variants.png)

### Bigger halos

User: "The size is a little dainty. I'm thinking double the maximum and make the minimum thickness of everything about twice as thick on the xy plane."

Reach 5 to 10 m. Arch radius, standoff, stub and shortest blade doubled too, so the shape keeps its proportions. Arch and blade widths doubled; heights unchanged. The ship is now 30 m wide. The halo moved 1 m aft and the arch is 2.4 m at most (2.0 on the flattest engine), so both legs land on the shell.

![top](journal/44-halo-big-top.png)
![game look](journal/44-halo-big-game.png)
![variants](journal/45-halo-big-variants.png)

### One leg or two

User: "We can make a rule that only arch's under such and size can be double attached. Larger have to be single attached. Also, using the rear single attach the whole contraption needs to move forward and the fore single attach it needs to move backward."

| Rule | Value |
|---|---|
| Two legs | arch radius 2.4 m or less (2.0 m on the flattest engine) |
| Bigger arch, up to 3.5 m | one leg. Asking for two gives the rear one. |
| Rear leg only | halo moves forward, leg joins the engine at y = -1.5 |
| Fore leg only | halo moves aft, leg joins at the same spot |

![one leg or two](journal/46-halo-legs.png)

### Closer to the engine

User: "Let's make distancen from engine side to arc center 1m. Distance from engine side to target arc, that's not really a variable is it?"

No. The target arc is measured from the centre dot (7.2 m, fixed), and its distance from the engine follows: 1 + 7.2 = 8.2 m. `HALO_REACH` is gone, `HALO_TARGET` replaces it. The halo keeps its shape and sits 1.8 m closer.

![closer](journal/47-halo-close-in.png)

### Halo extremes

| | Blades | Arc radius | Thickness | Target arc width | Legs |
|---|---|---|---|---|---|
| Minimum | 5 | 1.4 m | 0.7 | 0.7 | two |
| Maximum | 9 | 3.5 m | 1.4 | 1.3 | rear only |

![minimum](journal/48-halo-min.png)
![maximum](journal/48-halo-max.png)

### New halo numbers

User gave the tables:

| | Min | Base | Max |
|---|---|---|---|
| Arch and blade base width | 0.75 m | 1 m | 1.25 m |
| Arch and blade base height | 0.25 m | 0.333 m | 0.416 m |
| Arch radius | 1.5 m | 2.5 m | 3.5 m |
| Target arc outward | 4 m | 6 m | 8 m |
| Target arc front to rear | 10 m | 14 m | 18 m |

Target arc outward is now a variance, and length is its own number (no more aspect factor). Two legs fit up to arch 2.5. One rule added: the arch is at least 1 m (the shortest blade) inside the target arc, so at target 4 the arch stops at 3.

![min base max](journal/51-halo-min-base-max.png)

### Weapon solid (user edit)

User changed `structure_2-weapon-faces` by hand: "It is solid and moved forward and thicker on the back too." It is now one solid through the core, front face at the core centre, 3 m deep. The script builds it point for point (`WALL_FRONT`, `WALL_DEPTH`). Copy of the hand edit: `ship_step7_user_edit.blend`.

![weapon solid](journal/49-weapon-solid.png)

# Branch feat/blender-ships

From here on the models are made in Blender only. Nothing is limited by what Godot can generate. The parts are loaded by `ShipFactory` as kitbash parts, like the Axum ship. Halos are the exception: they attach at empties on the engine, like weapon hardpoints. User plan: later, sheets of 100 to 200 variants of nose, engine and halo, from which the user picks the best 10 to 20 for the kit.

## Halo attach points

User: "the halos on the lobes of the engine modules. We can build attach points on the engine module the same way we do for weapon hardpoints." Decided: the attach point stays in the notch on forked engines. `halo_points(shell)` makes `AttachEmpty_halo_r_<style>` and `_l_<style>` (arrows), parented to the engine, on the side surface at `HALO_ONE_LEG_Y`.

![front](journal/52-halo-points-front.png)
![top](journal/52-halo-points-top.png)

## Engine weapon face

User drew a face that goes just below the lip, at the front of the engine, for weapons to mount to. First try was wrong: it filled the cut-out and removed the lip. User: "you got rid of the lip that is not supposed to intersect the core sphere, only the sub shape can intersect the core sphere." Fixed: the shell keeps its cut-out around the core. A separate sub shape, just under the skin, ends in a flat n-gon face and may pass through the core. User: "Yes. Perfect." All four engine styles built.

Constants: `WALL_FRONT`, `FACE_DEPTH`, `FACE`. The inside wall is cut back to `max(end, -FACE)`, so the polygons behind the face are gone.

![A](journal/53-face-A.png)
![B](journal/53-face-B.png)
![C](journal/53-face-C.png)
![D](journal/53-face-D.png)

## Nose infill

Same sub shape on the nose, with the lip and flare kept. User: "Looks good!"

![back](journal/54-nose-infill-back.png)
![with core](journal/54-nose-infill-core.png)

## Baked nose detail

User asked what Blender can do that Godot cannot, with a clean mesh. Booleans without a remesh are bad (user agrees). Chosen: bake a normal map and a glow mask from the detailed nose onto a low nose. User: "1024 is fine. We aren't getting that close anyway. Maybe even 512." Done at 512.

`bake_nose.py`: faces marked `outside` unroll to one polar disc (nose tip in the centre); all other faces go to a small corner square that is overwritten flat. Cycles selected-to-active. Files: `bake/nose_normal.png`, `bake/nose_glow.png`. Fixed dark specks on the curved lip (lip faces had degenerate UVs) with the explicit `outside` face attribute. User may want more baked detail maps later.

## Polygon budget

User: "I think the nose could be half as many polys." Shown pointy and flat. User: "The low poly looks just fine! Use it. Do the same for the engine too and the halos."

| Part | Before | After |
|---|---|---|
| Nose (baked) | 1598 tris | 878 |
| Engine A | 3198 | 1278 (forked about 2100) |
| Halos | 1048 | 732 |

Settings: `NOSE_AROUND` 32, `NOSE_FLARE_ROWS` 2, `ENGINE_AROUND` 40, `ARM_AROUND` 64, `ENGINE_DOME_ROWS` 10, `HALO_ARC_CUTS` 16, blade lens 6 points.

![before](journal/55-ship-before.png)
![after](journal/55-ship-after.png)

## Thrusters stay geometry (2026-12-11)

Detail shapes are a different story from the nose detail. User: "I still want them to protrude as part of the mesh because they are larger and I want to reshape some of them a bit." Four round variants shown from behind:

![0](journal/56-thruster-round-0.png)
![1](journal/56-thruster-round-1.png)
![2](journal/56-thruster-round-2.png)
![3](journal/56-thruster-round-3.png)

## Bar thrusters: no bulge (2026-12-11)

User: "For the bar type engines, I don't want there to be any bulge in the middle. I want that line to go straight from one side to the other. You could remove the length wise inner edge loops."

First reading (wrong): I made each bar straight along its length. User: "Not quite what I meant. Length wise I still want them to bend around the body." Correct reading: along the bar it follows the shell; across the width the glow is a straight line from side to side. The glow has cuts across the bar only. At each station along the bar the cross line moves back until it clears the shell. Circles unchanged. Spec: "Bar thrusters are flat across".

Wrong reading (straight end to end):
![straight](journal/57-bars-straight.png)

Right reading (bent along, flat across). Triangles: flat 2080 to 1712, grill 1872 to 1484, wide 744 to 574, forked 1984 to 1640:
![bent](journal/58-bars-bent.png)

## Meld tests, not used (2026-12-11)

User: "is there anything we can do to make them better meld into the body?" Tried a longer soft slope (adds 40 to 70 percent more thruster triangles, small gain, hides neighbour glows unless clamped) and blended shading (almost no change, dark marks). Rejected both. The real fix is one mesh (next section).

![tests](journal/59-meld-tests.png)

## Lobe edge loops (2026-12-11)

User: "the curve on the outside of the engine lobe is too sharp. Need a few more length wise edge loops along the lobes. Not many more though. Maybe 2 per lobe." Added one loop above and one below each lobe tip, where the flat face strays most from the true curve (first try picked the wrong spot and left the side tip pointed). Plain engine 1278 to 1422 tris, forked about 2100 to 2400. Spec: "Lobe edge loops".

![lobes](journal/60-lobe-loops.png)

## Thrusters welded into the engine (2026-12-11)

User: "Yes. Additionally..." (lobes), then "Yes, build the weld for all thruster types and fix the kink."

Test first on the wide bar: delete the shell faces under the thruster, bridge the hole to the rim, smooth. The seam is gone and the count dropped from 1996 to 1588 tris. A small kink at one end came from the smoothing.

![test](journal/61-weld-test.png)

Built into `zenith.py` (`weld()`): a thruster is now glow, wall and flat rim only. The shell faces within `THRUSTER_BLEND` (0.6 m) of any rim are removed (thrusters close together share one hole). The hole is filled with a constrained Delaunay triangulation seen from behind (the same call the nose glow uses). Every new point is placed at the shell height minus a lift that falls off smoothly from the rim height, so no smoothing pass is needed and the kink is gone. Hole edge stays `HOLE_CLEAR` (0.15 m) clear of every rim.

Failures found on the way: sliver triangles on curved rim ends (fixed by testing against the real rim outline, not the circle); sharp-pointed engines whose rim passes the ridge top (fixed by clearing close faces whatever their angle). Check: `weld_open_edges` is stored on the shell. 200 random engines (all four styles, four pointiness values): 0 gaps.

There is no separate thruster object any more. Spec: "Thrusters are welded into the engine". `ship.blend` holds the new engine (welded wide bar, lobe loops), halo empties and halos. Not yet done: `ShipFactory` loading, halos as separate left and right parts, Godot shader for the baked maps, weapon hardpoint empties on the new face.

![all](journal/62-weld-all.png)

## Core: what shows, and sun rays (2026-12-11)

User: "details for the core that we can bake into a normal map". First, a picture of what is covered: a ray from each spot of the core straight outward; if it hits another part, the spot is covered. 62 percent of the core is covered (nose over top and bottom, engines over a 3 m band on each side, weapon block over the centre front and rear). A first try gave a wrong picture (rays started inside the rough core facets, and my side cameras had a bad up-axis), so the numbers were checked by direct rays.

![covered](journal/63-core-covered.png)

User: "On the exposed surfaces, do a sort of sun rays motif." Made `core_rays.py`: rays along lines of longitude, fanning from the top and bottom poles, long and short in turn, 24 per pole. Output `bake/core_normal.png`. First version had thin rays; widened the gaps and raised the relief (`FILL` 0.72, `HEIGHT` 0.06 m, `EDGE` 0.05 m).

![rays](journal/63-core-rays.png)

## Kit: noses and engines picked and saved (user 2026-12-11)

Nose sheet of 30 (high front angle, base engine and halos): user kept 1, 2, 3, 7, 8, 10, 11, 13, 16, 17, 18, 19, 21, 22, 23, 28. Baked with `kit_noses.py` (uses `bake_nose.py`): `kit/kit_noses.blend` (16 plain noses, 878 triangles each, UV unrolled) and `kit/nose_NN_normal.png`, `kit/nose_NN_glow.png`. Settings and seeds: `kit/nose_params.json`.

Engine sheets (rear angle, base nose and halos): four of 16, one per engine style A to D (random ENGINE_ROUND and thrusters). User kept A02 A03 A05 A08 A13 A14, B04 B08 B10, C01 C02 C03 C15 C16, D05 D06 D09 D11, then asked for more style A engines with a really long bar across the back: sheet L of 16, user kept L03 and L13. The bar is already at the length limit: `THRUSTER_REACH` 0.8 of the half width allows about 6.6 m of 10. User then dropped A05 and asked for one more B: Claude chose B15 (four thin upright strips each side, unlike the other Bs). Result: 20 engines. `kit_engines.py` builds them (shell with thrusters welded in, plus the halo attach empties as children, named `AttachEmpty_halo_<side>_<id>`): `kit/kit_engines.blend`, settings in `kit/engine_params.json`.

Found a weld gap on D11: the upper bar left 8 open edges, and a shorter or thicker bar did not help. Only moving the bar 0.2 m toward the middle closed it. Recorded in `kit/engine_params.json`. The cause is not found: weld_check passed 200 random engines, so such gaps are rare. All 20 kit engines now have 0 open edges.

## Kit: halos built as parts (user 2026-12-11)

User: on the four-lobe ship the halo sits too far out; tuck it so the arc is almost under the lobe. First try (arc edge at the lobe tip) buried the arc: too much. Rule set by the user: the arch centre is 1 m from the shell. Measured from the engine body at z = 0 (the notch between lobes), not from lobe tips. Three sheets of 20 arcs (forward, middle, back mount; top view, 10 degrees toward the front). User kept F20, F05, M16, B05; Claude added M17, B12, F06, B02 (larger ones, varied legs and blade counts). `kit_halos.py` builds 8 halos as left and right parts, `kit/kit_halos.blend`, settings `kit/halo_params.json`. Placement was checked on engines C01 and A02 (top view). `zenith.py`: `halos()` with no shell builds the part frame; `HALO_LEG_SINK`; a leg past the end of the shell no longer asserts (hangs free).

## Kit: halo empties, hardpoints and hulls (user 2026-12-12)

User agreed on `<ship_folder>/<faction_name-ship_variant_name>/parts.blend` per ship, simple collision per part. `kit_engines.py` now puts six halo empties on each engine (`AttachEmpty_halo_<side>_<forward|middle|back>_<id>`, at y -1, -2.5, -4 on the body at z = 0) and the weapon hardpoint empties on the face (`HardpointEmpty_engine_hp_<side><n>_<size>@<id>`). New `kit_hulls.py` makes `<part>-hitbox-convcolonly` for each part: hull of the farthest vertex in 96 directions. First try (hull of all vertices) gave 500 to 1500 points; dissolve and decimate did not reduce it, so the 96-direction sampling replaced them. Engines 50 to 61 points, noses 43 to 56, halos 10 to 16. All three kit files saved as scene files (a library write gives an empty scene). Not done: core hull, `ShipFactory` loading, the shader, the build script for a ship's `parts.blend`.

`build_parts.py` written and run on a test ship (nose 07, engine C01, halo F20, core): 14 objects (nose, engine, two halos, core, four hardpoints, five hulls), halos on the engine's notch, hardpoints without `@id`. Top and side pictures looked right. The core hull is made at build time from `core_1-orb` in `ship.blend`. Because the halos are placed in the file, `ShipFactory` only needs the node names.

## Kit split by faction, and two skills (user 2026-12-12)

The kit moved to `kit/sol/` (older journal entries say `kit/`). The kit scripts have `FACTION = "sol"`; `build_parts.py` reads `faction` from `recipe.json`. Rebuilt the test ship after the move: works. Added two project skills in `.claude/skills/`: `shipbuilding` (the process, Blender MCP rules, conventions) and `faction-sol` (the look, the picked parts, open points). Per-variant data is a `recipe.json`, not a script. The faction skills point to the repo docs and do not copy them.

## First kit ship in Godot (2026-12-12)

`build_parts.py` now also copies the core normal map as `core_1-orb_normal.png`. Made `content/ships/zenith/` (`ship.tres`, placeholder stats) and `sol-c01/` (recipe, `parts.blend`, images). `ShipFactory`: a variant can have `parts_file`; images `<part>_normal.png` / `<part>_glow.png` beside the parts file become a per-part copy of the faction material. `ship_colorize.gdshader`: `detail_normal`, `detail_glow` (off at strength 0). The worktree needed `Godot --headless --import` and `dotnet build` once. `test/ZenithKitTest.tscn`: all five parts load, five hulls, four hardpoints facing -Z with type `fixed`, five engine points. Pictures (top, angle) show the halos in the notch, the nose glow lines and the core rays. The old axum ShipFactoryTest still passes. The colour is the default brown: Sol has no colour scheme yet. I could not judge the normal-map relief from the pictures.

## Engine motifs (user 2026-12-12)

User: "it needs a little something more", art deco, then "How about a different one for each variant?" and "Ok do it" to shared files, one mix per engine. Six mixes (spec "Engine motifs"), 512 px, 16 to 77 KB each. One UV layout for all engines, seen from above (`kit_engines.motif_uv`); maps from `kit_motifs.py`; `ship.tres` points at the shared map with `detail_normals`. The first try stretched the pattern on the engine sides, so only up-facing faces keep it. `zenith_sol_c01` uses mix 4. Checked in Godot with `ZenithKitTest`. Weak points: the ziggurat steps (mixes 1, 2) read faintly, and long bar thrusters cut through some patterns.

![All 20 engines](journal/engine_motifs_all20.png)

## Luminary front crescent: first sheet (2026-12-13)

User: keep the front crescent, the core and the spiked halo; the engine must not cut into the core; rebuild all with the Zenith methods. Luminary is lighter and faster than Zenith. The crescent takes two small weapon cutouts (1.0 m) or one medium (1.5 m). Shape variant: a second half sphere in the same place, turned vertical, with a smooth transition and two small slots. Decorations run from the leading edge to the back, not from the centre. "Propose shape and decoration variants."

- `crescents.py`: half superellipsoid sampled by direction from the core centre (point math, no booleans). The keel variant is a smooth maximum of the two radii, which gives the transition. Cutouts pull points back to a round-bottomed line.
- Claude's additions: plan outline pointed to blunt, horns swept back, stepped rim; fluting, chevrons, diamond chains, long and short bars.
- Assumption to confirm: the keel slots are one above and one below the flat crescent.
- Sheet: `journal/crescents_sheet.png` (A two small, B one medium, C keel), seeds in `crescents_sheet.json`.

## Luminary crescent: second pass (2026-12-13)

User: add a fourth row, as C with four 0.75 m ports (2 keel, 2 flat). The flare was too aggressive and covered the core. The flare needs a 0.1 m visible gap to the core, as on Zenith. The core is a complete sphere. Then: "I miss spoke. The crescent should have the same glowing decorations as the nose does in the zenith."

- Flare 0.7 m high to 0.25 m. A sphere of radius 2.1 is cut from the shell (Blender exact boolean; a Godot port needs its own method).
- The relief patterns are gone. Glow lines, dot and circle in the nose profile (glow 0.07 m, rim 0.12 m) start at the leading edge and run back.
- The stepped rim made a slit at the front; fixed.
- Raised decorations are to be baked to normal and glow maps, as on the nose.

## Luminary crescent: real baked maps in the sheet (2026-12-13)

User: "some look really aliased right now. Not good." The jagged edges came from pushing the decorations into the preview mesh.

- The sheet now uses the final method: a smooth coarse shell, and a normal map and glow map for each variant, computed per pixel (1024 px, top view).
- The ports are cut as clean U prisms (boolean), not by pulling grid points back.
- UVs are set before the cuts, so cut faces take the blank map corner.

## Luminary crescent: pointed lines (2026-12-13)

User: "The glow lines need to end in points like the zenith did. That is a core aesthetic."

- Each line tapers as on the Zenith nose (width and lip), and ends before the outline, a port or the core. Circle arcs have a point at each end.

User picked glow option G5 for A05 (`crescent_a05_glow.png`): one pair of lines and a dot.

## Luminary crescent kit (2026-12-13)

User picks: A01 A04 A05 A06 B01 B03 B04 C02 C03 C06 D01 D04.

- `kit_crescents.py` writes `kit/sol/kit_crescents.blend` (parts `crescent_<id>`, hitboxes, weapon empties `HardpointEmpty_nose_hp_*`), `crescent_params.json` and 512 px normal and glow maps.
- 2,000 to 3,600 triangles each. The stepped ones (A06, C02, C03) show slight shading marks on the coarse mesh.
- Not yet in a ship: halo, core and engine are next; the engine must not cut into the core.

## Luminary rear halo: first sheet (2026-12-13)

User: "Zenith halo rules but some exceptions. It will be a single halo at the back with a split in the middle for the engine."

- `halos_rear.py`: Zenith cross-sections, blades and inner glow. Arch radius 2.6 to 3.3 m, ends hidden in the crescent, a point on each side of the split (gap 2.4 to 3.4 m).
- Exception to the odd blade rule: each half has 2 to 5 blades, mirrored, and no centre blade.
- Sheet `journal/halos_rear_sheet.png` (H01 to H16), seeds in `halos_rear_sheet.json`.

User: "Shorter spikes. Spikes must not extend forward past the body, so provide a bit of buffer arc. Make the gap a little narrower." No spike aims farther than 68 degrees from the back; spikes about half as long; gap 1.8 to 2.5 m.

User: "Shorter fatter spikes and limit to 2, 3, or 4 spikes per [side]. Stretch the spike target arc in some instances." Blades 1.5 to 2.1 times as wide. Rows: round arc, stretched back, stretched out to the side, mixed.

## Luminary rear halo kit (2026-12-13)

User picks: H02 H04 H05 H07 H08 H12. `kit_halos_rear.py` writes `kit/sol/kit_halos_rear.blend` (`halo_R_<id>`, `halo_L_<id>`, hitboxes) and `halo_rear_params.json`. Engine is next.

## Luminary engine base: first sheet (2026-12-13)

User: the engines carry many of the Zenith rules on a different base. "Start with the base before we get to the glows", for example a flared cap at the back; cap and glow decoration can be one piece.

- `caps_rear.py`: a surface of revolution behind the core (0.1 m gap), narrow through the halo split, flared behind it. E smooth bell, F stepped tiers, G flattened. Sheet `journal/caps_rear_sheet.png`, shown with halo H07 (tightest split).

User: "That cap is facing the opposite way it should." Redone: wide flared lip against the core, taper toward the rear, glow face at the narrow end.

User sent a profile drawing (back shapes 1 circle, 2 vertical stadium, 3 horizontal stadium, 4 rounded plus; side shapes 1.1 to 4.2): "Use this as an idea". `caps_rear.py` now builds one cap for each of the 13 labels on the 2 m core (0.1 m gap). E, F, G sheet dropped.

User: "4.1 and 4.2 need smoothing between the lobes. 2.4 should be a ridge or an edge at the point, not a point. Other than that, good job." Lobe blend widened; 2.4 ends in a horizontal edge about 1 m long. Engine decorations are next.

## Luminary engine glows: first sheet (2026-12-14)

User: "Glow on the rear end like zenith. This is a smaller ship so it's a little less complex. Shapes are bar and circle again."

- `thrusters_rear.py`: Zenith lip (flat glow, raised rim) on each of the 13 caps, four layouts a to d, `journal/thrusters_rear_sheet.png`. Narrow caps (1.3 to 1.5, 2.4, 3.2, 4.2) use flat faces that point straight back.

User rules for the glows: "add one more shape, a ring". 1.x: only rings and circles, only in circular patterns (3 circles sit in a ring). 2.x and 3.x: only bars and circles; circles in a line; one bar along the long axis or 3 across it. 4.x: 4.1a to 4.1d, and on the point 4.2a. Sheets `thrusters_rear_round.png` and `thrusters_rear_long.png`.

User: "The engine decorations need to meld into the engine body." Tests of 1.2b, 2.1c, 1.5d with `weld_rear.py`: the Zenith weld (`zenith.weld`), then the joint is relaxed; the lip on the core is kept. No open edges. Sheet `journal/weld_rear_tests.png`.

User: "Looks a little messy. Maybe we go back to welding? Also I think there are too many polies on them." `weld_rear.py` now unions the crisp pods of the layout sheet onto a low-polygon cap (no curved blend): 1.2b 1246, 2.1c 1254, 1.5d 1504 triangles (before 3000 to 5200), one piece, no open edges.

User: "The transition is not smooth though." Then: "Yes and use geometry nodes if you have to automate flare fitting to the engine body." Each nozzle now ends in a quarter-round flare fitted to the body by the script (no geometry nodes). Join solver `MANIFOLD` (the exact solver failed on 1.5d). 1406, 1440, 1524 triangles. Open: 1.5d has a small ragged spot where the three flares meet at the tip.

## Luminary engine kit (2026-12-14)

User circled 19 engines on the two layout sheets: 1.1a 1.1b 1.2c 1.4a 1.5a 1.5d, 2.1b to 2.1e, 3.1b to 3.1e, 4.1a to 4.1d, 4.2a. `kit_engines_rear.py` writes `kit/sol/kit_engines_rear.blend` (`engine_<id>`, one mesh each, hitboxes, 900 to 2300 triangles) and `engine_rear_params.json`. Bars on round surfaces bend with the body. Small ragged spots at the flares of 1.5d and 4.2a. Not yet tested in Godot. Halo H02 to H12 overlap several caps (3.1 and 4.1 hit five of six): next.

User: "Only 0.1m clearance for the largest engine, yes". `kit_halos_rear.py` now fits each halo around all 19 engines (`CLEAR = 0.1`): larger arch first, split almost unchanged. Arch radius 3.80 to 3.91 m (was 2.70 to 3.25), split 1.8 to 2.4 m, nearest clearance 0.10 to 0.14 m. Picture `journal/halos_rear_fit.png` (widest engine 3.1b). Run `kit_engines_rear.py` before `kit_halos_rear.py`.

## First Luminary (2026-12-14)

Class `content/ships/luminary` (the registry does not scan `ships/sol/`). Variant `luminary_sol_c01`: crescent A05, engine 3.1c, halo H07, 2 m core with 24 sun rays (`bake/core_r2_normal.png`). `build_parts.py` has `build_luminary`. Stats are first guesses: mass 1200, thrust 110000, HP 360, two fixed small guns. `test/ZenithKitTest.tscn -- --class luminary --variant luminary_sol_c01` spawns it: five parts, five hulls, two guns, two engine points. Not flight-tested. Defect: the moved-back halo (radius 3.87 m) now ends outside the sides of crescent A05.

User: "No, widen a5 and lengthen its nose while keeping the weapons ports the same size." `kit_crescents.py` `RESIZE`: A05 half width 3.63 to 5.0 m, nose 4.14 to 5.4 m, port width unchanged (guns now at x = 3.1 m). The halo ends are inside the crescent again. In `ZenithKitTest` the ship yaws on its own (aim target at the origin), so pictures are a little turned.

User circled the back of the crescent: "Something goofy being shown here". Cause: the back cap was one polygon over a swept (not flat) rim, so it triangulated into false facets. `crescents.py` now builds it as vertical strips. All 12 crescent kit parts rebuilt.

## Luminary engine detail maps (2026-12-14)

User: "Do engine detail maps then I want to talk about the halos." `kit_engines_rear.py` now makes a coarse game mesh (24 segments, 6 rows, plain sloped rims, no flare) and bakes the fine mesh (64 segments, rims, flares) into `engine_<id>_normal.png` (512 px). `weld_rear.py`: `HIGH_MESH`, `LOW_MESH`; glow depths always come from the fine cap. Triangles 480 to 1050 (before 900 to 2300), no open edges, 1.5d included. `build_parts.py` copies the map beside `parts.blend`. Halo clearance not measured again (the coarse cap lies inside the fine one).

User: the engine pictures looked glitchy and low poly. Causes: the flare was only in the normal map (flat picture of a slope on a hard corner), bake rays started closer (0.12 m) than the source (0.14 m), and the source flare edge was jagged. Fix: the game mesh has a coarse flare (3 loops) landing on its own body, bake source finer (96 segments, 24 points per half circle, 15 degree flare steps), ray start 0.17 m. Triangles 500 to 1420. Halos refitted to the new engines (clearance at least 0.1 m). Picture `journal/engines_rear_wire.png`.

## Halo melt test (2026-12-14)

User: "I want them to smoothy melt into the halo ... the xy plane smooths and the z plane stays sharp" (spikes into the arch). `halos_melt.py`: one outline per half (arch plus radial spikes), inside corners rounded by a radius (grow then shrink), same cross-section as before with only the outer point moved, so the outline stays a sharp edge. Test of H07 at 0.2, 0.4, 0.7 m: `journal/halos_melt_test.png`, 1070 to 1250 triangles (plain 594).

User: "0.4 looks the best but make the curve with half as many edge loops". All six kit halos are now melted (`kit_halos_rear.py` uses `halos_melt.melted`, `PICKED` 0.4 m, `TOLERANCE` 0.06: loops in the corner curves 79 to 44). 370 to 445 triangles each. Engine clearance at least 0.11 m. Picture `journal/halos_rear_melted.png`.

## Iron Accord prows, first sheet (2026-12-14)
User gave a concept sheet (modular brutalist kit: flat bevelled blocks on a spine) and agreed to prow variations first.
`accord_prows.py`: 16 prows, 4 families (A block, B hammerhead, C wedge, D jaws with cannon). Pictures `journal/accord_prows_{angle,top}.png`, seeds `accord_prows.json`. Shape sheet only: overlapping parts, not welded. Picks: open.
User: "Don't build weapons in. We use Hard points and map weapons to them." Cannons removed; each prow has empty mounts (small 1.0 m, medium 1.5 m). Sheet rendered again.
User picked (circled on the angle sheet): **A01, B03, C01, D04**, one prow per family.
`accord_spines.py`: 16 spine modules (A trunk, B ribbed, C sponson seats, D citadel). Every Accord part now ends in one joint face (`JOINT` in accord_prows.py: 2.4 x 1.4 m, 0.3 m collar), so each prow fits each spine; prows got the collar too. Picks: open.
User picked spines (circled): **A01, B04, C01, D03**. Size class (frigate or corvette) open.
`accord_engines.py`: 16 aft engine blocks (A quad, B twin, C heavy + two small, D bank), joint face forward. Angle picture is seen from behind. Picks: open.
`accord_ships.py`: four joined previews S01-S04 (picked prows and spines; engines A01, B02, C04, D01 chosen by Claude, not picked). 15-17 m long, 4.9-6.5 m wide, 3-4 mounts.
User picked engine blocks (circled): **A01, B01, C03, D02**. Ship previews S01-S04 rendered again with them.
`accord_pods.py`: 16 side pods (A sponson, B nacelle on armoured pylon, C mount wing, D radiator). Picks: open.
User picked side pods (circled): **A01, A04, B02, B04, C01, C04, D01, D03**. Ships S01-S04 rendered with A01, B02, C01, D03.

## Accord kit built (2026-12-14)
User: one ship kit, a frigate. `accord_kit.py` builds prow, spine, aft engine block and mirrored pods with colour codes, hardpoint empties and hulls; `build_parts.py` uses it. `content/ships/accord_frigate` s01-s04, faction `data/factions/iron_accord.tres` (colours chosen by Claude). ZenithKitTest: 5 parts, 5 hulls, 3/4/7/3 hardpoints, 6/4/3/3 engine points. Name and stats are placeholders. Not flight-tested.
Turret import check: `test/turret_parts/parts.blend` (demo without guns) imports in Godot; TurretImportCheck PASS (3 turrets, 2/2/1 hardpoints armed, M01 mesh shared, all aim).
`accord_turrets.py`: first turret sheet, 16 bodies (A slab, B wedge, C drum, D gun shield; columns 01-02 one gun, 03-04 two). Barrels are a stand-in with the autocannon shape; each housing covers the weapon back box. Picks: open.

## Joints widened (2026-12-14)
User: the small connection points made the ship look insect-like. Parts now butt together (no 0.3 m neck), joint ends are full width, collar 3.2 x 1.7 m inside, ribbed-spine grooves shallow (waist 0.9+), nacelle pylons full height, pods sunk 0.15 m. Turret sheet on hold: next version shows hardpoint sizes on the picture.
User: "Make the middle parts thicker." Spines: half width 2.2-2.9 (was 1.7-2.3), about 20 % taller. Ships rebuilt.
User: "The spine can taper to the prow so it doesn't shelf." Spine ends now taper to the prow aft face and the engine block front face. Ships rebuilt.
User: "The taper is too long. Max 45 degrees. Lost some detail in the spine." Tapers are now 45 degrees on the largest step; plates, vents and ribs use the longer flat part; ribbed grooves deeper again (waist 0.78-0.86).
User: engine blocks 25 % shorter (long flat part). Length now 1.95-2.85 m. Ships rebuilt.
User: "I only wanted you to selectively shrink certain parts of the engine block not the nozzles or the details." Details back at their old size and place; only the plain front section is 25 % of the block length shorter (FLAT_CUT).
User layouts: 2 small, 1 medium, 2 medium, 3 small hardpoints. Turret sheet redone, one row per layout, sizes written on the picture; 2 small and 1 medium on a medium seat, 2 medium and 3 small on a new large seat (proposal).
User picked turrets (circled the drum column): **A03, B03, C03, D03**. Open: where large seats go on the frigate, and what the small seats carry.
User: the drum turret reads like World War German iron; lean the ships that way (concept sheet "Eisenbrecher"). Style test accord_iron.py (dressing layer, kit and game files unchanged): rivets, riveted side belts, boiler pipes, domes, exhaust stacks, periscope, pod iron bands, ram teeth, drum turrets on medium seats (preview). Not yet approved.
User approved the iron style: rivets as normals, ram teeth only on the hammer and one more (not the pointed prow; block chosen), no exhaust stacks, the rest into the kit. Done: accord_iron.py is now the kit dressing and writes shared/rivets_normal.png; turrets A03/B03/C03/D03 are in the kit (recipe `turrets`). S01-S03 carry B03, S04 carries B03 + C03. Game pictures: journal/accord_iron_game_*.png.
User: "the ship is too small and the turret is the wrong size for that slot." Hull parts x1.5 (SCALE), turrets shrunk to the medium seat width, guns unchanged.
User: "We forgot a 1 small drum turret." E03 made; every small seat now carries it (recipe `small_turret`).
User: "tune each of the turret points, set the turrets, set the range". First arc values by place (ARCS): spine 360, prow centre 270, off-centre 180 facing 60 out, engine aft 240. Picture journal/accord_turret_arcs.png for the user to correct.
User turret assignments per ship (letters) and aim: S03 side turrets straight out, D and E 115 degrees. "S03 A: B04" read as B03 (no B04 turret). Turrets never narrower than 0.75 m per gun.
User: "Hell no... Adjust the seat size and if need be, the part." / "dont shrink turrets from their original size." Turrets full size, each seat a barbette of the turret width; S01 C and S03 D, E raised so they fire over their neighbours.
User: ships must be kitbashed in Godot at system generation, not prebuilt in Blender. Spec section "Kit assembly in the game" written; no code yet.

2026-12-14 — Kit assembly moved into Godot (Iron Accord). Blender writes kit.blend (parts, mounts, turrets, hulls); ShipFactory assembles by mounts; variant id kit:<prow>-<spine>-<engine>-<pod>, "kit" = from system seed. Spine ends now one standard joint. accord_s01-s04 and two random mixes spawn with no errors; TurretCheck, TurretImportCheck, FixedCantCheck PASS. Zenith and Luminary still pre-built.
2026-12-14 — User: "Yes. And search the project for any instruction in conflict with this." Zenith and Luminary now use kit.blend and Godot assembly; old per-ship parts.blend folders removed. Conflicting text fixed in specs, skills, todo.

2026-12-15 — Pirate Skiff kit (first kit built with the general method). User picked Skiff thrusters A02, B03, C03, D01 from `pirate_thrusters.py` and set the faction look: bent scrap plate wrapped round frame edges, round pipes with clamps and flanges, no small rectangular blocks. Four hand-designed variants for each of core, prow, pod and outrigger (`pirate_skiff_parts.py`). User: the first outriggers were "a disjointed mess ... not functional"; rebuilt as single working machines and every sheet labelled with id and name. Four assembled Skiffs (`pirate_skiff_ships.py`) looked tower-like, so the fuselage was shortened and then fused with the thruster into one squat "core" (user: "combine the engine and middle into a single part"). User: nozzles on some cores too big; nozzle length x0.5 to x0.6 and radius x0.8 (`CORE_NOZZLE`, `CORE_NOZZLE_R`). Known faults: seam clutter at the core, small pods, outriggers and ram. Not committed.

2026-12-16 — User asked for a general skill plus a style file per faction. The skill `shipbuilding` is now the general method; `faction-sol` moved to `factions/sol.md` (+ `sol_parameters.md`), `factions/pirate.md` is new. Shared helpers moved to `partkit.py` (loft, box, collar, mount, tube, wrap, pipe, sheet and more); `accord_prows.py`, `pirate_thrusters.py` and `pirate_skiff_parts.py` import from it. `kit_template.py` is the skeleton. Spec section "General part-kit method" added. Check: pirate and Accord scripts still run; running them rewrote Accord json and pictures, which were restored with git. Known: only `accord_prows.py` was edited among the Accord scripts.

2026-12-16 — User: mark part joins with empties, and preview ships in Godot, not Blender. Skill step 4 is now "Preview in Godot"; the part contract has join empties (`Mount_<place>`); spec section updated. Pirate Skiff parts still need the empties and a kit file.

2026-12-16 — Ship Viewer built in Godot (`scenes/tools/ShipViewer.tscn`, spec `system-ship_viewer.md`): star light, stars sky, kit pickers, seed, sheet of 4, overlays. Blender never assembles ships; this is the preview step.

2026-12-16 — Collision moved into ShipFactory (outline of the part from above, extruded to its height). Blender hulls are ignored; `kit_hulls.py` and the hull step of `build_parts.py` are no longer used. Skill has no collision step.

## 2026-12-23 Civic shuttle variants
`civic_variants.py`: B/C/D shapes and tiers 1-3 for all 5 parts, written into `content/ships/civic_shuttle/kit.blend` and `ship.tres`. FitCheck passed; Ship Viewer mixes assemble.

Cab C01-C03 rebuilt as one mesh (extrude, bmesh): same outline, wider window, green runs from the hull joint (x ±1.4) to the tip. Other parts still use added shapes; hulls B, C, D do not match the joint colour yet.

Cab C: curved crowned nose top (flat at the hull joint), window longer (y 5.0 to 7.5), recessed, follows the curve.

Cab C winglets (user): none on tier 1, one pair on tier 2, larger pair on tier 3.

Cab C (user): no window trim, masts or other small detail. Tiers differ only in the winglets.

Cab B rebuilt like cab C (user: take the cab C directions as given): one mesh, curved top, two recessed windows, green to the tip, winglets only per tier.

Cab B (user): round nose, windows wrap over the front, thin pillar, wider panes. No winglets on B: side equipment housings on tiers 2 and 3 (tier 3 longer, with a work light).

Cab B (user): green area and windows run over the front of the nose and a little underneath. The lower nose is pulled back (tuck 0.22). A first try with tilted rings dented the lower sides.

Cab B: user liked the previous version better. Reverted the over-and-under nose to the round nose with 8 stations.

Cab B (user): removed the side bulge; width never grows past the hull joint width.

Cab B (user): B02 gets a radar dome on the chin; B03 side boxes replaced by round lobes (separate shells, user accepts that).

Cab D rebuilt as one mesh with the B/C rules. Tiers (Claude pick): D02 radar dome under the window, D03 dome and round side lobes.

Cab D (user: B-29 / yacht / Bentley): round bullet nose with glass panes. Tiers (Claude pick): D02 long side windows, D03 also a skylight.

Cab D (user: too many polygons): 23 panes of mixed size in place of 61, one station less at the front.

Cab D tiers (user): tier 1 top and front windows, tier 2 adds side windows, tier 3 adds a sun roof.

Cab D (user): the top window is on D03 only, the full width of the green top, and it meets the front glass.

Cab D03 (user): two pillars run front to back through the moon roof.

Hull B rebuilt as one mesh (limousine): joint section of cab D at both ends, one window line at the cab D side window height. B01 two windows a side, B02 four, B03 adds a moon roof with two pillars behind the turret. Proposal for hull C: glass lounge on the roof; hull D: narrow waist, round rear hips (not narrower than x 2.0, wing and nacelle roots reach inside).

Hull C (yacht, glass lounge: C01 lounge glass, C02 adds hull windows, C03 adds lounge skylight) and hull D (narrow waist, round hips: D01 waist windows, D02 all windows, D03 moon roof) rebuilt as one mesh. No added shapes on any hull now. zsh note: write ${L}0$t, not $L0$t.

Hull D (user: C and D windows too similar, give D a different role): cargo hauler. Wide hold (x 2.6), no side windows. D01 one door a side, D02 four hatches, D03 adds roof doors.

Hull D (user: C and D windows too similar, give D a different role): cargo hauler. Wide hold (x 2.6), no side windows. D01 one door a side, D02 four hatches, D03 adds roof doors.

Civic shuttle part stats by role (civic_stats.py): kind per shape, tiers +15% hp, +5% mass, role stats +25%. Highest part power 46 of 60. Ids not renamed; the parts list shows the kind.

2026-12-25: civic Roadster, Grand Tourer, Sovereign and Atlas built by four agents from the slot plan in system-shipgen.md, reviewed in 3 to 5 rounds. What helped: top view first, one shell per part, shared seat rings, mesh_audit.py after each build. What failed: tube prongs, tubes pushed through a flat stern, straight lofted hulls.
