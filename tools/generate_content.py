#!/usr/bin/env python3
"""Author the remaining climbing routes for every collection.

Each collection has a hand-defined design curve: a grade ramp, a wall family,
a hold palette per difficulty tier, and a modifier schedule that introduces a
mechanic before combining it. The result is structurally distinct routes, not
the same ladder with a higher grade stamped on it.

Run from the project root:  python3 tools/generate_content.py
Existing level files are never overwritten.
"""

import json
import math
import os
import re
import sys

LEVELS_ROOT = "data/levels"
COLLECTIONS_FILE = "data/collections.json"

# ── Grades ──────────────────────────────────────────────────────────────────
def v_value(grade: str) -> int:
    body = grade[1:].upper()
    if body == "B":
        return 0
    return int(body) + 1


def v_name(value: int) -> str:
    return "VB" if value == 0 else "V%d" % (value - 1)


def grade_ramp(window, start_frac: float, count: int):
    lo, hi = v_value(window[0]), v_value(window[1])
    start = lo + (hi - lo) * start_frac
    out = []
    for k in range(count):
        t = 1.0 if count == 1 else k / (count - 1)
        out.append(v_name(int(round(start + (hi - start) * t))))
    return out


# ── Walls ───────────────────────────────────────────────────────────────────
def wall(width=460.0, top=-560.0, lean=0.0, top_edge=False, ground=214.0):
    half = width / 2.0
    points = [
        {"x": -half + lean, "y": top},
        {"x": half + lean * 0.35, "y": top + 1.76},
        {"x": half + 6.0, "y": ground},
        {"x": -half - 6.0, "y": ground},
    ]
    return {
        "enabled": True,
        "ground_left_index": 3,
        "ground_right_index": 2,
        "top_edge_indices": [0] if top_edge else [],
        "points": points,
    }


def clamp_x(x, width):
    limit = width / 2.0 - 46.0
    return max(-limit, min(limit, x))


# ── Route builder ───────────────────────────────────────────────────────────
def build_holds(moves, width, foot_spacing=2, mod_for=None):
    """Turn a list of (hold_type, dy, lateral) into holds + interleaved feet.

    `mod_for(index, hold_type)` returns a list of modifier dicts.
    """
    holds = [{"type": "START", "x": 0.0, "y": 0.0}]
    x, y = 0.0, 0.0
    feet = 0
    for i, (hold_type, dy, lateral) in enumerate(moves):
        side = 1 if i % 2 == 0 else -1
        x = clamp_x(x + side * lateral, width)
        y -= dy
        hold = {"type": hold_type, "x": round(x, 2), "y": round(y, 2)}
        mods = mod_for(i, hold_type) if mod_for else []
        if mods:
            hold["modifiers"] = mods
        holds.append(hold)

        if i % foot_spacing == 0:
            feet += 1
            holds.append({
                "type": "FOOT",
                "x": round(clamp_x(x - side * 42.0, width), 2),
                "y": round(y + 26.0, 2),
            })
    return holds, x, y, feet


def make_level(name, grade, env, weather, intensity, holds, crashpads, wall_poly,
               label="", top_on_edge=False, last_x=0.0, last_y=0.0):
    if not top_on_edge:
        holds.append({"type": "TOP", "x": round(last_x, 2), "y": round(last_y - 104.0, 2)})
    return {
        "name": name,
        "grade": grade,
        "environment": env,
        "discipline": "bouldering",
        "weather": weather,
        "weather_intensity": intensity,
        "holds": holds,
        "crashpads": crashpads,
        "wall_polygon": wall_poly,
    }


def pads(width, spacing=224.0, y=192.0):
    n = max(1, int(width // spacing))
    out = []
    for i in range(n + 1):
        out.append({"x": round(-width / 2.0 + i * (width / n), 2), "y": y})
    return out


# ── Per-collection design ───────────────────────────────────────────────────
PALETTES = [
    ["JUG", "JUG", "CRIMP", "JUG", "FOOT"],
    ["JUG", "CRIMP", "CRIMP", "SLOPER", "JUG"],
    ["CRIMP", "CRIMP", "SLOPER", "POCKET", "JUG"],
    ["CRIMP", "SLOPER", "POCKET", "UNDERCLING", "CRIMP"],
    ["POCKET", "SLOPER", "CRIMP", "UNDERCLING", "POCKET"],
]

NAMES = {
    "intro-gym": ["Warm-Up Wall", "Tick Marks", "High Step", "Match Point", "Static Twice",
                  "Deadpoint"],
    "granite-crag": ["Jammed Crack", "Lichen Slab", "Windward Arete", "Layback Dihedral",
                     "Granite Traverse", "Flared Cracks", "Bare Knuckle", "Cold Friction",
                     "Sloper Roof", "Highball Finish"],
    "building": ["Scaffold", "Fire Escape", "Hangboard Grid", "Chimney Line", "Overhang Bay",
                 "Column Traverse", "Facade Dyno"],
    "sandstone": ["Grain Edge", "Soft Cakes", "Desert Varnish", "Hueco Traverse",
                  "Undercut Arete", "Biscuit Ledge", "Sandbag Slab", "Pocket Pull",
                  "Choss Pinnacle", "Wind Scoop", "Iron Oxide", "Bridal Veil",
                  "Z-Crack", "Flatiron", "Mantle Shelf", "Hoodoo Finish"],
    "wood-gym": ["Tension Board", "Cross Through", "Pinch Ladder", "System Wall",
                 "Volume Traverse", "Comp Paddle", "Slopey Rail", "Shoulder Press",
                 "Last Rep"],
    "cave": ["Low Ceiling", "Stalactite", "Black Box", "Blind Slot", "Echo Chamber",
             "Headlamp", "Squeeze Box", "Deep Roof", "No Light Left"],
    "ice": ["Glaze", "Runnels", "Cauliflower", "Screw Pick", "Frozen Seep",
            "Brittle Curtain", "Wind Plume"],
    "deep-water-solo": ["Tidal Traverse", "Sea Cliff", "Slick Jug", "Wet Sloper",
                        "Salt Rime", "Tide Line", "Foam Traverse", "Deep Six",
                        "Splash Zone", "Undercut Arch", "Chalkless", "Green Room",
                        "Overhang Drop", "Barnacle Rail", "Salt Spray", "Brine Dyno",
                        "Last Wave", "Waterline"],
    "mountaineering": ["Shield Wall", "Storm Ridge", "Alpine Start", "Summit Push"],
    "desert": ["Sun Anvil", "Heat Mirage", "Sandstone Sauna", "Burning Man",
               "Dry Heat", "Mojave Rail", "Scorched Earth", "Cactus Ledge",
               "Wind Shadow", "Red Rock", "Flash Point", "Sirocco",
               "Dune Traverse", "Parched", "Sundial", "Copper Roof",
               "Ash Fall", "Last Water"],
    "jungle": ["Canopy", "Vine Traverse", "Leaf Litter", "Moss Slab", "Hidden Hueco",
               "Understory II", "Rain Shadow", "Root System", "Foliage",
               "Damp Pump", "Orchid Shelf", "Mud Slide", "Macaw Line",
               "Green Hell", "Liana Rail", "Fungal Finish", "Monsoon",
               "Secret Garden", "Jungle Law"],
}

# dir, env, first/last index, grade window, wall family, weathers, pads?
DESIGN = {
    "intro-gym": dict(dir="tutorial", env="gym", start=15, count=6, window=("VB", "V4"),
                      frac=0.45, width=470, height=560, weathers=[0], pads=True,
                      feet=2, falling=True),
    "granite-crag": dict(dir="granite_crag", env="granite", start=11, count=10,
                         window=("VB", "V6"), frac=0.45, width=520, height=600,
                         weathers=[5, 1], pads=True, feet=2, edge=True, falling=True),
    "building": dict(dir="building", env="building", start=4, count=7, window=("V1", "V7"),
                     frac=0.3, width=440, height=580, weathers=[5, 1], pads=True,
                     feet=2, edge=True, switching=True, falling=True),
    "sandstone": dict(dir="sandstone", env="sandstone", start=5, count=16,
                      window=("V2", "V8"), frac=0.18, width=500, height=600,
                      weathers=[5], pads=True, feet=2, edge=True, fragile=True,
                      falling=True),
    "wood-gym": dict(dir="wood_gym", env="wood gym", start=2, count=9,
                     window=("V3", "V9"), frac=0.12, width=480, height=580,
                     weathers=[5, 0], pads=True, feet=2, moving=True, falling=True),
    "cave": dict(dir="cave", env="cave", start=2, count=9, window=("V4", "V9"),
                 frac=0.18, width=460, height=560, weathers=[2], pads=True,
                 feet=2, fragile=True, falling=True),
    "ice": dict(dir="ice", env="ice", start=4, count=7, window=("V3", "V8"),
                frac=0.22, width=470, height=580, weathers=[3, 6], pads=True,
                feet=2, slippery=True, fragile=True, falling=True),
    "deep-water-solo": dict(dir="dws", env="deep water solo", start=3, count=18,
                            window=("V4", "V10"), frac=0.1, width=540, height=640,
                            weathers=[1, 5], pads=False, feet=2, edge=True,
                            slippery=True, fragile=True, falling=True),
    "mountaineering": dict(dir="mountaineering", env="mountaineering", start=2, count=4,
                           window=("V6", "V10"), frac=0.25, width=420, height=820,
                           weathers=[4, 1, 3, 5], pads=True, feet=2, edge=False,
                           falling=True),
    "desert": dict(dir="desert", env="desert", start=2, count=19, window=("V3", "V9"),
                   frac=0.12, width=520, height=600, weathers=[7], pads=True,
                   feet=2, edge=True, hot=True, fragile=True, slippery=True),
    "jungle": dict(dir="jungle", env="jungle", start=2, count=19,
                   window=("V3", "V10"), frac=0.08, width=500, height=640,
                   weathers=[1, 5], pads=True, feet=2, hidden=True, slippery=True,
                   fragile=True),
}


def tier_for(k, count):
    """0..4 difficulty tier across the new levels of a collection."""
    if count <= 1:
        return 2
    return min(4, int(round((k / (count - 1)) * 4)))


def moving_mod(rng, idx, tier):
    span = 70.0 + 22.0 * tier
    speed = 45.0 + 9.0 * tier
    return {"type": "moving", "speed": round(speed, 1),
            "end_x": round(span * (1 if idx % 2 == 0 else -1), 1),
            "end_y": 0.0, "pause": tier >= 2, "pause_time": 0.4}


def switching_mod(idx, tier):
    on = max(1.6, 3.2 - 0.35 * tier)
    off = 1.2 + 0.22 * tier
    return {"type": "switching", "on_time": round(on, 2), "off_time": round(off, 2),
            "phase_offset": round((idx * 1.13) % (on + off), 2)}


def slippery_mod(tier):
    return {"type": "slippery", "pressure_mult": round(1.8 + 0.28 * tier, 2),
            "slip_after": round(max(0.9, 2.2 - 0.28 * tier), 2)}


def hot_mod(tier):
    return {"type": "hot", "base_heat": round(1.0 + 0.35 * tier, 2),
            "ramp_per_second": round(0.8 + 0.2 * tier, 2),
            "max_extra": 6.0}


def fragile_mod(tier):
    return {"type": "fragile", "break_pressure": round(68.0 - 5.0 * tier, 1),
            "grace_time": round(max(0.18, 0.5 - 0.07 * tier), 2)}


def hidden_mod(tier):
    return {"type": "hidden", "reveal_radius": round(max(96.0, 176.0 - 16.0 * tier), 1)}


def falling_mod(tier):
    return {"type": "falling", "fall_delay": round(max(1.8, 3.2 - 0.28 * tier), 2)}


def gen_collection(cid, spec):
    window = spec["window"]
    count = spec["count"]
    grades = grade_ramp(window, spec["frac"], count)
    names = NAMES[cid]
    written = 0

    for k in range(count):
        tier = tier_for(k, count)
        palette = PALETTES[tier]
        n_moves = 7 + k % 5 + tier  # 7..15 moves, varying per level
        width = spec["width"] + (14.0 * (k % 3) - 14.0)
        top = -spec["height"] - 20.0 * (k % 4)
        lean = -40.0 + 26.0 * (k % 4)
        top_on_edge = bool(spec.get("edge")) and (k % 4 != 3)

        wall_poly = wall(width=width, top=top, lean=lean, top_edge=top_on_edge)
        # Leave headroom so the finish (a TOP hold, or the last reach below the
        # edge) always lands on the wall rather than floating above it.
        usable_height = abs(top) - 150.0
        dy_base = usable_height / (n_moves + 1)
        lateral_base = 52.0 + 14.0 * tier

        def mod_for(idx, hold_type, spec=spec, tier=tier, k=k):
            mods = []
            # Never modify foot-adjacent poor holds into unusable ones: only
            # hands take hazards, matching how the existing routes read.
            if hold_type in ("START",):
                return mods
            if spec.get("switching") and idx % 2 == 0:
                mods.append(switching_mod(idx, tier))
            if spec.get("moving") and idx % 3 == 1:
                mods.append(moving_mod(0, idx, tier))
            if spec.get("hidden") and idx % 3 == 0:
                mods.append(hidden_mod(tier))
            if spec.get("hot") and idx % 3 == 2:
                mods.append(hot_mod(tier))
            if spec.get("slippery") and idx % 3 == 1:
                mods.append(slippery_mod(tier))
            if spec.get("fragile") and idx % 4 == 2:
                mods.append(fragile_mod(tier))
            if spec.get("falling") and tier >= 1 and idx % 5 == 4:
                mods.append(falling_mod(tier))
            # Late levels stack a hazard on an already-hazardous hold.
            if tier >= 3 and idx % 6 == 3 and spec.get("fragile") and mods:
                mods.append(fragile_mod(tier))
            return mods

        moves = []
        for i in range(n_moves):
            htype = palette[(i + k) % len(palette)]
            if htype == "FOOT":
                htype = "JUG" if tier <= 1 else "CRIMP"
            dy = dy_base * (0.85 + 0.3 * ((i + k) % 3) / 2.0)
            lateral = lateral_base * (0.6 + 0.8 * ((i * 2 + k) % 3) / 2.0)
            moves.append((htype, dy, lateral))

        holds, last_x, last_y, _feet = build_holds(
            moves, width, foot_spacing=spec["feet"], mod_for=mod_for)

        weather = spec["weathers"][k % len(spec["weathers"])]
        intensity = round(0.65 + 0.1 * (k % 4), 2)
        crashpads = pads(width) if spec["pads"] else []

        level = make_level(
            name=names[k % len(names)] + ("" if k < len(names) else " %d" % (k + 1)),
            grade=grades[k],
            env=spec["env"],
            weather=weather,
            intensity=intensity,
            holds=holds,
            crashpads=crashpads,
            wall_poly=wall_poly,
            top_on_edge=top_on_edge,
            last_x=last_x,
            last_y=last_y,
        )

        out_dir = os.path.join(LEVELS_ROOT, spec["dir"])
        os.makedirs(out_dir, exist_ok=True)
        filename = "%s_%02d.json" % (_file_stem(cid, spec), spec["start"] + k)
        path = os.path.join(out_dir, filename)
        if os.path.exists(path) and not FORCE:
            print("skip existing %s" % path)
            continue
        with open(path, "w") as fh:
            json.dump(level, fh, indent="\t")
            fh.write("\n")
        written += 1
    return written


def _file_stem(cid, spec):
    """Prefix used by the existing files in each folder."""
    existing = sorted(
        f for f in os.listdir(os.path.join(LEVELS_ROOT, spec["dir"]))
        if f.endswith(".json")
    )
    if existing:
        m = re.match(r"^(.*)_(\d+)\.json$", existing[0])
        if m:
            return m.group(1)
    return spec["dir"]


FORCE = "--force" in sys.argv


def main():
    with open(COLLECTIONS_FILE) as fh:
        data = json.load(fh)

    total = 0
    for entry in data["collections"]:
        cid = entry["id"]
        if cid == "big-wall":
            print("%-16s target %2d — already complete" % (cid, entry["target_levels"]))
            continue
        spec = DESIGN.get(cid)
        if spec is None:
            print("!! no design for %s" % cid)
            continue
        n = gen_collection(cid, spec)
        total += n
        print("%-16s wrote %2d new routes" % (cid, n))
    print("total written: %d" % total)


if __name__ == "__main__":
    sys.exit(main())
