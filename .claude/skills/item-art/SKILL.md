---
name: item-art
description: Make 2D pictures for any game asset that has no 3D model (goods, modules, other purchasable or carried things) in the All Space item style. Use when an asset needs an icon or picture, or when the item art style changes.
---

# Item art

One style for every asset without a 3D model: accurate isometric technical drawing with cel shading, clean even outline, high contrast, light from the upper left, one object, transparent background, 512 x 512.

## Make a picture

```
~/image-to-3dlab/.venv/bin/python .claude/skills/item-art/make_icon.py "<subject and colours>" content/<type>/<id>/icon.png [--seed N]
```

## Write the subject

- Get the facts from the asset's `.tres` file (name, description, category).
- Name one physical object, with its shape, material and 2 or 3 colours. For a group or a bulk material, name one container or one piece.
- Do not add style words. The script adds them.
- Do not ask for coloured glow or coloured outline. The game draws the coloured outline; its meaning is not decided (`docs/ideas/item-art.md`).

## Check

- Read the picture. Check: light from the upper left (right faces darker), one object, no text, clean edges, clear at 64 px, different from the other pictures.
- If it is wrong, change the subject or the seed. Change the style only when the user asks, then make all pictures again.

## Needs

- `draw-things-cli`, models in `~/draw-things-models` (FLUX.2 klein 4B, 6-bit).
- Background remover: `~/image-to-3dlab/scripts/bootstrap_matte.py` (ask before a download).
