"""Draw one item picture: generate, cut out, crop, save as a 512 px transparent PNG.

~/image-to-3dlab/.venv/bin/python make_icon.py "<subject and colours>" <out.png> [--seed N]
"""
import argparse, subprocess, sys, tempfile
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path.home() / "image-to-3dlab"))
from image_to_3dlab import matte  # noqa: E402

MODEL = "flux_2_klein_4b_q6p.ckpt"
STYLE = ("game inventory icon of {}, a single object, accurate technical illustration, isometric "
         "view, correct proportions, straight ruled lines, symmetrical precise geometry, engineering "
         "drawing accuracy, clean dark outline of even width, flat cel shading lit by one light from the upper left, top faces brightest, left faces medium, "
         "right faces in hard shadow, high contrast, rich colours, plain very dark navy background, centered, no text")
SIZE, MARGIN = 512, 24  # final canvas and empty border, px

ap = argparse.ArgumentParser()
ap.add_argument("subject")
ap.add_argument("out", type=Path)
ap.add_argument("--seed", type=int, default=42)
a = ap.parse_args()

with tempfile.TemporaryDirectory() as tmp:
    raw = Path(tmp) / "raw.png"
    subprocess.run(["/opt/homebrew/bin/draw-things-cli", "generate",
                    "--models-dir", str(Path.home() / "draw-things-models"), "--model", MODEL,
                    "--prompt", STYLE.format(a.subject), "--width", "1024", "--height", "1024",
                    "--steps", "4", "--cfg", "1", "--seed", str(a.seed), "--disable-preview",
                    "-o", str(raw)], check=True, capture_output=True)
    im = Image.open(raw).convert("RGB")

im.putalpha(matte.LeanSession(matte.model_file(matte.LEAN_MODEL)).mask(im))
cut = Image.fromarray(matte.clean_edges(np.array(im)))
cut = cut.crop(cut.getchannel("A").point(lambda v: 255 if v > 16 else 0).getbbox())
cut.thumbnail((SIZE - 2 * MARGIN,) * 2, Image.Resampling.LANCZOS)
canvas = Image.new("RGBA", (SIZE, SIZE))
canvas.paste(cut, ((SIZE - cut.width) // 2, (SIZE - cut.height) // 2))
a.out.parent.mkdir(parents=True, exist_ok=True)
canvas.save(a.out)
print(a.out)
