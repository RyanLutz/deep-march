"""Pirate Skiff kit shape sheets: fuselage (root), prow, weapon pod, outrigger. Four unique variants each.
Run:  Blender -b --python pirate_skiff_parts.py            (all four sheets)
      Blender -b --python pirate_skiff_parts.py -- prow    (one sheet)
Writes journal/pirate_skiff_<part>_angle.png and _top.png. Variants are A01 A02 B01 B02 (read left to right, top to bottom).
Rules (user, 2026-12-15): scrap plates bend round frame edges as if hammered on; small details are round pipes with
clamps and flanges, never small rectangular blocks; nozzles and mounts are empty (no glow, no weapon barrels).
Frames: +Y is forward. Fuselage and prow join on the JOINT face. Pods and outriggers have their attach flange at x = 0
and reach out to +x (the game mirrors them for the other side). Shape sheets only: overlapping parts, not welded."""
import os, random, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from partkit import box, loft, mount, sheet, cyl, put, C, spike, band, shear, to_x, flange, pipe
from pirate_thrusters import COLLAR, collar, shift, tube, wrap, V

SOCKET = 0.6                                   # Skiff hardpoint mount width, m (weapons map to hardpoints in the game)
PARTS = ("core", "prow", "pod", "outrigger")
NAMES = dict(core=("slab + bell", "can + cluster", "wedge + boiler", "frame + fork"), prow=("jaws", "harpoon", "bull horn", "grate"),
             pod=("box", "gantry", "barrels", "shield"), outrigger=("fuel drums", "sensor", "winch", "radiator"))




















# --------------------------------------------------------------------------------------------- fuselage
def fuselage(i, rng, L=None, rear=True):
    w, t, c = 0.85, 0.65, 0.2
    L = L or (2.6, 2.4, 2.3, 2.8)[i]
    out = [collar(L - 0.1, L + COLLAR)] + ([collar(-COLLAR, 0.1)] if rear else [])
    if i == 0:                                           # slab: long chamfered armour block
        out.append((loft([(0, w, -t, t, c), (L * 0.2, w * 1.05, -t, t, c), (L * 0.75, w * 1.05, -t, t, c),
                          (L, w * 0.85, -t * 0.8, t * 0.8, c)]), False))
        out.append(wrap(0, w * 1.05, -t, t, c, L * 0.1, L * 0.65, 1, rng))
        out.append(wrap(0, w * 1.05, -t, t, c, L * 0.45, L * 0.95, -1, rng, flip=True, down=0.6))
        out += pipe([(-w * 0.3, L - 0.1, t + 0.1), (-w * 0.3, L * 0.45, t + 0.1), (-w * 1.15, L * 0.45, t + 0.1),
                     (-w * 1.15, L * 0.45, 0.0), (-w * 1.15, 0.4, 0.0)], 0.08)
        wd = w * 1.05
    elif i == 1:                                         # can: repurposed pressure cylinder with rib bands
        r = 0.85
        out.append(C(0, 0, 0, L, r))
        for y in (L * 0.2, L * 0.5, L * 0.8):
            out.append(band(0, 0, y, r))
        out.append(wrap(0, r, -r, r, 0.44, L * 0.3, L * 0.75, 1, rng, down=0.5))
        out += pipe([(w * 0.4, L - 0.1, r + 0.08), (w * 0.4, L * 0.3, r + 0.08), (w * 1.1, L * 0.3, r - 0.1),
                     (w * 1.1 + 0.1, 0.5, 0.2)], 0.07)
        wd = r
    elif i == 2:                                         # wedge: wide aft, narrow front, sheared sideways
        wing = loft([(0, w * 1.25, -t, t, c), (L * 0.5, w * 0.95, -t * 0.9, t * 0.9, c), (L, w * 0.5, -t * 0.7, t * 0.7, c)])
        out.append((shear((wing, False), 0.12)[0], False))
        out.append(wrap(0, w, -t, t, c, L * 0.05, L * 0.5, -1, rng))
        out.append(wrap(0, w * 0.8, -t * 0.8, t * 0.8, c, L * 0.5, L * 0.95, 1, rng, flip=True))
        out += pipe([(0.3, L - 0.1, t * 0.7 + 0.1), (0.3, L * 0.4, t + 0.1), (w * 1.1, L * 0.3, t * 0.4)], 0.07)
        wd = w * 1.1
    else:                                                # welded frame around an engine block
        for sx in (-1, 1):
            for sz in (-1, 1):
                out.append((box(sx * w, 0, L, 0.08, sz * t - 0.08, sz * t + 0.08, 0.03), False))
        for y in (0.3, L * 0.5, L - 0.4):
            for sx in (-1, 1):
                out.append((box(sx * w, y, y + 0.12, 0.08, -t, t, 0.03), False))
            for sz in (-1, 1):
                out.append((box(0, y, y + 0.12, w, sz * t - 0.07, sz * t + 0.07, 0.03), False))
        out.append(tube([(-w, 0.3, -t), (w, L * 0.5, t)], 0.05))
        out.append(tube([(w, L * 0.5 + 0.12, -t), (-w, L - 0.4, t)], 0.05))
        out.append((loft([(0.4, w * 0.6, -t * 0.6, t * 0.6, 0.2), (L - 0.5, w * 0.6, -t * 0.6, t * 0.6, 0.2)]), False))
        out.append(wrap(0, w, -t, t, c, L * 0.55, L * 0.9, 1, rng, down=0.4))
        out += pipe([(0.2, L - 0.2, t + 0.12), (0.2, 0.6, t + 0.12)], 0.07)
        wd = w
    state["wd"] = wd
    for s in (-1, 1):                                    # round attach flanges for the pods and outriggers
        out.append(flange(s * wd, L * 0.45, 0, s))
    return out, L


# --------------------------------------------------------------------------------------------- core
THRUSTER_PICK = ("A02", "B03", "C03", "D01")        # the user's picks, one per fuselage style
CORE_NOZZLE = (0.5, 0.55, 0.5, 0.6)                  # nozzle length scale per core (user: some nozzles too big)
CORE_NOZZLE_R = 0.8                                   # nozzle radius scale
CORE_BODY = 0.9                                      # length of the thruster block that is fused to the fuselage


def core(i, rng):
    """Fuselage and thruster as one part: a short fuselage with the engine block fused onto its rear.
    Only the front joint (to the prow) and the side flanges remain. The engine points are the nozzles."""
    import json
    import pirate_thrusters as T
    picks = json.load(open(os.path.dirname(os.path.abspath(__file__)) + "/pirate_thrusters.json"))
    out, L = fuselage(i, rng, L=(1.9, 1.8, 1.7, 2.1)[i], rear=False)
    tp = dict(picks[THRUSTER_PICK[i]], body=CORE_BODY, length=CORE_BODY, nr=CORE_NOZZLE_R)
    tp["nozzle"] *= CORE_NOZZLE[i]
    out += [shift(o, dy=-CORE_BODY) for o in T.parts(tp)[1:]]     # drop its own joint collar
    return out, L


# --------------------------------------------------------------------------------------------- prow
def prow(i, rng):
    L = (1.9, 2.2, 2.0, 1.5)[i]
    out = [collar(-COLLAR, 0.1)]
    if i == 0:                                           # jaws: two prongs, teeth inside, mount between them
        out.append((loft([(0, 0.7, -0.4, 0.4, 0.15), (0.9, 0.78, -0.4, 0.4, 0.15)]), False))
        for s, k in ((-1, 0.14), (1, 0.08)):
            prong = loft([(0.8, 0.24, -0.3, 0.3, 0.1), (L * 0.8, 0.24, -0.28, 0.28, 0.1),
                          (L + 0.5 * (k > 0.1), 0.05, -0.05, 0.05, 0.02)])
            out.append(shift(shear((prong, False), -s * k), dx=s * 0.55))
            for j in range(3):
                out.append(spike(s * (0.55 - 0.18 - j * 0.02), 0.9 + j * 0.35, 1.2 + j * 0.35 + rng.random() * 0.3, 0.07))
        out.append(wrap(0, 0.78, -0.4, 0.4, 0.15, 0.1, 0.8, 1, rng))
        out += mount(0, 0.55, 0.5, SOCKET)
    elif i == 1:                                         # harpoon: blunt base, long spear, hook on a side arm
        out.append((loft([(0, 0.7, -0.4, 0.4, 0.15), (L * 0.45, 0.5, -0.3, 0.3, 0.1), (L * 0.8, 0.22, -0.2, 0.2, 0.06)]), False))
        out.append(spike(0.15, L * 0.55, L + 1.0, 0.17))
        out += pipe([(-0.45, 0.8, 0.05), (-0.8, 1.2, 0.05), (-0.9, 1.7, 0.05), (-0.6, 2.1, 0.05), (-0.45, 1.9, 0.05)], 0.06, 1)
        out.append(spike(-0.62, 1.9, 2.5, 0.07))
        out.append(spike(-0.9, 1.65, 2.1, 0.06))
        out.append(wrap(0, 0.7, -0.4, 0.4, 0.15, 0.1, 0.9, -1, rng, flip=True))
        out += mount(-0.2, 0.5, 0.5, SOCKET)
    elif i == 2:                                         # bull horn: heavy block, two uneven curved horns
        out.append((loft([(0, 0.7, -0.4, 0.4, 0.15), (1.0, 0.8, -0.4, 0.4, 0.15)]), False))
        out.append(wrap(0, 0.8, -0.4, 0.4, 0.15, 0.1, 0.9, 1, rng))
        out += pipe([(0.3, 0.1, 0.5), (0.3, 0.7, 0.5)], 0.07, 1)
        for s, f in ((-1, 1.0), (1, 0.7)):
            route = [(s * 0.5, 0.8, 0), (s * 0.95, 1.2 * f + 0.1, 0), (s * 1.1, 1.9 * f, 0), (s * 0.75, 2.4 * f, 0)]
            out.append(tube(route, 0.16, sides=6, bend=0.3))
            out.append(spike(s * 0.75, 2.35 * f, 2.9 * f, 0.15))
        out += mount(0, 0.6, 0.5, SOCKET)
    else:                                                # grate: wide flat plate, sawtooth edge, welded bars
        out.append((loft([(0, 0.7, -0.4, 0.4, 0.15), (0.35, 1.0, -0.12, 0.12, 0.05), (L, 1.0, -0.12, 0.12, 0.05)]), False))
        for k in range(7):
            out.append(spike(-0.9 + k * 0.3, L, L + 0.3 + rng.random() * 0.55, 0.09))
        for k in range(4):
            out.append(tube([(-0.7 + k * 0.45, 0.45, 0.2), (-0.7 + k * 0.45, L - 0.1, 0.2)], 0.04, sides=5))
        out.append(tube([(-0.85, 0.5, 0.2), (0.9, 0.5, 0.2)], 0.05, sides=5))
        out.append(spike(1.0, 0.5, 1.4, 0.1))
        out.append(wrap(0.2, 0.7, -0.12, 0.12, 0.05, 0.4, L * 0.7, 1, rng, down=0.3))
        out += mount(-0.3, 0.55, 0.3, SOCKET)
    return out, L


# --------------------------------------------------------------------------------------------- weapon pod
def pod(i, rng):
    P = (2.2, 2.4, 2.0, 2.3)[i]
    out = []
    if i == 0:                                           # broadside: armoured box
        hw = 0.5
        out.append((loft([(0, hw, -hw * 0.9, hw * 0.9, 0.12), (P, hw, -hw * 0.9, hw * 0.9, 0.12)]), False))
        out.append(wrap(0, hw, -hw * 0.9, hw * 0.9, 0.12, 0.1, P * 0.6, 1, rng))
        out.append(wrap(0, hw, -hw * 0.9, hw * 0.9, 0.12, P * 0.4, P * 0.95, -1, rng, flip=True))
        out += pipe([(0.2, 0.1, hw * 0.9 + 0.08), (0.2, P * 0.5, hw * 0.9 + 0.08), (-0.25, P * 0.5, hw * 0.4)], 0.06)
        out += mount(0, P * 0.8, hw * 0.9 + 0.1, SOCKET)
    elif i == 1:                                         # gantry: skeleton frame round a cylinder with coil rings
        hw = 0.45
        out.append(C(0, 0, 0.2, P - 0.1, 0.28))
        for sx in (-1, 1):
            for sz in (-1, 1):
                out.append((box(sx * hw, 0, P, 0.06, sz * hw - 0.06, sz * hw + 0.06, 0.02), False))
        for y in (0.15, P * 0.5, P - 0.25):
            out.append((box(0, y, y + 0.1, hw, hw - 0.06, hw + 0.06, 0.02), False))
            out.append((box(0, y, y + 0.1, hw, -hw - 0.06, -hw + 0.06, 0.02), False))
        for y in (0.6, 0.85, 1.1, 1.35):
            out.append(band(0, 0, y, 0.28))
        out.append(wrap(0, hw, -hw, hw, 0.12, P * 0.55, P * 0.95, 1, rng, down=0.6))
        out += mount(0, P - 0.35, 0.28 + 0.15, SOCKET)
    elif i == 2:                                         # tubular: three mismatched barrels strapped together
        hw = 0.45
        for x, z, r, y1 in ((-0.25, 0.1, 0.24, P), (0.2, -0.1, 0.32, P * 0.8), (0.1, 0.4, 0.2, P * 0.9)):
            out.append(C(x, z, 0.1, y1, r))
        for y in (0.5, P * 0.55):
            out.append((loft([(y, hw, -hw * 0.8, hw * 0.9, 0.2), (y + 0.12, hw, -hw * 0.8, hw * 0.9, 0.2)]), "accent"))
        out += pipe([(-0.3, 0.2, 0.55), (-0.3, P * 0.7, 0.55), (0.0, P * 0.7, 0.62)], 0.05)
        out.append(wrap(0.1, 0.4, -0.4, 0.45, 0.14, P * 0.3, P * 0.8, 1, rng, down=0.5))
        out += mount(0.1, P * 0.85, 0.65, SOCKET)
    else:                                                # bulwark: sloped shield wedge in front of the pod
        hw = 0.5
        out.append(C(0, 0, 0.1, P, 0.3))
        out.append((loft([(0.1, hw * 1.2, -hw, hw * 0.9, 0.15), (P * 0.55, hw * 1.2, -hw, hw * 0.6, 0.15),
                          (P, hw * 0.2, -hw * 0.6, 0.1, 0.05)]), False))
        out.append(wrap(0, hw * 1.2, -hw, hw * 0.9, 0.15, 0.2, P * 0.7, -1, rng, down=0.8))
        out.append(wrap(0, hw * 1.2, -hw, hw * 0.9, 0.15, P * 0.3, P * 0.9, 1, rng, flip=True, down=0.5))
        out += pipe([(0.15, 0.1, hw * 0.9 + 0.08), (0.15, P * 0.4, hw * 0.9 + 0.08), (hw * 1.4, P * 0.4, 0.2)], 0.06)
        out += mount(0, P - 0.4, 0.3, SOCKET)
    wd = {0: 0.5, 1: 0.45, 2: 0.45, 3: 0.6}[i]
    out = [shift(o, dx=wd + 0.12) for o in out]
    out.append(flange(0, P * 0.3, 0, 1, 0.3))
    return out, P


# --------------------------------------------------------------------------------------------- outrigger
def outrigger(i, rng):
    """Each outrigger is one working machine that bolts to the flange, with a visible link to the hull."""
    Q = (2.0, 1.9, 1.9, 2.0)[i]
    out = []
    if i == 0:                                           # fuel drums: three drums held by two saddles, shared manifold
        drums = ((0.62, 0.0, 0.4, 0.2, Q - 0.1), (1.42, 0.0, 0.36, 0.0, Q - 0.3), (1.0, 0.55, 0.28, 0.3, Q - 0.2))
        for x, z, r, y0, y1 in drums:
            out.append(C(x, z, y0, y1, r))
        for y in (0.35, Q - 0.55):                       # saddle plates: one band wraps all three drums
            out.append((loft([(y, 0.85, -0.5, 0.85, 0.3), (y + 0.14, 0.85, -0.5, 0.85, 0.3)]), "accent"))
            out[-1] = shift(out[-1], dx=0.97)
        out.append((tube([(0.12, 0.5, 0.0), (0.4, 0.5, 0.0)], 0.1, sides=6)[0], False))
        out += pipe([(0.65, Q - 0.1, 0.2), (0.65, Q + 0.15, 0.2), (1.42, Q + 0.15, 0.2), (1.42, Q - 0.3, 0.2)], 0.06, 1)
        out += pipe([(1.0, Q - 0.2, 0.9), (1.0, Q + 0.15, 0.9), (1.0, Q + 0.15, 0.2)], 0.05, 1)
        out.append(wrap(1.05, 0.5, -0.4, 0.4, 0.15, Q * 0.45, Q * 0.8, 1, rng, down=0.5))
    elif i == 1:                                         # sensor: housing, mast, forward dish with a feed horn
        out.append(shift(to_x((loft([(0.0, 0.45, -0.3, 0.3, 0.1), (0.8, 0.45, -0.3, 0.3, 0.1)]), False)), dx=0.12))
        out.append(shift(to_x(wrap(0, 0.45, -0.3, 0.3, 0.1, 0.05, 0.75, 1, rng, down=0.4)), dx=0.12))
        out.append(tube([(1.0, 0.0, 0.3), (1.0, -0.1, 1.0)], 0.09, sides=6))
        out.append(C(1.0, 1.1, -0.35, -0.12, 0.28))      # dish back hub
        out.append(C(1.0, 1.1, -0.12, 0.0, 0.62))        # dish rim, facing forward
        out.append(tube([(1.0 - 0.45, 0.0, 1.1 + 0.4), (1.0, 0.7, 1.1), (1.0 + 0.45, 0.0, 1.1 + 0.4)], 0.025, sides=4, bend=0.05))
        out.append(C(1.0, 1.1, 0.7, 0.85, 0.07))         # feed horn
        out += pipe([(0.55, 0.0, 0.3), (0.55, -0.1, 0.5), (1.0, -0.1, 0.5)], 0.04, 1)
        out.append(tube([(0.4, 0.3, 0.3), (0.4, 0.3, 1.4)], 0.025, sides=4))
        out.append(tube([(0.7, -0.3, 0.3), (0.7, -0.3, 1.1)], 0.025, sides=4))
    elif i == 2:                                         # winch crane: housing, drum on top, braced boom, cable and hook
        out.append(shift(to_x((loft([(0.0, 0.5, -0.35, 0.35, 0.12), (1.0, 0.5, -0.35, 0.35, 0.12)]), False)), dx=0.12))
        out.append(shift(to_x(wrap(0, 0.5, -0.35, 0.35, 0.12, 0.1, 0.9, 1, rng, down=0.5)), dx=0.12))
        out.append(C(0.55, 0.55, -0.4, 0.4, 0.26))       # winch drum
        out.append(tube([(0.8, 0.0, 0.5), (1.6, 0.0, 0.9), (2.2, 0.0, 0.95)], 0.08, sides=6, bend=0.2))   # boom
        out.append(tube([(0.9, 0.0, 0.2), (1.9, 0.0, 0.85)], 0.04, sides=5))                           # brace
        out += pipe([(0.55, 0.0, 0.8), (2.2, 0.0, 0.8), (2.2, 0.0, 0.1)], 0.025, 1)                    # cable
        out.append(tube([(2.2, 0.0, 0.1), (2.2, 0.0, -0.15), (2.05, 0.0, -0.3), (1.9, 0.0, -0.15)], 0.06, sides=5))
        out.append(spike(2.2, -0.12, 0.12, 0.05, 0.05))
    else:                                                # radiator: tank, spine, tapering stack of heat fins, hot pipes
        out.append(shift(to_x(cyl(0, -0.4, 0.0, 1.5, 0.3)[:2]), dx=0.2))
        for x in (0.5, 1.2):
            out.append(shift(to_x(cyl(0, -0.4, x - 0.06, x + 0.06, 0.3 * 1.14)[:2]), dx=0.0))
        out.append((box(0.3, -0.55, 0.55, 0.06, -0.6, 0.55, 0.02), False))                              # spine
        for k, (y0, ln) in enumerate(((-0.5, 1.9), (-0.25, 1.6), (0.0, 1.3), (0.25, 1.0))):
            out.append((box(0.3 + ln / 2, y0 - 0.05, y0 + 0.05, ln / 2, -0.04, 0.5 - 0.0 * k, 0.01), False))
        out += pipe([(0.4, 0.0, -0.4), (0.4, 0.0, 0.3), (0.9, 0.0, 0.3)], 0.05, 1)
        out.append(shift(to_x(wrap(0, 0.3, -0.7, -0.1, 0.1, 0.2, 1.4, 1, rng, down=0.5)), dx=0.2))
    out.append(flange(0, 0, 0, 1, 0.3))
    return out, Q


BUILD = dict(core=core, prow=prow, pod=pod, outrigger=outrigger)
state = dict(i=0, part=PARTS[0])


def params(family, rng):
    p = dict(family=family, idx=state["i"], length=0, name=NAMES[state["part"]][state["i"]])
    state["i"] += 1
    return p


def run(part):
    state["i"], state["part"] = 0, part
    angle = (-0.55, 0.55, 0.62)

    def parts(p):
        rng = random.Random(sum(map(ord, part)) + p["idx"] * 13)
        out, p["length"] = BUILD[part](p["idx"], rng)
        return out

    sheet("pirate_skiff_" + part, (("A", "x"), ("B", "x")), params, parts, angle=angle, cell_size=(6.0, 7.0),
          cols=2, label_size=0.5, label=lambda vid, p: f"{vid}  {p['name']}")


if __name__ == "__main__":
    want = [a for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else PARTS
    for part in want:
        run(part)
