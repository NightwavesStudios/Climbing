class_name EnvironmentPalette
extends RefCounted
## One source of truth for the colours each environment is drawn with.
##
## Both the collection picker and the level-select route diagram read from here,
## so a biome looks the same everywhere instead of drifting per screen.

const PALETTES := {
	"gym":              { "wall": Color(0.68, 0.60, 0.50), "sky": Color(0.30, 0.28, 0.26), "edge": Color(0.82, 0.75, 0.62), "ground": Color(0.20, 0.18, 0.16) },
	"outdoor":          { "wall": Color(0.52, 0.48, 0.42), "sky": Color(0.22, 0.34, 0.50), "edge": Color(0.65, 0.60, 0.52), "ground": Color(0.18, 0.22, 0.16) },
	"granite":          { "wall": Color(0.58, 0.56, 0.56), "sky": Color(0.26, 0.32, 0.44), "edge": Color(0.70, 0.68, 0.68), "ground": Color(0.16, 0.18, 0.20) },
	"sandstone":        { "wall": Color(0.78, 0.60, 0.40), "sky": Color(0.44, 0.30, 0.18), "edge": Color(0.86, 0.68, 0.48), "ground": Color(0.28, 0.20, 0.12) },
	"limestone":        { "wall": Color(0.80, 0.78, 0.70), "sky": Color(0.28, 0.36, 0.46), "edge": Color(0.86, 0.84, 0.76), "ground": Color(0.18, 0.20, 0.18) },
	"cave":             { "wall": Color(0.24, 0.22, 0.26), "sky": Color(0.08, 0.07, 0.10), "edge": Color(0.36, 0.32, 0.40), "ground": Color(0.10, 0.08, 0.12) },
	"ice":              { "wall": Color(0.68, 0.84, 0.94), "sky": Color(0.18, 0.28, 0.46), "edge": Color(0.80, 0.92, 1.00), "ground": Color(0.20, 0.26, 0.36) },
	"wood gym":         { "wall": Color(0.55, 0.41, 0.27), "sky": Color(0.30, 0.26, 0.24), "edge": Color(0.68, 0.52, 0.34), "ground": Color(0.18, 0.14, 0.10) },
	"mountaineering":   { "wall": Color(0.58, 0.60, 0.66), "sky": Color(0.42, 0.56, 0.74), "edge": Color(0.72, 0.76, 0.82), "ground": Color(0.24, 0.28, 0.32) },
	"desert":           { "wall": Color(0.86, 0.68, 0.44), "sky": Color(0.94, 0.80, 0.56), "edge": Color(0.92, 0.76, 0.52), "ground": Color(0.44, 0.32, 0.18) },
	"jungle":           { "wall": Color(0.34, 0.42, 0.30), "sky": Color(0.20, 0.34, 0.24), "edge": Color(0.46, 0.56, 0.40), "ground": Color(0.14, 0.20, 0.14) },
	"deep water solo":  { "wall": Color(0.58, 0.56, 0.56), "sky": Color(0.18, 0.42, 0.72), "edge": Color(0.70, 0.68, 0.68), "ground": Color(0.10, 0.26, 0.44) },
	"big wall":         { "wall": Color(0.48, 0.46, 0.44), "sky": Color(0.24, 0.30, 0.42), "edge": Color(0.64, 0.62, 0.60), "ground": Color(0.16, 0.18, 0.22) },
}


static func get_palette(environment: String) -> Dictionary:
	return PALETTES.get(environment.to_lower(), PALETTES["gym"])


## The highlight colour a collection uses for its card and route line.
static func accent(environment: String) -> Color:
	return get_palette(environment)["edge"]
