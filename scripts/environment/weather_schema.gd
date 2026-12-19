extends RefCounted
## Single source of truth for weather indices and display names.
##
## The numeric order matches WeatherModifier.WeatherType in weather_base.gd and
## is stored in level JSON. Keep every other weather list (editor picker, level
## select tags, content validator) derived from this file.

const NONE := 0
const RAIN := 1
const FOG := 2
const SANDSTORM := 3
const SNOW := 4
const HAIL := 5
const LIGHTNING := 6
const WIND := 7

## Highest index routes may use in Phase 1. Wind (7) stays reserved in code.
const MAX_ACTIVE_INDEX := 6

## Display names for level select tags. Index 0 stays empty so no tag is shown.
const DISPLAY_NAMES := {
	0: "",
	1: "Rain",
	2: "Fog",
	3: "Sandstorm",
	4: "Snow",
	5: "Hail",
	6: "Lightning",
	7: "Wind",
}

## Picker entries for the level editor (index 0..6 only).
const EDITOR_NAMES := ["None", "Rain", "Fog", "Sandstorm", "Snow", "Hail", "Lightning"]

## Lowercase names the content validator checks against collection mechanics.
const COVERAGE_NAMES := {
	0: "",
	1: "rain",
	2: "fog",
	3: "sandstorm",
	4: "snow",
	5: "hail",
	6: "lightning",
	7: "wind",
}

static func display_name(index: int) -> String:
	return String(DISPLAY_NAMES.get(index, ""))
