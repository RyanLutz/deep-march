"""The basic weapon set: data and grey-box models, one scaling rule by mount size per weapon type.

Run from the project root; it rewrites every file it owns, so change numbers HERE:
  /Applications/Blender.app/Contents/MacOS/Blender --background --python assets/blender/weapons/make_weapons.py
Plain `python3` writes the data only. `-- --only fusion,flare` makes only the models of these generator keys.
`-- --lineup <png>` also renders a line-up picture.

Rule: value = anchor * (d / anchor_d) ** exponent, d = mount diameter (data/hardpoint_sizes.tres).
Anchors are the existing weapons: autocannon at OMF200 / OMF320, pulse and beam laser at OMF120.
"""
import math, os, re, sys

try:
    import bpy
except ImportError:
    bpy = None

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
D = {k: float(v) for k, v in re.findall(r'"(\w+)": ([\d.]+)', open(f"{ROOT}/data/hardpoint_sizes.tres").read())}
LIMIT = 3.0  # barrel_limit_diameters


def sc(anchor, size, anchor_size, exp):
    return anchor * (D[size] / D[anchor_size]) ** exp


def num(v):
    v = float(f"{v:.3g}")
    return f"{v:.1f}" if v == int(v) else f"{v}"


# ─── .tres ───────────────────────────────────────────────────────────────────

def val(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return num(v)
    if isinstance(v, tuple):
        return "Color(%s)" % ", ".join(str(x) for x in v)
    if isinstance(v, dict):
        return "{\n%s\n}" % ",\n".join(f'"{k}": {val(x)}' for k, x in v.items())
    if isinstance(v, Name):
        return f'&"{v}"'
    return f'"{v}"'


class Name(str):
    pass


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w").write(text)


def weapon(wid, **f):
    body = "".join(f"{k} = {val(v)}\n" for k, v in f.items())
    write(f"{ROOT}/content/weapons/{wid}/weapon.tres",
          '[gd_resource type="Resource" script_class="WeaponDefinition" format=3]\n\n'
          '[ext_resource type="Script" path="res://core/resources/WeaponDefinition.gd" id="1"]\n\n'
          f'[resource]\nscript = ExtResource("1")\nid = "{wid}"\n{body}')


def projectile(pid, triggers, **f):
    """triggers: [(condition, value, [(kind, {field: value})])]"""
    out = ['[gd_resource type="Resource" script_class="ProjectileDefinition" format=3]\n']
    for rid, name in (("d", "ProjectileDefinition"), ("t", "ProjectileTrigger"), ("r", "ProjectileResult")):
        out.append(f'[ext_resource type="Script" path="res://core/resources/{name}.gd" id="{rid}"]')
    refs = []
    for i, (cond, value, results) in enumerate(triggers):
        rs = []
        for j, (kind, fields) in enumerate(results):
            body = "".join(f"\n{k} = {val(v)}" for k, v in fields.items())
            out.append(f'\n[sub_resource type="Resource" id="t{i}_r{j}"]\nscript = ExtResource("r")\nkind = "{kind}"{body}')
            rs.append(f'SubResource("t{i}_r{j}")')
        head = (f'\ncondition = "{cond}"' if cond != "impact" else "") + (f"\nvalue = {num(value)}" if value else "")
        out.append(f'\n[sub_resource type="Resource" id="t{i}"]\nscript = ExtResource("t"){head}\n'
                   f'results = Array[ExtResource("r")]([{", ".join(rs)}])')
        refs.append(f'SubResource("t{i}")')
    body = "".join(f"{k} = {val(v)}\n" for k, v in f.items())
    out.append(f'\n[resource]\nscript = ExtResource("d")\nid = "{pid}"\n{body}'
               f'triggers = Array[ExtResource("t")]([{", ".join(refs)}])\n')
    write(f"{ROOT}/content/projectiles/{pid}/projectile.tres", "\n".join(out))


END = ("end", {})


def hit(amount, dtype):
    return [("impact", 0, [("damage", {"amount": float(amount), "damage_type": dtype}), ("effect", {}), END])]


def burst_hit(amount, dtype, radius, scale):
    return [("impact", 0, [("explode", {"amount": float(amount), "damage_type": dtype, "radius": float(radius)}),
                           ("effect", {"effect": "explosion", "effect_scale": float(scale)}), END])]


def flight(seconds):
    return [("time", seconds, [END])]


def shot_down(amount, radius):
    return [("destroyed", 0, [("explode", {"amount": float(amount), "damage_type": "missile", "radius": float(radius)}),
                              ("effect", {"effect": "explosion", "effect_scale": 0.4})])]


# ─── Families ────────────────────────────────────────────────────────────────
# Each returns (weapon fields, projectile fields, triggers, ammo calibre or "").

def look(mid, color, s, trail=None):
    out = {"muzzle_flash": {"color": color, "id": mid, "scale": float(s)}}
    if trail:
        out["trail"] = {"color": color[:3] + (0.6,), "id": trail, "scale": float(s)}
    return out


def shell(size, dmg, rate, speed, rng, vol, price, w):
    w.update(fire_mode="automatic", fire_rate=rate)
    p = dict(movement="coast", launch_speed=speed, range=rng, uses_ammo=True, volume=vol, price=price,
             look_scale=sc(1.0, size, "OMF120", 0.5), **look("muzzle_autocannon", (1, 0.75, 0.3, 1), sc(1.0, size, "OMF120", 0.5), "trail_ballistic"))
    return w, p, hit(dmg, "ballistic") + flight(rng / speed * 1.2)


def gun(size):
    rate = sc(8.0, size, "OMF120", -0.6)
    mag = int(round(sc(250, size, "OMF120", -0.6), -1))
    w = dict(magazine_size=mag, reload_time=2.5, shot_heat=sc(32.0, size, "OMF120", 0.3) / rate,
             spread=0.6, spread_max=3.0, spread_per_shot=0.15, spread_recovery=8.0)
    return shell(size, sc(64.0, size, "OMF120", 0.5) / rate, rate, 700.0, sc(800, size, "OMF120", 0.5), sc(0.004, size, "OMF120", 2), 1, w)


def cannon(size):
    rate = sc(1.5, size, "OMF320", -1.0)
    w = dict(magazine_size=max(6, round(sc(60, size, "OMF120", -1.0))), reload_time=sc(2.0, size, "OMF120", 0.4),
             shot_heat=min(sc(30.0, size, "OMF320", 0.3) / rate, 30.0))
    return shell(size, sc(90.0, size, "OMF320", 0.5) / rate, rate, sc(800, size, "OMF320", 0.1), sc(1300, size, "OMF320", 0.55),
                 sc(0.02, size, "OMF120", 2), round(sc(5, size, "OMF120", 2)), w)


def pulse(size):
    w = dict(fire_rate=4.0, shot_power=sc(8.0, size, "OMF120", 0.75), shot_heat=sc(12.0, size, "OMF120", 0.5))
    p = dict(movement="instant", range=sc(200, size, "OMF120", 0.5),
             beam={"color": (0.55, 0.85, 1, 0.44), "flicker_hz": 20.0, "flicker_intensity": 0.25, "id": "beam_laser",
                   "width": sc(1.0, size, "OMF120", 0.5), "linger": 0.05},
             muzzle_flash={"color": (0.55, 0.85, 1, 1), "id": "muzzle_lazer", "size": sc(2.0, size, "OMF120", 0.5), "sustained": False})
    trig = [("impact", 0, [("damage", {"amount": float(num(sc(15, size, "OMF120", 0.75))), "damage_type": "energy_pulse"}), ("effect", {})])]
    return w, p, trig


def beam(size):
    w = dict(fire_mode="continuous", shot_power=sc(25.0, size, "OMF120", 0.75), shot_heat=30.0)
    p = dict(movement="instant", range=sc(600, size, "OMF120", 0.4),
             beam={"color": (1, 0.3, 0.15, 0.5), "flicker_hz": 14.0, "flicker_intensity": 0.15, "id": "beam_laser",
                   "width": sc(1.0, size, "OMF120", 0.7), "linger": 0.15},
             muzzle_flash={"color": (1, 0.34, 0.35, 1), "id": "muzzle_lazer", "size": sc(5.0, size, "OMF120", 0.5),
                           "sustained": True, "energy": 4.0})
    trig = [("impact", 0, [("damage", {"amount": float(num(sc(80, size, "OMF120", 0.75))), "damage_type": "energy_beam"}), ("effect", {})])]
    return w, p, trig


def bolt(size):
    rate = sc(3.0, size, "OMF120", -0.3)
    w = dict(fire_rate=rate, shot_power=sc(6.0, size, "OMF120", 0.75), shot_heat=sc(8.0, size, "OMF120", 0.5))
    color = (0.3, 1, 0.55, 1)
    p = dict(movement="coast", launch_speed=550.0, range=sc(500, size, "OMF120", 0.4), look_color=color,
             look_scale=sc(1.5, size, "OMF120", 0.6), **look("muzzle_lazer", color, sc(1.0, size, "OMF120", 0.5), "trail_ballistic"))
    return w, p, hit(float(num(sc(42, size, "OMF120", 0.75) / rate)), "energy_pulse") + flight(p["range"] / 550 * 1.2)


def plasma(size):
    rate = sc(0.8, size, "OMF200", -0.5)
    w = dict(fire_rate=rate, shot_power=sc(30.0, size, "OMF200", 0.6), shot_heat=min(sc(30.0, size, "OMF200", 0.4), 40.0))
    color = (0.6, 0.35, 1, 1)
    p = dict(movement="coast", launch_speed=250.0, range=sc(600, size, "OMF200", 0.4), look_color=color,
             look_scale=sc(4.0, size, "OMF200", 0.6), **look("muzzle_plasma_burst", color, sc(1.0, size, "OMF200", 0.5), "trail_ballistic"))
    radius = sc(8, size, "OMF200", 0.7)
    dmg = float(num(sc(80, size, "OMF200", 0.6) / rate))
    return w, p, burst_hit(dmg, "energy_pulse", float(num(radius)), float(num(sc(0.4, size, "OMF200", 0.7)))) + flight(p["range"] / 250 * 1.2)


def rocket(size):
    count = 6 + int((D[size] / 1.2 - 1.0) * 3)
    w = dict(fire_mode="burst", fire_rate=0.4, burst_count=count, burst_interval=0.08, spread=6.0, spread_max=6.0,
             magazine_size=count * 3, reload_time=sc(3.0, size, "OMF120", 0.4), shot_heat=1.0)
    p = dict(movement="coast", launch_speed=500.0, range=sc(500, size, "OMF120", 0.3), uses_ammo=True,
             volume=sc(0.02, size, "OMF120", 2), price=round(sc(5, size, "OMF120", 2)),
             **look("muzzle_missile_launch", (1, 0.6, 0.2, 1), sc(0.8, size, "OMF120", 0.5), "trail_missile_exhaust"))
    radius = float(num(sc(8, size, "OMF120", 0.5)))
    return w, p, burst_hit(float(num(sc(30, size, "OMF120", 0.5))), "missile", radius, float(num(sc(0.2, size, "OMF120", 0.5)))) + flight(p["range"] / 500 * 1.3)


def guided(size, dmg, rate, mag, mass, speed, accel, life, hp, vol, price, scale, reload):
    w = dict(fire_mode="single", fire_rate=rate, magazine_size=mag, reload_time=reload, shot_heat=10.0)
    p = dict(movement="thrust", launch_speed=40.0, range=float(num(speed * life * 0.7)), mass=mass, thrust=mass * accel,
             burn_time=life, turn_torque=mass * 5.0, max_speed=speed, guidance="target", lock_cone=60.0, guidance_delay=0.2,
             lost_target="reacquire", jam_resistance=0.5, hit_points=hp, hit_radius=float(num(sc(2.0, size, "OMF120", 0.5))),
             signature=1.0, damage_multipliers={"emp": 2.0}, uses_ammo=True, volume=vol, price=price, look_scale=scale,
             **look("muzzle_missile_launch", (1, 0.6, 0.2, 1), sc(1.2, size, "OMF120", 0.5), "trail_missile_exhaust"))
    radius = float(num(sc(12, size, "OMF120", 0.5)))
    trig = burst_hit(float(num(dmg)), "missile", radius, float(num(sc(0.4, size, "OMF120", 0.5)))) + shot_down(float(num(dmg * 0.2)), radius) + flight(life)
    return w, p, trig


def missile(size):
    return guided(size, sc(100, size, "OMF120", 1.2), sc(1.0, size, "OMF120", -0.5), 6, sc(20, size, "OMF120", 2), 500.0, 250.0, 6.0,
                  sc(20, size, "OMF120", 1.0), sc(0.2, size, "OMF120", 2), round(sc(40, size, "OMF120", 2)),
                  sc(1.0, size, "OMF120", 0.8), sc(4.0, size, "OMF120", 0.4))


def torpedo(size):
    return guided(size, sc(1200, size, "C4", 1.5), sc(0.25, size, "C4", -0.5), 2, sc(300, size, "C4", 2), 150.0, 60.0, 18.0,
                  sc(150, size, "C4", 1.0), sc(3.0, size, "C4", 2), round(sc(600, size, "C4", 2)),
                  sc(3.0, size, "C4", 0.8), sc(8.0, size, "C4", 0.4))


def fusion(size):
    """Charged wide beam: amount, power and heat per second. Heat capacity 100, cooling 15/s: one full beam fits."""
    w = dict(fire_mode="continuous", charge_time=sc(2.0, size, "OMF320", 0.4), partial_charge=True, min_charge=0.25,
             fire_duration=3.0, shot_power=sc(45.0, size, "OMF320", 0.75), shot_heat=30.0)
    p = dict(movement="instant", range=sc(600, size, "OMF320", 0.4), beam_width=sc(3.0, size, "OMF320", 0.8),
             look_color=(1, 0.62, 0.2, 0.9), charge_glow=sc(2.5, size, "OMF320", 0.8),
             beam={"color": (1, 0.55, 0.15, 0.6), "flicker_hz": 9.0, "flicker_intensity": 0.2, "id": "beam_laser", "linger": 0.35},
             muzzle_flash={"color": (1, 0.6, 0.2, 1), "id": "muzzle_lazer", "size": sc(8.0, size, "OMF320", 0.5),
                           "sustained": True, "energy": 6.0})
    trig = [("impact", 0, [("damage", {"amount": float(num(sc(200, size, "OMF320", 0.75))), "damage_type": "heat"}), ("effect", {})])]
    return w, p, trig


def flare(size):
    """Arc: the middle leaps out, the ends drift behind. EMP first (shield, then systems), then heat."""
    life, drag, reach = 1.2, 2.0, sc(180, size, "OMF250", 0.5)
    speed = reach * drag / (1 - math.exp(-drag * life))
    w = dict(fire_mode="automatic", fire_rate=0.4, shot_power=sc(45.0, size, "OMF250", 0.75), shot_heat=35.0)
    p = dict(movement="arc", launch_speed=speed, range=reach * 0.9, arc_end_speed=speed * 0.3, arc_degrees=75.0, arc_drag=drag,
             arc_thickness=sc(7, size, "OMF250", 0.5), arc_thickness_end=sc(24, size, "OMF250", 0.5), arc_fade_start=0.35,
             arc_segments=24, look_color=(1, 0.6, 0.15, 0.85), **look("muzzle_plasma_burst", (1, 0.7, 0.25, 1), sc(1.2, size, "OMF250", 0.5)))
    trig = [("impact", 0, [("damage", {"amount": float(num(sc(60, size, "OMF250", 0.5))), "damage_type": "emp"}),
                           ("damage", {"amount": float(num(sc(60, size, "OMF250", 0.5))), "damage_type": "heat"}), ("effect", {})])]
    return w, p, trig + flight(life)


# generator key -> (builder, display name, description, projectile id prefix, ammo calibre prefix, price at OMF200, barrel in diameters)
FAMILIES = {
    "gun": (gun, "Gun", "Fast automatic gun with small shells.", "gun_shell", "shell", 2800, 2.2),
    "cannon": (cannon, "Cannon", "Slow cannon with heavy shells.", "cannon_shell", "shell", 3500, 2.8),
    "pulse_laser": (pulse, "Pulse Laser", "Energy weapon firing concentrated photon bursts. Effective against shields.", "laser_pulse", "", 4000, 1.4),
    "beam_laser": (beam, "Beam Laser", "Sustained energy beam. Effective against shields and hull at range.", "laser_beam", "", 6000, 1.8),
    "bolt": (bolt, "Bolt Shooter", "Fires energy bolts. Needs no ammunition.", "energy_bolt", "", 4000, 1.8),
    "plasma": (plasma, "Plasma Caster", "Slow ball of plasma with a small blast. Makes much heat.", "plasma_ball", "", 7000, 1.6),
    "missile": (missile, "Missile Rack", "Launches fast guided missiles.", "missile", "missile", 6000, 1.0),
    "rocket": (rocket, "Rocket Pod", "Fires a barrage of unguided rockets.", "rocket", "rocket", 3000, 1.1),
    "torpedo": (torpedo, "Torpedo Tube", "Launches a slow, very heavy torpedo. It can be shot down.", "torpedo", "torpedo", 10000, 2.0),
    "fusion": (fusion, "Fusion Beam", "Charges, then fires a wide beam of extreme heat. An early release fires a weaker beam.", "fusion_beam", "", 9000, 2.0),
    "flare": (flare, "Solar Flare", "Casts an arc of plasma that drains shields and disrupts systems. Short range.", "solar_flare", "", 8000, 1.2),
}
FACTION = {"fusion": "sol", "flare": "sol"}   # the others: any faction
FOLDER = {"fusion": "fusion_beam", "flare": "solar_flare", "missile": "missile_rack", "rocket": "rocket_pod", "torpedo": "torpedo_tube"}
CALIBRE = {("gun", "OMF60"): "7mm", ("gun", "OMF90"): "12mm"}
CALIBRE.update({("cannon", s): f"{mm}mm" for s, mm in zip(
    ["OMF120", "OMF160", "OMF250", "C4", "C3", "C2", "C1", "C0"], [30, 50, 105, 200, 300, 400, 600, 800])})
SIZES = {
    "gun": ["OMF60", "OMF90"],
    "cannon": ["OMF120", "OMF160", "OMF250", "C4", "C3", "C2", "C1", "C0"],
    "pulse_laser": ["OMF60", "OMF90", "OMF160"],
    "beam_laser": ["OMF200", "OMF250", "OMF320", "C4", "C3", "C2", "C1", "C0"],
    "bolt": ["OMF60", "OMF90", "OMF160", "OMF250"],
    "plasma": ["OMF200", "OMF320", "C4", "C3", "C2"],
    "missile": ["OMF120", "OMF160", "OMF200", "OMF250", "OMF320"],
    "rocket": ["OMF160", "OMF200", "OMF250", "OMF320"],
    "torpedo": ["C4", "C3", "C2", "C1", "C0"],
    "fusion": ["OMF320", "C4", "C3", "C2", "C1", "C0"],
    "flare": ["OMF250", "OMF320", "C4", "C3"],
}
# Existing weapons that fill a cell: (type, size, calibre). Types: content/weapon_types/. Their firing numbers stay.
EXISTING = {"autocannon-small": ("gun", "OMF120", "20mm"), "autocannon-medium": ("cannon", "OMF200", "75mm"),
            "autocannon-large": ("cannon", "OMF320", "150mm"), "pulse_laser-small": ("pulse_laser", "OMF120", "")}


def fit(size):
    """Ship fit values of one size."""
    return dict(mass=sc(5.0, size, "OMF120", 2), volume=sc(2.0, size, "OMF120", 2))


def set_fields(path, fields):
    text = open(path).read()
    for k, v in fields.items():
        line = f"{k} = {val(v)}"
        if re.search(rf"^{k} = .*$", text, re.M):
            text = re.sub(rf"^{k} = .*$", lambda _: line, text, flags=re.M)
        else:
            text = text.replace("[resource]\n", f"[resource]\n", 1).rstrip("\n") + f"\n{line}\n"
    open(path, "w").write(text)


def make_data():
    models = []  # (weapon id, family, size)
    for fam, sizes in SIZES.items():
        build, name, desc, pid_prefix, ammo, base_price, _ = FAMILIES[fam]
        for size in sizes:
            tag = size.lower()
            wid = f"{FOLDER.get(fam, fam)}-{tag}"
            pid = f"{pid_prefix}-{tag}"
            w, p, triggers = build(size)
            cal = CALIBRE.get((fam, size))
            ammo_type = f"{ammo}_{cal or tag}" if ammo else ""
            wtype = FOLDER.get(fam, fam)
            full = f"{cal} {name}" if cal else name
            price = int(round(sc(base_price, size, "OMF200", 2), -1))
            if (fam, size) == ("rocket", "OMF120"):
                continue
            faction = {"faction": FACTION[fam]} if fam in FACTION else {}
            weapon(wid, display_name=full, description=desc, **faction, tier=1, size=Name(size), type=Name(wtype),
                   model=f"res://content/weapons/{wid}/{wid}.glb", price=price, **fit(size), **w,
                   default_projectile=pid, **({"ammo_type": ammo_type} if ammo_type else {}))
            projectile(pid, triggers, display_name=(f"{full} Round" if cal else f"{size} {name} Round") if ammo else f"{full} Shot", description=desc, **faction, tier=1,
                       **({"ammo_type": ammo_type} if ammo_type else {}), **p)
            models.append((wid, fam, size))

    # OMF120 rocket pod: the old single "Dumb Rocket" launcher keeps its id and model.
    w, p, triggers = rocket("OMF120")
    weapon("torpedo_launcher-small", display_name="Rocket Pod", description=FAMILIES["rocket"][2], tier=1, size=Name("OMF120"),
           type=Name("rocket_pod"), model="res://content/weapons/torpedo_launcher-small/torpedo_launcher-small.glb",
           price=int(round(sc(3000, "OMF120", "OMF200", 2), -1)), **fit("OMF120"), **w,
           default_projectile="rocket-omf120", ammo_type="rocket_omf120")
    projectile("rocket-omf120", triggers, display_name="Rocket Pod Round", description=FAMILIES["rocket"][2], tier=1,
               ammo_type="rocket_omf120", **p)

    for wid, (wtype, size, cal) in EXISTING.items():
        set_fields(f"{ROOT}/content/weapons/{wid}/weapon.tres",
                   dict(tier=1, type=Name(wtype), **fit(size), **({"ammo_type": f"shell_{cal}"} if cal else {})))
        if cal:  # the old autocannon shells stay unlimited (uses_ammo off): default ship loadouts keep firing
            set_fields(f"{ROOT}/content/projectiles/autocannon_shell-{wid.split('-')[1]}/projectile.tres", {"ammo_type": f"shell_{cal}"})
    set_fields(f"{ROOT}/content/weapons/beam_laser-small/weapon.tres", {"type": Name("beam_laser")})
    return models


# ─── Models (Blender; +Y is the barrel direction, Godot -Z) ──────────────────

def cyl(d, radius, length, y, x=0.0, z=0.0, sides=8):
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius * d, depth=length * d,
                                        location=(x * d, (y + length / 2) * d, z * d), rotation=(math.pi / 2, 0, 0))


def box(d, sx, sy, sz, y=0.0, x=0.0, z=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x * d, y * d, z * d))
    bpy.context.object.scale = (sx * d, sy * d, sz * d)


def parts(fam, d, reach):
    """Mount centre at the origin; everything in mount diameters."""
    cyl_z = 0.12
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.5 * d, depth=0.2 * d, location=(0, 0, 0.0))
    body = reach - 0.45
    if fam == "gun":
        box(d, 0.45, 0.8, 0.3, 0.0, z=0.25)
        for x in (-0.09, 0.09):
            cyl(d, 0.045, reach - 0.4, 0.4, x=x, z=0.27, sides=6)
    elif fam == "cannon":
        box(d, 0.7, 0.9, 0.4, -0.05, z=0.3)
        cyl(d, 0.13, reach - 0.4, 0.4, z=0.3)
        cyl(d, 0.18, 0.25, reach - 0.25, z=0.3)
    elif fam == "pulse_laser":
        box(d, 0.5, 0.8, 0.32, 0.0, z=0.26)
        cyl(d, 0.12, reach - 0.4, 0.4, z=0.28, sides=6)
        cyl(d, 0.17, 0.12, reach - 0.12, z=0.28, sides=6)
    elif fam == "beam_laser":
        box(d, 0.6, 0.8, 0.35, 0.0, z=0.28)
        cyl(d, 0.1, reach - 0.4, 0.4, z=0.3)
        for i in range(3):
            cyl(d, 0.2, 0.08, 0.55 + i * (reach - 0.75) / 2.5, z=0.3)
    elif fam == "bolt":
        box(d, 0.55, 0.8, 0.34, 0.0, z=0.27)
        for x in (-0.14, 0.14):
            box(d, 0.08, reach - 0.4, 0.16, 0.4 + (reach - 0.4) / 2, x=x, z=0.28)
        cyl(d, 0.06, reach - 0.6, 0.4, z=0.28, sides=6)
    elif fam == "plasma":
        box(d, 0.7, 0.8, 0.4, -0.05, z=0.3)
        cyl(d, 0.22, reach - 0.75, 0.35, z=0.32)
        for x in (-0.24, 0.24):
            box(d, 0.08, 0.5, 0.25, reach - 0.25, x=x, z=0.32)
    elif fam == "missile":
        box(d, 0.9, reach, 0.5, reach / 2 - 0.4, z=0.36)
        for x in (-0.22, 0.22):
            for z in (0.24, 0.48):
                cyl(d, 0.09, 0.15, reach - 0.4, x=x, z=z, sides=6)
    elif fam == "rocket":
        cyl(d, 0.42, reach - 0.15 + 0.4, -0.4, z=0.5, sides=10)
        box(d, 0.2, 0.5, 0.2, 0.0, z=0.12)
        for i in range(7):
            a = i * math.tau / 6
            r = 0.0 if i == 6 else 0.26
            cyl(d, 0.08, 0.15, reach - 0.15, x=r * math.cos(a), z=0.5 + r * math.sin(a), sides=6)
    elif fam == "torpedo":
        cyl(d, 0.33, reach + 0.3, -0.45, z=0.45, sides=10)
        cyl(d, 0.38, 0.2, reach - 0.35, z=0.45, sides=10)
        box(d, 0.5, 0.8, 0.25, 0.0, z=0.2)
    elif fam == "fusion":   # thick barrel in a cage of three rails, wide mouth
        box(d, 0.85, 0.95, 0.5, -0.05, z=0.35)
        cyl(d, 0.2, reach - 0.4, 0.4, z=0.35)
        for x, z in ((-0.3, 0.25), (0.3, 0.25), (0.0, 0.65)):
            box(d, 0.08, reach - 0.6, 0.08, 0.4 + (reach - 0.6) / 2, x=x, z=z)
        cyl(d, 0.36, 0.25, reach - 0.25, z=0.35, sides=12)
    elif fam == "flare":   # short, with a wide flat horn
        box(d, 0.7, 0.8, 0.4, -0.05, z=0.3)
        cyl(d, 0.2, reach - 0.65, 0.35, z=0.3)
        box(d, 1.1, 0.3, 0.22, reach - 0.15, z=0.3)
        for x in (-0.5, 0.5):
            box(d, 0.12, 0.45, 0.3, reach - 0.225, x=x, z=0.3)
    return 0.5 if fam in ("rocket",) else 0.45 if fam == "torpedo" else 0.36 if fam == "missile" else 0.35 if fam == "fusion" else 0.3


def build_model(fam, d):
    before = set(bpy.data.objects)
    reach = FAMILIES[fam][6]
    z = parts(fam, d, reach)
    made = [o for o in bpy.data.objects if o not in before]
    bpy.ops.object.select_all(action="DESELECT")
    for o in made:
        o.select_set(True)
    bpy.context.view_layer.objects.active = made[0]
    bpy.ops.object.join()
    mesh = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh.name = "WeaponModel"
    mat = bpy.data.materials.get("greybox") or bpy.data.materials.new("greybox")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.22, 0.22, 0.24, 1)
    bsdf.inputs["Roughness"].default_value = 0.7
    mesh.data.materials.clear()
    mesh.data.materials.append(mat)
    muzzle = bpy.data.objects.new("Muzzle", None)
    bpy.context.collection.objects.link(muzzle)
    muzzle.location = (0, reach * d, z * d)
    far = max(max((v.co.length for v in mesh.data.vertices)), muzzle.location.length)
    assert far <= LIMIT * d, f"{fam} {d}: reach {far:.2f} m over {LIMIT * d:.2f} m"
    return mesh, muzzle, far / d


def make_models(models):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    worst = {}
    for wid, fam, size in models:
        mesh, muzzle, far = build_model(fam, D[size])
        worst[fam] = max(worst.get(fam, 0), far)
        bpy.ops.object.select_all(action="DESELECT")
        mesh.select_set(True)
        muzzle.select_set(True)
        bpy.ops.export_scene.gltf(filepath=f"{ROOT}/content/weapons/{wid}/{wid}.glb", export_format="GLB", use_selection=True)
        bpy.data.meshes.remove(mesh.data)
        bpy.data.objects.remove(muzzle)
    print("REACH in mount diameters (limit 3):", {k: round(v, 2) for k, v in worst.items()})


def lineup(path):
    """One row per type, one column per size, to scale."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    order = list(D)[:-1]  # without SX
    x = {}
    at = 0.0
    for s in order:
        x[s] = at + D[s] * 0.6
        at += D[s] * 1.2 + 1.0
    rows = ["gun", "cannon", "pulse_laser", "beam_laser", "bolt", "plasma", "missile", "rocket", "torpedo", "fusion", "flare"]
    have = {(f, s) for f, ss in SIZES.items() for s in ss}
    have |= {("cannon", "OMF200"), ("cannon", "OMF320"), ("gun", "OMF120"), ("pulse_laser", "OMF120"), ("rocket", "OMF120")}
    y = 0.0
    for fam in rows:
        sizes = [s for s in order if (fam, s) in have]
        depth = max(D[s] for s in sizes) * 3.4 + 1.5
        y -= depth
        for s in sizes:
            mesh, muzzle, _ = build_model(fam, D[s])
            mesh.location = (x[s], y, 0)
        text = bpy.data.curves.new(fam, "FONT")
        text.body, text.size, text.align_x = fam, 3.0, "RIGHT"
        label = bpy.data.objects.new(fam, text)
        label.location = (-2, y, 0)
        bpy.context.collection.objects.link(label)
    for s in order:
        text = bpy.data.curves.new(s, "FONT")
        text.body, text.size, text.align_x = s, 1.3 if D[s] < 4 else 2.0, "CENTER"
        label = bpy.data.objects.new(s, text)
        label.location = (x[s], 2, 0)
        label.rotation_euler = (0, 0, math.pi / 2) if D[s] < 4 else (0, 0, 0)
        bpy.context.collection.objects.link(label)
    scene = bpy.context.scene
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    w, h = at + 20, -y + 12
    cam.ortho_scale = max(w, h)
    co = bpy.data.objects.new("c", cam)
    tilt = math.radians(25)
    mid = ((at - 18) / 2, (y + 8) / 2)
    co.location = (mid[0], mid[1] - 500 * math.sin(tilt), 500 * math.cos(tilt))
    co.rotation_euler = (tilt, 0, 0)
    bpy.context.collection.objects.link(co)
    scene.camera = co
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.show_cavity = True
    scene.display.shading.show_object_outline = True
    scene.display.shading.color_type = "SINGLE"
    scene.display.shading.single_color = (0.75, 0.75, 0.77)
    scene.render.resolution_x = 2400
    scene.render.resolution_y = int(2400 * h / w)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


made = make_data()
print(f"DATA: {len(made)} new weapons + rocket pod + {len(EXISTING)} existing")
if bpy:
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1].split(",")
        made = [m for m in made if m[1] in only]
    make_models(made)
    if "--lineup" in sys.argv:
        lineup(sys.argv[sys.argv.index("--lineup") + 1])
