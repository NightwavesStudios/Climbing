#!/usr/bin/env python3
"""Draw one icon per collection.

Every collection gets the same sheet: a rounded panel, a wall silhouette, a
dotted route line and three holds, tinted with that environment's palette. The
artwork is generated so the whole row is consistent — the previous scene reused
a single hand-authored button, which made every collection show the gym icon.

Colours mirror scripts/ui/environment_palette.gd.

Run from the project root:  python3 tools/generate_collection_icons.py
"""

import json
import os

OUT_DIR = "assets/images/collections"
SIZE = 128

PALETTES = {
    "gym":            ("#ad9a80", "#d1bf9e"),
    "outdoor":        ("#857a6b", "#a69a85"),
    "granite":        ("#949090", "#b3adad"),
    "sandstone":      ("#c79966", "#dbad7a"),
    "limestone":      ("#ccc7b3", "#dbd6c2"),
    "cave":           ("#3d3842", "#5c5266"),
    "ice":            ("#add6f0", "#cceaff"),
    "wood gym":       ("#8c6845", "#ad8457"),
    "mountaineering": ("#949aa8", "#b8c0d1"),
    "desert":         ("#dbad70", "#ebc285"),
    "jungle":         ("#576b4d", "#758f66"),
    "deep water solo": ("#949090", "#b3adad"),
    "big wall":       ("#7a7570", "#a3a09b"),
}

TEMPLATE = """<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">
  <rect x="1" y="1" width="{inner}" height="{inner}" rx="16" ry="16" fill="#111114" stroke="{edge}" stroke-opacity="0.45" stroke-width="2"/>
  <path d="M18 108 L18 44 L44 30 L74 42 L110 24 L110 108 Z" fill="{wall}" fill-opacity="0.28"/>
  <path d="M18 108 L18 44 L44 30 L74 42 L110 24 L110 108" fill="none" stroke="{wall}" stroke-opacity="0.55" stroke-width="2" stroke-linejoin="round"/>
  <path d="M30 96 L46 76 L64 82 L82 58 L98 46" fill="none" stroke="{edge}" stroke-opacity="0.85" stroke-width="2.5"
        stroke-linecap="round" stroke-dasharray="1 7"/>
  <circle cx="46" cy="76" r="4.5" fill="{edge}"/>
  <circle cx="64" cy="82" r="4.5" fill="{edge}"/>
  <circle cx="82" cy="58" r="4.5" fill="{edge}"/>
  <circle cx="30" cy="96" r="5.5" fill="{edge}"/>
  <circle cx="98" cy="46" r="5.5" fill="none" stroke="{edge}" stroke-width="3"/>
</svg>
"""


def main() -> int:
    os.makedirs(OUT_DIR, exist_ok=True)
    data = json.load(open("data/collections.json"))
    written = 0
    for collection in data["collections"]:
        cid = collection["id"]
        env = collection.get("environment", "gym").lower()
        wall, edge = PALETTES.get(env, PALETTES["gym"])
        svg = TEMPLATE.format(size=SIZE, inner=SIZE - 2, wall=wall, edge=edge)
        path = os.path.join(OUT_DIR, cid + ".svg")
        with open(path, "w") as handle:
            handle.write(svg)
        written += 1
        print("wrote %s (%s)" % (path, env))
    print("total: %d icons" % written)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
