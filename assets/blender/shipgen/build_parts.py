"""Build a class's kit.blend from the part kit and write its ship.tres data. Run by hand, outside the game:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python build_parts.py -- <class folder>
<class folder> = content/ships/<class>/ and holds recipe.json: {"faction": "sol", "class": "zenith"} (Sol), or a
"kit" entry with the turrets per part (Iron Accord, accord_kit.py). The game assembles the ships from the kit
(system-shipgen.md, Kit assembly in the game). kit.blend holds every part once, with its hull, hardpoints and mount
empties; detail images sit beside it as `<part>_normal.png` and `<part>_glow.png`."""
import bpy, json, os, re, sys, shutil

HERE = os.path.dirname(os.path.abspath(__file__)) + "/"
HULL = "-hitbox-convcolonly"


def append(blend, wanted):
    """Append every object whose name wanted(name) accepts, with its mesh. Returns the objects by name."""
    with bpy.data.libraries.load(blend, link=False) as (src, dst):
        dst.objects = [n for n in src.objects if wanted(n)]
    got = {o.name: o for o in dst.objects if o}
    for o in got.values():
        bpy.context.scene.collection.objects.link(o)
    return got


def core(radius):
    """A complete sphere with the UV layout the sun-ray map is made for, in the core colour (secondary)."""
    import kit_hulls
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=radius)
    ob = bpy.context.object
    ob.name = ob.data.name = "core_1-orb"
    bpy.ops.object.shade_smooth()
    color = ob.data.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
    for d in color.data:
        d.color = (0.0, 1.0, 0.0, 1.0)
    kit_hulls.hull(ob)
    return ob


def write_class_data(path, hardpoints, kit, part_stats):
    """ship.tres: hardpoint types (and turret arcs), default weapons, part stats, the kit, and the named variants as
    fixed kit ids. `hardpoints` maps id -> arc in degrees for turrets, or None for a fixed gun."""
    ids = sorted(hardpoints)
    types = {k: "fixed" if hardpoints[k] is None else "full_turret" if hardpoints[k] >= 360 else "partial_turret" for k in ids}
    arcs = {k: hardpoints[k] for k in ids if hardpoints[k] is not None}
    lines = [l for l in open(path).read().split("\n") if not l.startswith(("turret_arcs = ", "kit = "))]
    for i, line in enumerate(lines):
        key = line.split(" = ")[0]
        if key == "hardpoint_types":
            lines[i] = "hardpoint_types = " + json.dumps(types)
            if arcs:
                lines[i] += "\nturret_arcs = " + json.dumps(arcs)
        elif key == "part_stats":
            lines[i] = "part_stats = " + json.dumps(part_stats) + "\nkit = " + json.dumps(kit)
        elif key == "default_loadout":
            load = json.loads(line.split(" = ", 1)[1])
            load["weapons"] = {k: "autocannon_light" for k in ids}
            load["fire_groups"] = {k: [1] for k in ids}
            lines[i] = "default_loadout = " + json.dumps(load)
        elif key == "variants":
            variants = json.loads(line.split(" = ", 1)[1])
            for v in variants.values():
                if "parts" in v:      # a hand-picked pre-built variant becomes a kit id
                    picked = []
                    for slot in kit["slots"]:
                        category, name = next(iter(slot["parts"].items()))
                        picked.append(v["parts"][category].removeprefix(name % ""))
                    v["kit_id"] = "kit:" + "-".join(picked)
                for stale in ("parts", "parts_file", "detail_normals", "kit"):
                    v.pop(stale, None)
            lines[i] = "variants = " + json.dumps(variants)
    open(path, "w").write("\n".join(lines))


def old_part_stats(path):
    """{part kind: stats} from the current ship.tres, so a rebuild keeps the tuned values."""
    line = next(l for l in open(path).read().split("\n") if l.startswith("part_stats = "))
    out = {}
    for name, stats in json.loads(line.split(" = ", 1)[1]).items():
        out.setdefault(name.split("_")[0], stats)
    return out


def build_sol(folder, recipe):
    """Zenith (nose, engine, halos on the engine's mounts, core) or Luminary (crescent, rear engine, rear halo, core)."""
    import kit_hulls
    KIT = HERE + "kit/" + recipe["faction"] + "/"
    zenith = recipe["class"] == "zenith"
    nose = "nose" if zenith else "crescent"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    files = (f"kit_{nose}s", "kit_engines" if zenith else "kit_engines_rear", "kit_halos" if zenith else "kit_halos_rear")
    for name in files:
        prefix = dict(kit_crescents="crescent_", kit_noses="nose_").get(name, "engine_" if "engines" in name else "halo_")
        append(KIT + name + ".blend", lambda x: x.startswith((prefix, "AttachEmpty_halo_", "HardpointEmpty_")))
    if zenith:
        ob = append(HERE + "ship.blend", lambda x: x == "core_1-orb")["core_1-orb"]
        ob.location = (0, 0, 0)
        kit_hulls.hull(ob)
    else:
        core(recipe["core_radius"])

    hardpoints = {}
    for o in list(bpy.data.objects):
        if o.name.startswith("HardpointEmpty_"):
            base, part = o.name.split("@")
            o.name = f"{base}__{part}"
            hardpoints["_".join(base.split("_")[1:-1])] = None
        elif o.name.startswith("AttachEmpty_halo_"):          # AttachEmpty_halo_<r|l>_<mount>_<engine id>
            side, mount, engine = o.name.split("_", 4)[2:]
            o.name = f"Mount_halo_{side}_{mount}__engine_{engine}"

    meshes = sorted((o for o in bpy.data.objects if o.type == "MESH" and not o.name.endswith(HULL)), key=lambda o: o.name)
    if zenith:
        for o in [o for o in meshes if o.name.startswith("halo_")]:
            mark = bpy.data.objects.new(f"Mount_hull_{o['mount']}__{o.name}", None)
            bpy.context.scene.collection.objects.link(mark)
            mark.parent = o
    ids = lambda prefix: [o.name.removeprefix(prefix) for o in meshes if o.name.startswith(prefix)]
    kit = dict(parts_file="kit.blend", fixed=dict(core="core_1-orb"), slots=[
        dict(parts=dict(nose=nose + "_%s"), ids=ids(nose + "_")),
        dict(parts=dict(engine="engine_%s"), ids=ids("engine_")),
        dict(parts=dict(halo_l="halo_L_%s", halo_r="halo_R_%s"), ids=ids("halo_L_"))],
        joins=[[f"halo_{s}", "engine", f"Mount_halo_{s}", "Mount_hull"] for s in "lr"] if zenith else [],
        detail_normals={})
    assert ids("halo_L_") == ids("halo_R_")

    # detail images beside kit.blend
    stats = old_part_stats(folder + "ship.tres")
    motifs = json.load(open(KIT + "engine_params.json")) if zenith else {}
    for o in meshes:
        kind = o.name.split("_")[0]
        for image in ("normal", "glow"):
            src = f"{KIT}{o.name}_{image}.png"
            if os.path.exists(src):
                shutil.copy(src, folder)
        if zenith and kind == "engine":
            kit["detail_normals"][o.name] = f"shared/engine_motif_{motifs[o.name.removeprefix('engine_')]['motif']}_normal.png"
    shutil.copy(HERE + ("bake/core_normal.png" if zenith else "bake/core_r2_normal.png"), folder + "core_1-orb_normal.png")

    # rows by kind; the game places parts by their mounts, so the layout is only for reading the file
    rows, count = {}, {}
    for o in meshes:
        kind = o.name.rsplit("_", 1)[0] if o.name.startswith("halo_") else o.name.split("_")[0]
        row = rows.setdefault(kind, len(rows))
        o.location = (count.get(kind, 0) * 20.0, -row * 25.0, 0.0)
        count[kind] = count.get(kind, 0) + 1
        hull = bpy.data.objects.get(o.name + HULL)
        if hull:
            hull.location = o.location

    write_class_data(folder + "ship.tres", hardpoints, kit, {o.name: stats[o.name.split("_")[0]] for o in meshes})
    bpy.ops.wm.save_as_mainfile(filepath=folder + "kit.blend")
    print("BUILT", folder, {k: count[k] for k in rows}, sorted(hardpoints))


def build_accord(folder, recipe):
    """Iron Accord kit: every part once, for the game to assemble. <folder> is the class folder."""
    import accord_kit
    bpy.ops.wm.read_factory_settings(use_empty=True)
    accord_kit.build_kit(folder, recipe["kit"])
    accord_kit.accord_iron.write_normal_map(folder + "shared/rivets_normal.png")
    bpy.ops.wm.save_as_mainfile(filepath=folder + "kit.blend")
    print("BUILT", folder, len(bpy.data.objects), "objects")


def build(folder):
    recipe = json.load(open(folder + "recipe.json"))
    return (build_accord if "kit" in recipe else build_sol)(folder, recipe)


if __name__ == "__main__":
    sys.path.insert(0, HERE)
    f = sys.argv[sys.argv.index("--") + 1]
    build(f if f.endswith("/") else f + "/")
