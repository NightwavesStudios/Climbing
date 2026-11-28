#!/usr/bin/env python3
"""Bring the hand-authored legacy routes in line with their collection's
declared design (grade window, allowed weather, and a reachable finish).

Only files that actually violate a rule are rewritten. Idempotent: running it
twice changes nothing. Prints every change so the diff can be reviewed.

Run from the project root:  python3 tools/repair_existing_content.py
"""

import json
import os
import re

LEVELS_ROOT = "data/levels"
COLLECTIONS_FILE = "data/collections.json"

WEATHER_INDEX = {
    "rain": 1, "dark": 2, "snow": 3, "lightning": 4,
    "fog": 5, "hail": 6, "sandstorm": 7,
}
WEATHER_NAME = {v: k for k, v in WEATHER_INDEX.items()}
WEATHER_NAME[0] = ""


# ── Grade helpers ───────────────────────────────────────────────────────────
def v_value(grade):
    body = grade[1:].upper()
    if body == "B":
        return 0
    if body.isdigit():
        return int(body) + 1
    return None


def v_name(value):
    return "VB" if value == 0 else "V%d" % (value - 1)


def yds_value(grade):
    if not grade.startswith("5."):
        return None
    minor = grade[2:]
    digits = ""
    for ch in minor:
        if ch.isdigit():
            digits += ch
        else:
            break
    if not digits:
        return None
    return int(digits) + (100 if len(digits) > 1 else 0)


def yds_name(value):
    if value >= 100:
        return "5.%d" % (value - 100)
    return "5.%d" % value


def clamp_grade(grade, window):
    v = v_value(grade)
    if v is not None:
        lo = v_value(window["v"][0])
        hi = v_value(window["v"][1])
        if lo is None or hi is None:
            return grade
        return v_name(max(lo, min(hi, v)))
    y = yds_value(grade)
    if y is not None and "yds" in window:
        lo = yds_value(window["yds"][0])
        hi = yds_value(window["yds"][1])
        if lo is None or hi is None:
            return grade
        return yds_name(max(lo, min(hi, y)))
    return grade


# ── Repairs ─────────────────────────────────────────────────────────────────
def repair(path, spec, changes):
    with open(path) as fh:
        level = json.load(fh)

    changed = False

    # 1. Grade inside the declared window.
    window = spec.get("grade_range", {})
    grade = level.get("grade", "")
    if grade and window:
        fixed = clamp_grade(grade, window)
        if fixed != grade:
            changes.append("%s: grade %s -> %s" % (os.path.basename(path), grade, fixed))
            level["grade"] = fixed
            changed = True

    # 2. Weather must be one the collection advertises.
    mechanics = set(spec.get("mechanics", []))
    weather = int(level.get("weather", 0))
    if weather != 0:
        name = WEATHER_NAME.get(weather, "")
        if name and name not in mechanics:
            allowed = [m for m in spec.get("mechanics", []) if m in WEATHER_INDEX]
            if allowed:
                new_weather = WEATHER_INDEX[allowed[0]]
                changes.append("%s: weather %s -> %s" % (
                    os.path.basename(path), name, WEATHER_NAME[new_weather]))
                level["weather"] = new_weather
                changed = True

    holds = level.get("holds", [])
    has_start = any(h.get("type") == "START" or h.get("custom_spawn")
                    for h in holds if isinstance(h, dict))

    # 3. A declared spawn point.
    if not has_start:
        lowest = max(holds, key=lambda h: h.get("y", 0)) if holds else {"x": 0.0, "y": 0.0}
        spawn = {"type": "START", "x": float(lowest.get("x", 0.0)),
                 "y": float(lowest.get("y", 0.0))}
        holds.insert(0, spawn)
        changes.append("%s: added START at (%s, %s)" % (
            os.path.basename(path), spawn["x"], spawn["y"]))
        changed = True

    # 4. A reachable finish: either the wall's top edge or a TOP hold.
    wall = level.get("wall_polygon", {}) or {}
    top_edges = wall.get("top_edge_indices", []) or []
    has_top = any(h.get("type") == "TOP" for h in holds if isinstance(h, dict))
    if not has_top and not top_edges:
        if len(wall.get("points", [])) >= 3:
            # Prefer topping out on the rock's edge: it matches how these
            # collections describe their finishes and needs no fake hold.
            wall["top_edge_indices"] = [0]
            level["wall_polygon"] = wall
            changes.append("%s: topped out on wall edge [0]" % os.path.basename(path))
            changed = True
        else:
            highest = min(holds, key=lambda h: h.get("y", 0))
            top = {"type": "TOP", "x": float(highest.get("x", 0.0)),
                   "y": float(highest.get("y", 0)) - 104.0}
            holds.append(top)
            changes.append("%s: added TOP at (%s, %s)" % (
                os.path.basename(path), top["x"], top["y"]))
            changed = True

    if changed:
        level["holds"] = holds
        with open(path, "w") as fh:
            json.dump(level, fh, indent="\t", sort_keys=True)
            fh.write("\n")
    return changed


def main():
    with open(COLLECTIONS_FILE) as fh:
        data = json.load(fh)

    changes = []
    updated = 0
    for spec in data["collections"]:
        directory = os.path.join(LEVELS_ROOT, spec["level_dir"])
        if not os.path.isdir(directory):
            continue
        for name in sorted(os.listdir(directory)):
            if not name.endswith(".json"):
                continue
            if repair(os.path.join(directory, name), spec, changes):
                updated += 1

    for line in changes:
        print("  " + line)
    print("files updated: %d (%d changes)" % (updated, len(changes)))


if __name__ == "__main__":
    main()
