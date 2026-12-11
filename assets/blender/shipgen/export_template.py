"""Write the constants of zenith.py to content/ships/sol/zenith/template.tres (Godot ShipGenTemplate).
Run with system python3:  python3 assets/blender/shipgen/export_template.py
Only top-level UPPER_CASE assignments with literal values are exported."""
import ast, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "../../.."))
SRC = os.path.join(HERE, "zenith.py")
OUT = os.path.join(ROOT, "content/ships/sol/zenith/template.tres")
SKIP = {"DIR", "PREVIEW"}           # Blender-only (file paths, screen colours)
SPLIT = {"RANGES": "ranges", "CHOICES": "choices"}
BUILDER = "res://gameplay/shipgen/ZenithBuilder.gd"   # the class rules in Godot


def gd(v):
    """Python literal to Godot text-resource literal."""
    if v is None:
        return "null"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return repr(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, (list, tuple)):
        return "[" + ", ".join(gd(x) for x in v) + "]"
    if isinstance(v, dict):
        return "{\n" + ",\n".join(f"{gd(k)}: {gd(x)}" for k, x in v.items()) + "\n}"
    raise TypeError(type(v))


def main():
    tree = ast.parse(open(SRC).read())
    consts, split = {}, {}
    for node in tree.body:
        if not isinstance(node, ast.Assign):
            continue
        if any(isinstance(n, (ast.Name, ast.Call, ast.Attribute)) for n in ast.walk(node.value)):
            continue                # depends on code: not a constant
        value = eval(compile(ast.Expression(node.value), SRC, "eval"), {"__builtins__": {}})   # literals and arithmetic (1 / 3)
        target = node.targets[0]
        pairs = [(target, value)] if isinstance(target, ast.Name) else \
            list(zip(target.elts, value)) if isinstance(target, ast.Tuple) else []    # A, B = 1, 2
        for t, v in pairs:
            if isinstance(t, ast.Name) and t.id.isupper() and t.id not in SKIP:
                (split if t.id in SPLIT else consts)[t.id] = v
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w") as f:
        f.write('[gd_resource type="Resource" script_class="ShipGenTemplate" load_steps=3 format=3]\n\n')
        f.write('[ext_resource type="Script" path="res://core/resources/ShipGenTemplate.gd" id="1"]\n')
        f.write(f'[ext_resource type="Script" path="{BUILDER}" id="2"]\n\n')
        f.write("[resource]\nscript = ExtResource(\"1\")\nbuilder = ExtResource(\"2\")\n")
        f.write("constants = " + gd(consts) + "\n")
        for name, field in SPLIT.items():
            f.write(f"{field} = " + gd(split.get(name, {})) + "\n")
    print(f"{len(consts)} constants -> {OUT}")


main()
