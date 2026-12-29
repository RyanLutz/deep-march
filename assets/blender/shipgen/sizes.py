"""Hardpoint sizes of the game (data/hardpoint_sizes.tres, system-weapon_data.md "Hardpoint sizes"): OMF60, OMF90,
OMF120, OMF160, OMF200, OMF250, OMF320, C4, C3, C2, C1, C0, SX. The ship scripts key their turret models by the
legacy words small / medium / large; omf() gives the name that goes into ship.tres and the HardpointEmpty name.
A new script writes the size names directly (omf() passes them through)."""

LEGACY = {"small": "OMF120", "medium": "OMF200", "large": "OMF320"}


def omf(size):
    return LEGACY.get(size, size)


def omf_parts(part_stats):
    """part_stats with the size names in every "hardpoints" entry."""
    return {k: {**v, "hardpoints": {h: omf(s) for h, s in v["hardpoints"].items()}} if "hardpoints" in v else v
            for k, v in part_stats.items()}
