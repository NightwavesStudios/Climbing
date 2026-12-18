extends Node2D

# =============================================================================
#  ROPE SYSTEM
#  Top-rope: visual rope simulation + fall catch + belayer figure.
#  Designed for character.gd (com_velocity / com_position API).
# =============================================================================

@export var rope_color     := Color("#C8A06A")
@export var rope_thickness := 4.5

# -- Rope sim -----------------------------------------------------------------
const ROPE_SEGMENTS  = 28
const ROPE_STIFFNESS = 0.92
const ROPE_GRAVITY   = 60.0
const SEGMENT_DRAG   = 0.94

# -- Fall catch ---------------------------------------------------------------
@export var fall_trigger_velocity : float = 60.0    # catch sooner
@export var rope_stretch_distance : float = 60.0    # short sharp fall
@export var catch_decel_rate      : float = 18.0    # snap to stop quickly
@export var lower_speed           : float = 18.0    # very slow lower
@export var crashpad_offset       : float = 80.0    # px above ground_y considered "crashpad zone"

# -- Belayer anatomy (mirrors character.gd scale exactly) --------------------
#    character uses ARM_UPPER=50, ARM_LOWER=50, LEG_UPPER=45, LEG_LOWER=45
#    belayer is a bystander so slightly smaller feels right
const BODY_HEIGHT    = 44.0
const HEAD_RADIUS    = 14.0
const SHOULDER_OFF   = 12.0
const HIP_OFF        = 8.0
const HIP_DOWN       = 20.0
const ARM_UPPER      = 38.0
const ARM_LOWER      = 36.0
const LEG_UPPER      = 32.0
const LEG_LOWER      = 30.0
const HEAD_OFFSET_Y  = -20.0

# -- Outline (matches character.gd export values) ----------------------------
const OUTLINE_WIDTH  = 5.5
const OUTLINE_DARKEN = 0.25
const OUTLINE_ALPHA  = 1.0

# -- Colors (identical palette to character.gd) ------------------------------
const SKIN_COLOR    = Color("#C68642")
const SHIRT_COLOR   = Color("#8B3A3A")
const PANTS_COLOR   = Color("#1A1A2E")
const SHOE_COLOR    = Color("#d89418ff")
const HARNESS_COLOR = Color("#E8A020")

# -- Reactivity ---------------------------------------------------------------
const BREATH_SPEED         = 1.1
const SWAY_SPEED           = 0.4
const LEAN_ATTACK          = 7.0
const LEAN_DECAY           = 1.6
const CATCH_SHAKE_DECAY    = 5.0
const FACING_LERP_SPEED    = 4.0
const WEIGHT_SHIFT_SPEED   = 3.0
const HEAD_TRACK_SPEED     = 5.0
const ROPE_TENSION_SPEED   = 6.0
const ALERT_SPEED          = 4.5
const BRACE_FOOT_SPREAD    = 16.0
const HIGH_CLIMBER_LEAN    = 0.30

# -- Slack burst (belayer takes in rope rhythmically) ------------------------
const BURST_INTERVAL_MIN = 1.8
const BURST_INTERVAL_MAX = 3.8
const BURST_DURATION     = 0.35
const BURST_MAGNITUDE    = 14.0
const ARM_RETURN_SPEED   = 3.5

signal player_caught

# =============================================================================
#  STATE
# =============================================================================

enum CatchState { IDLE, FALLING, STRETCHING, HELD }
var catch_state   : CatchState = CatchState.IDLE
var fall_origin_y : float = 0.0
var fall_vel      : float = 0.0
var held_y        : float = 0.0
var _is_lowering  : bool  = false

# -- Reactive animation scalars -----------------------------------------------
var _rope_tension       : float = 0.0
var _alert_level        : float = 0.0
var _anticipation       : float = 0.0
var _weight_shift       : float = 0.0
var _foot_brace_lerp    : float = 0.0
var _guide_elbow_raise  : float = 0.0
var _brake_tension_pull : float = 0.0
var _climber_height_t   : float = 0.0
var _head_look_angle    : float = 0.0
var _last_climber_vel_y : float = 0.0

# -- Base animation phases ----------------------------------------------------
var anim_breath      : float = 0.0
var anim_sway        : float = 0.0
var anim_lean        : float = 0.0
var anim_catch_shake : float = 0.0
var anim_shake_dir   : float = 1.0
var anim_guide_pull  : float = 0.0
var anim_head_tilt   : float = 0.0

var burst_timer    : float = 0.0
var burst_active   : bool  = false
var burst_intensity: float = 1.0
var burst_cooldown : float = 1.5

var facing        : float = 1.0
var facing_target : float = 1.0

# -- Computed world-space joint positions (set by _update_pose each frame) ----
var _b_root            : Vector2
var _b_neck            : Vector2
var _b_hips            : Vector2
var _b_near_sh         : Vector2
var _b_far_sh          : Vector2
var _b_near_hip        : Vector2
var _b_far_hip         : Vector2
var _b_guide_elbow     : Vector2
var _b_guide_hand      : Vector2
var _b_brake_elbow     : Vector2
var _b_brake_hand      : Vector2
var _b_near_knee       : Vector2
var _b_near_foot       : Vector2
var _b_far_knee        : Vector2
var _b_far_foot        : Vector2
var _b_head_center     : Vector2

# -- Old names kept for rope physics compatibility ----------------------------
var b_guide_hand_joint : Vector2
var b_guide_hand       : Vector2
var b_brake_hand_joint : Vector2
var b_brake_hand       : Vector2
var b_near_foot_joint  : Vector2
var b_near_foot        : Vector2
var b_far_foot_joint   : Vector2
var b_far_foot         : Vector2

# -- Scene refs ---------------------------------------------------------------
var belayer_position : Vector2
var anchor_position  : Vector2
var rope_points      : Array[Vector2] = []
var rope_velocities  : Array[Vector2] = []
var player           : Node2D = null
var is_setup         : bool   = false
var rope_line        : Line2D = null
var rope_lower       : Line2D = null

# ── Fall tracking ──────────────────────────────────────────────
var _fall_recorded: bool = false  # Prevents double-counting a single fall

# =============================================================================
#  INIT
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func _update_pose() -> void:
	pass
