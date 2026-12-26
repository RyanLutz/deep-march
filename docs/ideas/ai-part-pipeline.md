# AI part pipeline (image to mesh)

Status: raw. Not a spec. Nothing is built. The test pictures named below are on `feat/blender-ships` only.

## User idea (2026-12-19)

Make ship parts a different way. Step 1: local image generation (text to image or other). Step 2: image to mesh. Step 3: if the mesh is dense and messy, an agent builds low-poly blocks over it in Blender.

Goal: low-poly parts like the hand-built shuttle (about 40 to 150 faces per part, flat facets, vertex colours only, no UV, no normal maps).

## Findings (research 2026-12-19, mine)

No tool makes 40 to 150 face parts directly. The block-over step (step 3) stays needed.

### Local on Apple Silicon (M4 Pro, 24 GB, 169 GB free)

- AssetFurnace (github.com/Bingeljell/image-to-3dlab): runs Pixal3D, TRELLIS.2, Hunyuan3D-MLX, SF3D. Has a Finish step that retopologises with Blender 4.2+. Can run as an MCP server. 32 GB RAM is recommended on Mac; 24 GB is below that.
- Modly (github.com/lightningpixel/modly): Hunyuan3D 2, TripoSG, Trellis2.
- Timings reported: Hunyuan3D about 9 min, TRELLIS.2 15 to 35 min per mesh.
- Hunyuan3D-MLX weights: about 13 GB. Licence: Tencent Community License (check terms before use in a shipped game).
- Installer (`install.sh`) read and judged benign: clones the repo, runs `uv sync`, no weights, sends an anonymous install count unless `DO_NOT_TRACK=1`.

### Low-poly mesh generators (research models)

DeepMesh (public 0.5B weights), MeshRipple, MeshAnything V2 (up to 1,600 faces), PolyFlow. All are still far denser than the target. None is a ready local tool for this use.

### Hosted options (prices as found, check before use)

- Runware TRELLIS.2: about $0.02 per model.
- fal.ai Hunyuan3D v2 Mini Turbo $0.08; v2 $0.16 (white); v3.1 Rapid $0.225; v3.6 $0.60 (geometry only).
- Replicate TRELLIS-2: about $0.82.
- Subscriptions: about $20 to $30 per month (Meshy, Tripo, Rodin).
- Privacy: send only concept images, never project or personal details.

### Retopology

Blender QuadriFlow: mixed results on hard-surface parts. Not enough alone.

## Proposed pipeline (mine)

1. Concept image per part (Gemini refs exist in `assets/blender/shipgen/refs/<ship>/`, or a local image model).
2. Image to dense mesh (local or hosted). Output is a reference only.
3. Agent builds the low-poly part in Blender over the dense mesh, by script, in the hand-built style.
4. Rules the block-over step must enforce, because the generator cannot: the join rings (for example the hull end rings), vertex colour codes (red, green, yellow, blue), flat facets, no UV, part naming, size in metres.
5. Godot `ShipFactory` kitbashes the parts as now. Blender stays part-only.

## Local test result (2026-12-19, mine)

- Setup: AssetFurnace installed in `~/image-to-3dlab`. Hunyuan3D 2.0 shape weights only (4.6 GB, no paint weights). Command: `uv run python -m hy3dmlx.pipeline img.png --out out.glb --weights weights/Hunyuan3D-2/hunyuan3d-dit-v2-0 --steps 30 --octree 256 --quantize 8` in `hunyuan_mlx/shape`.
- Input: crop of the Gemini kitbash picture (whole shuttle, angled view). Pictures: `assets/blender/shipgen/builds/civic_shuttle/steps/15_hunyuan_test_*.png`.
- Time: 4.7 minutes on the M4 Pro, 24 GB. It ran without problems.
- Output: 183,384 verts, 366,732 faces. The ship shape is good: hull, nose, wings, nacelles with inlets, belly pods.
- Problem: the crop still had the grid floor and dimension lines. The model meshed them as a slab and thin rods. Inputs need a clean background (remove it first).
- Surface is smooth and soft, not hard-surface. It works as a shape reference only.
- Not tested yet: single part inputs (nose, engine), background removal, the Finish retopology step, Blender block-over.

## Local picture engine test (2026-12-19, mine)

- FLUX.2 klein 4B (Apache-2.0) installed through `scripts/bootstrap_flux_image.py --yes` (8.9 GB, plus a checked `sd-cli` binary in `~/image-to-3dlab/vendor/sdcpp`). It runs from the command line: `vendor/sdcpp/sd-cli --diffusion-model ... --vae ... --llm ... -p "<prompt>" --cfg-scale 1.0 --sampling-method euler --steps 4 -W 1024 -H 1024 --seed N --diffusion-fa -o out.png`. The weight paths are in `~/.cache/huggingface/hub`. One picture takes about 64 s.
- The picture and 3D models run as separate processes, so they are never in memory together.
- Prompt rules learned (user feedback):
  - Follow the colour set: red body, green accent, yellow glow, blue engine glow. Name the exact hex codes (`#00ff00` for green; `#00aa00` came out dark).
  - No glass. Glow represents glass. The nose glow is a wide window, not a narrow strip.
  - Ask for flat unlit colours, no panel lines, no rivets, no text, plain white background.
- Single part pictures (nose alone) looked bad: domes and wedges with no sense of direction. User decision: draw the whole ship and split it into parts later, in the block-over step.
- Whole ship pictures (seeds 31 to 34, `steps/19_flux_ship_sheet.png`) look toy-like. Seed 32 and 34 were the closest. Not good enough alone.

## Multi-view input (user direction, 2026-12-19)

User supplied a four-view sheet of the shuttle (front, side, top, rear) in `refs/civic_shuttle/multiview/`. These are cleaner than the first kitbash crop.

- Hunyuan3D 2.0 (the engine tested) takes one image only.
- Pixal3D takes front, back, left and right pictures (`--back`, `--right`, `--left`). It has no top view input. Weights: about 8.4 GB plus 5.9 GB for the multi-view flows (`scripts/bootstrap_pixal3d.py --multiview`).
- TRELLIS.2 has a multi-view patch (denoiser predictions averaged per view). It needs a roughly 1 hour Mac setup.
- Both need full Xcode to compile Metal kernels. This Mac has only the Command Line Tools. Blocker, and it is the user's to install.
- Recommendation (mine): install Xcode, then run Pixal3D with front, rear and the side picture. The top view stays unused.
- The input sheet has a grey look, so the mesh will have no colour codes. Colour is added in the block-over step.

## Open

- Does the dense mesh help the block-over step more than the existing reference images?
- Licence fit for a shipped game.
