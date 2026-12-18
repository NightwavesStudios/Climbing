extends Control

@onready var collection_title: Label = $CollectionTitle
@onready var btn_back: Button        = $BtnBack
@onready var btn_prev: Button        = $BtnPrev
@onready var btn_next: Button        = $BtnNext
@onready var page_label: Label       = $PageLabel
@onready var page_container: Control = $PageContainer
const LOCK_SIZE := 96
var _levels: Array = []
var _current_index: int = 0
var _tween: Tween = null
var _transitioning: bool = false

const WEATHER_NAMES = { 0: "", 1: "Rain", 2: "Night", 3: "Snow", 4: "Lightning", 5: "Fog", 6: "Hail", 7: "Sandstorm", 8: "Wind" }

const HOLD_SCENE_MAP = {
	"JUG":    "res://scenes/holds/jug.tscn",
	"CRIMP":  "res://scenes/holds/crimp.tscn",
	"SLOPER": "res://scenes/holds/sloper.tscn",
	"POCKET": "res://scenes/holds/pocket.tscn",
	"FOOT":   "res://scenes/holds/foothold.tscn",
	"START":  "res://scenes/holds/start.tscn",
	"TOP":    "res://scenes/holds/top_out.tscn",
}

const CRASHPAD_SCENE = "res://scenes/props/crashpad.tscn"

## Route previews render into a fixed-size SubViewport. It only has to cover
## ~560 px on screen, so a 640x427 target stays sharp at half the pixels of the
## old 900x600 target.
const PREVIEW_VP_SIZE := Vector2i(640, 427)

## Weather is the only animated part of a preview; repainting at 30 Hz instead
## of every frame halves the menu's render cost with no visible difference.
const PREVIEW_UPDATE_HZ := 30.0

## level_path -> { "mtime": int, "data": Dictionary }
## Flipping back to a route should not re-read and re-parse its file; the mtime
## check keeps the cache honest when a route is edited.
static var _json_cache: Dictionary = {}

