extends Node2D

# ═══════════════════════════════════════════════════════════════════════════
#  LEVEL EDITOR  —  redesigned UI/UX
#  Layout:
#    TOP BAR     (42px)  — name · grade · discipline · actions
#    LEFT PANEL  (72px wide) — hold type palette
#    CANVAS      — the climbing wall
#    PROPERTIES  (floating, contextual) — appears on right-click of a hold
#
#  FIXES:
#    1. Falling holds — modifiers are now instantiated + attached to hold
#       nodes at placement time AND after paste/undo.  The FallingHold
#       modifier component is looked up via HoldModifierRegistry and, if
#       the registry isn't present, a built-in fallback is used.
#    2. Rope / Belayer — belayer anchor now draws a visible rope line from
#       the anchor down to the player during test mode.  A RopeVisual node
#       is created and updated every frame.
#    3. Modified-hold outline — instead of a floating diamond glyph drawn
#       in _draw() (which is in world-space and never matched the hold),
#       a coloured outline is applied directly to the hold's Sprite2D child
#       using a per-hold CanvasItem material with a simple outline shader.
#       Falls back to a modulate tint if no Sprite2D is found.
#    4. Wall-type filtering — hold palette buttons are shown/hidden based on
#       the current environment. Holds with wall_types:[] are universal;
#       holds with specific wall_types (e.g. WINDOW = ["building"]) only
#       appear on matching environments. Placement is also guarded.
# ═══════════════════════════════════════════════════════════════════════════

var camera: Camera2D
var holds_container: Node2D
var preview_container: Node2D
var crashpads_container: Node2D
var wall: Node2D

var ui_layer: CanvasLayer

# Top bar widgets
var climb_name_input: LineEdit
var grade_dropdown: OptionButton
var discipline_dropdown: OptionButton
var info_label: Label
var hint_label: Label

# Left palette
var palette_panel: PanelContainer
var palette_list: VBoxContainer
var palette_buttons: Dictionary = {}   # type_key → Button
var palette_group_labels: Dictionary = {}   # group title → Label
var palette_group_types: Dictionary = {}    # group title → Array[type_key]

# Contextual properties panel
var props_panel: PanelContainer = null
var props_hold: Node2D = null
var _props_mod_list: VBoxContainer = null

# Discipline extras
var belayer_placement_button: Button
var placing_belayer: bool = false
var belayer_marker: Node2D = null

var crashpad_button: Button

# Weather
var weather_dropdown: OptionButton
var environment_dropdown_ref: OptionButton
var weather_intensity_slider: HSlider
var weather_intensity_label: Label
var time_of_day_dropdown: OptionButton
var drawer_panel: PanelContainer
var drawer_container: MarginContainer
var fold_button: Button
var ui_panel_collapsed: bool = true

# Top‑bar file‑operation UI (set in _build_top_bar)
var _file_label: Label
var _btn_new: Button
var _btn_open: Button
var _btn_save: Button

# State
var selected_hold_type: String = ""
var preview_hold: Node2D = null
var dragging_hold: Node2D = null
var drag_offset: Vector2 = Vector2.ZERO
var drag_start_position: Vector2 = Vector2.ZERO

var placing_crashpad: bool = false
var preview_crashpad: Node2D = null
var dragging_crashpad: Node2D = null
var crashpad_drag_start_position: Vector2 = Vector2.ZERO

var is_testing: bool = false
var preview_player_ref: Node2D = null

# FIX 2: rope visual node shown during test mode
var _rope_visual: Line2D = null

var custom_spawn_hold: Node2D = null
var climb_name: String = ""
var climb_grade: String = "VB"
var current_discipline: String = "bouldering"
var belayer_position: Vector2 = Vector2.ZERO
var current_weather: int = 0
var current_weather_intensity: float = 1.0
var current_time_of_day: int = -1  # -1=random, 0=day, 1=dusk, 2=night
const TIME_OF_DAY_NAMES := ["Random", "Day", "Dusk", "Night"]

# FIX 4: track current environment for hold palette filtering
var current_environment: String = "gym"

var grid_enabled: bool = true
var grid_size: float = 32.0
var grid_button: Button = null
var undo_stack: Array = []

# ── File persistence ──────────────────────────────────────────────────────────
var current_file_path: String = ""       # "user://levels/<name>.climb"
var current_file_name: String = ""       # display name (without path)
var is_dirty: bool = false               # true when unsaved changes exist
var _suppress_dirty: bool = false        # prevent re‑entrant dirty signals

var _hold_modifiers: Dictionary = {}

# ── Moving-hold modifier point placement state ──────────────────────────────
var _place_move_hold: Node2D = null   # hold whose point is being set
var _place_move_idx: int = -1         # index of the modifier in _hold_modifiers[hold]
var _place_move_key: String = ""      # "start" or "end" while waiting for a world click

# ── Constants ──────────────────────────────────────────────────────────────
const WeatherSchema = preload("res://scripts/environment/weather_schema.gd")
# Indices follow WeatherModifier.WeatherType. Wind (7) is enabled in Phase 2.
const WEATHER_NAMES := WeatherSchema.EDITOR_NAMES
const V_GRADES: Array[String] = ["VB","V0","V1","V2","V3","V4","V5","V6","V7","V8","V9","V10","V11","V12"]
const YDS_GRADES: Array[String] = ["5.5","5.6","5.7","5.8","5.9","5.10a","5.10b","5.10c","5.10d",
					"5.11a","5.11b","5.11c","5.11d","5.12a","5.12b","5.12c","5.12d","5.13a","5.13b"]
var HOLD_TYPES  = ["START","TOP","JUG","CRIMP","SLOPER","POCKET","FOOT","UNDERCLING","WINDOW","LEDGE"]
var HOLD_SCENES = {
	"START":  "res://scenes/holds/start.tscn",
	"TOP":    "res://scenes/holds/top_out.tscn",
	"JUG":    "res://scenes/holds/jug.tscn",
	"CRIMP":  "res://scenes/holds/crimp.tscn",
	"SLOPER": "res://scenes/holds/sloper.tscn",
	"POCKET": "res://scenes/holds/pocket.tscn",
	"FOOT":   "res://scenes/holds/foothold.tscn",
	"UNDERCLING": "res://scenes/holds/undercling.tscn",
	"WINDOW": "res://scenes/holds/window.tscn",
	"LEDGE":  "res://scenes/holds/ledge.tscn",
}
const CRASHPAD_SCENE = "res://scenes/props/crashpad.tscn"
const MAX_START_HOLDS := 2
const MAX_TOP_HOLDS   := 1
const MIN_HOLD_DISTANCE := 40.0
const MAX_REACH_DISTANCE := 250.0
const ZOOM_SPEED := 0.15
const TRACKPAD_ZOOM_SPEED := 0.2
const PAN_SPEED := 1000.0
const MIN_ZOOM := 0.2
const MAX_ZOOM := 3.0
const CANVAS_MIN_X = -1500.0
const CANVAS_MAX_X =  2500.0
const CANVAS_MIN_Y = -3000.0
const CANVAS_MAX_Y =  2000.0
const WALL_PADDING_SIDES  = 100.0
const WALL_PADDING_TOP    = 100.0
const WALL_PADDING_BOTTOM = 150.0

# UI geometry
const TOP_BAR_H   := 52.0
const LEFT_PAL_W  := 164.0
const DRAWER_H    := 260.0
const WEEKLY_LEVELS_DIR := "res://data/levels/weekly/"
const LEVELS_ROOT := "res://data/levels/"
const COLLECTIONS_PATH := "res://data/collections.json"

# Colours — the same tokens as assets/themes/ui_theme.tres, so the editor
# reads as part of the game instead of a separate tool.
const C_BG        := Color(0.055, 0.055, 0.075)
const C_SURFACE   := Color(0.11, 0.11, 0.13)
const C_BORDER    := Color(1.0, 1.0, 1.0, 0.12)
const C_TEXT      := Color(0.92, 0.92, 0.94)
const C_MUTED     := Color(0.92, 0.92, 0.94, 0.55)

# Type scale — the same steps the game's theme uses.
const FS_MICRO   := 11   # MicroLabel: captions, meta, status strip
const FS_SMALL   := 14   # CaptionLabel: controls, rows, body copy
const FS_TITLE   := 18   # SubheadingLabel: dialog titles

# Shape — shared radii for cards, controls and inputs.
const R_PANEL  := 12
const R_CARD   := 8
const R_INPUT  := 6
const C_ACCENT    := Color(0.90, 0.72, 0.35)     # soft gold (matches new UI style)
const C_WARN      := Color(1.00, 0.42, 0.21)     # orange
const C_SUCCESS   := Color(0.27, 0.85, 0.50)     # green
const C_MODIFIER  := Color(0.62, 0.52, 0.88)     # soft violet
const CRASHPAD_COLOR := Color(0.45, 0.72, 0.95)  # padded blue

# FIX 3: outline shader source — draws a 1-pixel coloured border around
# the opaque region of the hold sprite by sampling 8 neighbours.
const OUTLINE_SHADER_SRC := """
shader_type canvas_item;
uniform vec4 outline_color : source_color = vec4(0.6, 0.35, 1.0, 1.0);
uniform float outline_width : hint_range(0.5, 8.0) = 2.0;

void fragment() {
	vec4 col = texture(TEXTURE, UV);
	if (col.a > 0.1) {
		COLOR = col;
	} else {
		vec2 px = outline_width / vec2(textureSize(TEXTURE, 0));
		float nb =
			texture(TEXTURE, UV + vec2( px.x,  0.0  )).a +
			texture(TEXTURE, UV + vec2(-px.x,  0.0  )).a +
			texture(TEXTURE, UV + vec2( 0.0,   px.y )).a +
			texture(TEXTURE, UV + vec2( 0.0,  -px.y )).a +
			texture(TEXTURE, UV + vec2( px.x,  px.y )).a +
			texture(TEXTURE, UV + vec2(-px.x,  px.y )).a +
			texture(TEXTURE, UV + vec2( px.x, -px.y )).a +
			texture(TEXTURE, UV + vec2(-px.x, -px.y )).a;
		if (nb > 0.0) {
			COLOR = outline_color;
		} else {
			COLOR = col;
		}
	}
}
"""

# Hold type accent colours — muted to fit the chalk-board aesthetic
# (less rainbow, more cohesive). Only used as thin accent stripes on
# the palette buttons; the buttons themselves stay near-white.
var HOLD_COLORS := {
	"START":  Color(0.40, 0.72, 0.50),   # muted green
	"TOP":    Color(0.48, 0.62, 0.92),   # muted blue
	"JUG":    Color(0.78, 0.78, 0.82),   # neutral
	"CRIMP":  Color(0.92, 0.58, 0.38),   # muted orange
	"SLOPER": Color(0.86, 0.66, 0.34),   # muted amber
	"POCKET": Color(0.70, 0.58, 0.92),   # muted purple
	"FOOT":   Color(0.48, 0.74, 0.64),   # muted teal
	"UNDERCLING": Color(0.86, 0.56, 0.60), # muted rose
	"WINDOW": Color(0.50, 0.74, 0.86),   # muted cyan
	"LEDGE":  Color(0.76, 0.62, 0.44),   # muted tan
}

# Short descriptions shown as tooltips on the palette buttons.
var HOLD_TOOLTIPS := {
	"START":  "Start hold — the route must begin here. Max 2.",
	"TOP":    "Top hold — the finish of the route.",
	"JUG":    "Easiest grip, any 2 limbs can hold it.",
	"CRIMP":  "Small edge — fingertips only, but strong.",
	"SLOPER": "Open rounded hold — needs a good hand position.",
	"POCKET": "A pocket for one or two fingers.",
	"FOOT":   "Foothold — feet only, can't be gripped.",
	"UNDERCLING": "Grip from below, palms up.",
	"WINDOW": "Hole through the wall (building walls).",
	"LEDGE":  "Wide shelf — easy to stand on.",
}

var loaded_scenes: Dictionary = {}
var crashpad_scene: PackedScene = null

@export_group("Audio")
@export var enable_editor_sounds: bool = true
@export var master_volume_db: float = -6.0

const CLICK_SOUND = preload("res://assets/audio/sfx/button-clicked.wav")
var _audio_player: AudioStreamPlayer

# FIX 3: cached outline shader so we compile it once
var _outline_shader: Shader = null


# ═══════════════════════════════════════════════════════════════════════════
#  READY
# ═══════════════════════════════════════════════════════════════════════════

# --- Forward declarations for methods defined in the child layer ---
func _build_top_bar():
	pass
func _draw():
	pass
