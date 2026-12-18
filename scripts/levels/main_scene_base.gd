extends Node2D
## Main game scene with dynamic wall integration and climbing disciplines

@export var default_level_path: String = "res://data/levels/tutorial/tutorial_01.json"
signal ready_to_show
var camera_owned_by_main: bool = false
var _loading_complete := false
var _preview_complete: bool = false
@onready var level_loader: LevelLoader = $LevelLoader
@onready var player: CharacterBody2D = $Character
@onready var camera: Camera2D = $Camera2D
@onready var pause_menu: CanvasLayer = $PauseMenu
@onready var instructions: CanvasLayer = $Instructions
@onready var instructions_root: Panel = $Instructions/Card
@onready var popup_sprite: Sprite2D = $Instructions/Sprite2D
@onready var restart_hint: CanvasLayer = $RestartHint
@onready var restart_hint_panel: Control = $RestartHint/Panel

const PLANNING_PHASE_SCENE := preload("res://scenes/ui/planning_phase.tscn")
var planning_phase: PlanningPhase = null

var _current_level_path: String = ""
var dynamic_wall: Node2D = null

var rope_system: Node2D = null
var weekly_timer: CanvasLayer = null
var current_discipline: int = 0

var level_complete_overlay: CanvasLayer = null

var _popup_manager: PopupManager = null
var _tutorial_guide: TutorialGuide = null
var _zoom_tutorial_guide: ZoomTutorialGuide = null
## Set once the zoom tutorial has been completed so it never re-triggers.
var _zoom_tutorial_done: bool = false

# =============================================================================
#  ROPE RESTART HINT — "Press R to restart" while hanging on the rope
# =============================================================================

var _restart_hint := RestartHintController.new()

# =============================================================================
#  ROUTE PREVIEW CAMERA
# =============================================================================

enum CameraMode { FOLLOW_PLAYER, ROUTE_PREVIEW }

var _cam_mode: CameraMode = CameraMode.FOLLOW_PLAYER

## Whether the planning phase is active (route zoomed out, climber locked).
var _planning_active: bool = false
var _preview_tween: Tween = null
var _return_tween: Tween  = null
var _preview_zoom_normal := Vector2(1.0, 1.0)

## Whether Camera2D position_smoothing was enabled before preview — restored on finish.
var _smoothing_was_enabled: bool = false

const PREVIEW_ZOOM_MIN      := 0.22
const PREVIEW_ZOOM_MAX      := 0.55

## Auto-preview timings — starts zoomed out, holds, then zooms back in
const PREVIEW_HOLD_TIME     := 0.1    # seconds to linger at the overview

const PREVIEW_RETURN_TIME   := 3    # seconds to pan+zoom back to player
const PREVIEW_ZOOM_TIME     := 2.5    # seconds for the initial zoom-out

## Tab-toggle timings — slower and more deliberate
const TAB_ZOOM_OUT_TIME     := 2.5
const TAB_ZOOM_IN_TIME      := 2.5
