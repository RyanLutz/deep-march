extends Resource
class_name ShipGenTemplate

## Generator template of one ship class (system-shipgen.md §12). Numbers only; the rules live in
## the class builder script. Written from the Blender template by
## assets/blender/shipgen/export_template.py: edit the Python constants, then export again.

## Class builder (GDScript). Builds the parts tree from this template and a genome.
@export var builder: Script
## Every named constant of the Blender template (UPPER_CASE name -> number, string, array, dictionary or null).
@export var constants: Dictionary = {}
## Varying numbers: name -> [min, base, max]. The seed picks uniformly inside.
@export var ranges: Dictionary = {}
## Discrete picks: name -> {value: weight}.
@export var choices: Dictionary = {}
## Raise when the pick rules change, so the same seed may give a different ship.
@export var version: int = 1
