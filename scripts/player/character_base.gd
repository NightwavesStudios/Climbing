extends CharacterBody2D

# =============================================================================
#  CLIMBER
# =============================================================================

@onready var main_scene: Node  = get_tree().current_scene
@onready var cam: Camera2D     = $"../Camera2D"

var camera_owned_by_main: bool = false

@onready var _lh_node:  Node2D = $LeftHand
@onready var _rh_node:  Node2D = $RightHand
@onready var _lf_node:  Node2D = $LeftFoot
@onready var _rf_node:  Node2D = $RightFoot
@onready var _lh_joint: Node2D = $LeftHandJoint
@onready var _rh_joint: Node2D = $RightHandJoint
@onready var _lf_joint: Node2D = $LeftFootJoint
@onready var _rf_joint: Node2D = $RightFootJoint
@onready var _lh_area:  Area2D = $LeftHand/Area2D
@onready var _rh_area:  Area2D = $RightHand/Area2D
@onready var _lf_area:  Area2D = $LeftFoot/Area2D
@onready var _rf_area:  Area2D = $RightFoot/Area2D
@onready var _heartbeat_audio: AudioStreamPlayer = $HeartbeatAudio
var _heartbeat_fade: Tween = null

@export var debug:         bool  = false
@export var aesthetic:     bool  = true
@export var show_load_hud: bool  = true
@export var GRAB_RADIUS:   float = 35.0

# -- Heartbeat (tiredness audio) ---------------------------------------------
@export_group("Heartbeat")
## Tiredness (0..1) at which the heartbeat starts playing.
@export_range(0.0, 1.0, 0.01) var heartbeat_onset_t: float = 0.08
## Loudness (dB) of the heartbeat at onset tiredness.
@export_range(-60.0, 0.0, 0.5) var heartbeat_min_db: float = -10.0
## Loudness (dB) of the heartbeat at full exhaustion (tiredness = 1).
@export_range(-60.0, 0.0, 0.5) var heartbeat_max_db: float = -2.0
@export_group("")

# =============================================================================
#  OUTLINE EXPORTS
# =============================================================================
@export_group("Outline")
@export var figure_outline_enabled: bool = true
@export var figure_outline_width: float = 5.5
@export_range(0.0, 1.0, 0.01) var figure_outline_alpha: float = 1
@export_range(0.0, 1.0, 0.01) var figure_outline_darken: float = 0.25
@export_group("")

enum GripState    { RELAXED, ENGAGED, PUMPED, FAIL }
enum FailureStage { NONE, SLIP, STRUGGLE, FALLING }

const CAM_LERP = 0.05

# -- Anatomy ------------------------------------------------------------------
const ARM_UPPER_LENGTH  = 50.0
const ARM_LOWER_LENGTH  = 50.0
const LEG_UPPER_LENGTH  = 45.0
const LEG_LOWER_LENGTH  = 45.0
const SHOULDER_OFFSET   = 0.0
const HIP_OFFSET        = 0.0
const HIP_DOWN          = 20.0
const HEAD_OFFSET       = -20.0
const COM_OFFSET_Y      = 15.0

# -- Physics ------------------------------------------------------------------
const GRAVITY                   = 2200.0
const BODY_DRAG                 = 0.96
const LIMB_DRAG                 = 0.94
const BODY_PULL_STRENGTH        = 0.55
const JOINT_STIFFNESS           = 0.92
const LIMB_STIFFNESS            = 0.92
const MAX_JOINT_STRETCH         = 1.0
const MAX_LIMB_STRETCH          = 1.0
const MAX_LEG_TOTAL_STRETCH     = 1.0
const LEG_FORCE_RELEASE_THRESHOLD = 1.15
const HAND_LOAD_TOLERANCE       = 1.08
const FOOT_RELEASE_THRESHOLD    = 2.2
const FOOT_CUT_THRESHOLD        = 320.0

# -- Foot support -------------------------------------------------------------
const FOOT_SUPPORT_STRENGTH  = 0.40
const FOOT_SUPPORT_MIN_Y     = -30.0
const FOOT_SUPPORT_MAX_PUSH  = 80.0
const FOOT_LATERAL_ASSIST    = 0.08

# -- Natural pose -------------------------------------------------------------
const ARM_NATURAL_ANGLE_DEG      = 45.0
const FREE_ARM_RELAXATION_SPEED = 0.10
const FREE_LEG_RELAXATION_SPEED = 0.10

# -- Pressure -----------------------------------------------------------------
const PRESSURE_ENGAGED = 25.0
const PRESSURE_PUMPED  = 60.0
const PRESSURE_FAIL    = 100.0
## Global multiplier on the rate at which hand pressure/stamina builds while
## hanging. Lower = the climber holds on longer before pumping out. 0.8 means
## stamina lasts ~25% longer (roughly a second or two more hang time).
const PRESSURE_BUILD_SCALE = 0.8

const ONE_ARM_PRESSURE_MULTIPLIER    = 1.8
const TWO_ARM_PRESSURE_MULTIPLIER    = 1.5
const THREE_LIMB_PRESSURE_MULTIPLIER = 1.0
const FOUR_LIMB_PRESSURE_MULTIPLIER  = 0.6
const EASY_HOLD_BASE_PRESSURE        = 0.8
const POOR_POSITION_PRESSURE_MULT    = 1.6
const LOCK_OFF_PRESSURE_MULT         = 1.5
const LOCK_OFF_THRESHOLD             = 0.7
const SHAKE_OUT_RECOVERY_RATE        = 14.0
const SHARED_HOLD_PRESSURE_MULT      = 1.82

# -- Exertion / catch ---------------------------------------------------------
const UPWARD_VELOCITY_THRESHOLD    = -80.0
const UPWARD_DRAIN_MULT            = 1.5
const SOLE_SUPPORT_DRAIN_MULT      = 1.2
const CATCH_BURST_1_LIMB           = 0.20
const CATCH_BURST_2_LIMB           = 0.08
const CATCH_DRAIN_BOOST_1          = 1.5
const CATCH_DRAIN_BOOST_2          = 1.2
const CATCH_DRAIN_BOOST_DURATION_1 = 1.0
const CATCH_DRAIN_BOOST_DURATION_2 = 0.5

# -- Fatigue / P2 -------------------------------------------------------------
const P2_FORCE_ONSET    = 0.45
const P2_FORCE_MID      = 0.70
const P2_FORCE_HIGH     = 0.90
const P2_MAX_SAG_PX     = 10.0
const P2_REST_DRAIN_BOTH_FEET = 0.30
const P2_REST_DRAIN_ONE_FOOT  = 0.65
const P2_REST_RECOVERY_SCALE  = 1.5
const P2_SHAKE_ONSET    = 0.15
const P2_SHAKE_MAX_AMP  = 3.0
const P2_SHAKE_LERP_IN  = 0.2
const P2_SHAKE_LERP_OUT = 1.2
const P2_PULSE_ONSET    = 0.65
const P2_PULSE_AMP      = 1.8
const P2_PULSE_FREQ     = 3.0

# -- Failure / P3 -------------------------------------------------------------
const P3_LEG_BONUS_DRAIN_MULT = 0.88
const P3_LEG_BONUS_COM_TOL   = 50.0
const P3_LEG_BONUS_RAMP      = 0.5
const P3_SLIP_THRESHOLD      = 0.90
const P3_STRUGGLE_THRESHOLD  = 1.00
const P3_STRUGGLE_WINDOW     = 0.55

# -- Adaptive legs ------------------------------------------------------------
const ENABLE_ADAPTIVE_LEGS     = true
const LEG_ASSIST_THRESHOLD     = 0.8
const LEG_ASSIST_STRENGTH      = 0.4
const LEG_ASSIST_SPEED         = 0.3
const LEG_ASSIST_MAX_EXTENSION = 0.92

# -- Mouse / aim --------------------------------------------------------------
const MOUSE_CONTROL_ENABLED  = true
const MOUSE_DEADZONE         = 5.0
const BASE_HAND_MOVE_SPEED   = 0.75
const CRIMP_LEG_SPEED_FACTOR = 0.45

# -- Grab sharing -------------------------------------------------------------
const SHARED_HOLD_HAND_OFFSET      = 5.0
const SHARED_HOLD_HAND_FOOT_OFFSET = 5.0

# -- Wind / weather -----------------------------------------------------------
## How strongly the wind can move the body based on how many limbs are attached
## to the wall (indexed by attached-limb count 0..4). Fewer limbs = more exposed.
const WIND_EXPOSURE_BY_ATTACHED    := [1.0, 0.92, 0.66, 0.38, 0.15]
## Max extra grip-pressure multiplier on hands while at full wind influence.
const WIND_PRESSURE_MULT_MAX       := 0.5
## Fraction of the grab radius lost while at full wind influence (0.0 = none).
const WIND_GRAB_RADIUS_PENALTY     := 0.35
## Wind force (px/s²) that counts as a full storm for influence normalisation.
const WIND_FULL_FORCE              := 650.0
## Visual-only wind effects (draw-time, never touch physics): free limbs trail
## downwind and flutter so the climber visibly gets whipped by the storm.
const WIND_VISUAL_DRIFT        := 28.0  # max px a free limb trails sideways
const WIND_VISUAL_KNEE_FOLLOW  := 0.45  # fraction of drift applied to the knee (ribbon feel)
const WIND_VISUAL_FLUTTER      := 5.0   # px of flutter on free limbs in the wind
const WIND_VISUAL_FLUTTER_RATE := 6.0   # rad/s flutter speed
const WIND_VISUAL_BODY_LEAN    := 8.0   # max px the torso/head lean downwind

# -- Hip shift ----------------------------------------------------------------
const HIP_SHIFT_STRENGTH   = 0.022
const HIP_SHIFT_MAX_RADIUS = 60.0
const HIP_SHIFT_DEADZONE   = 18.0
const HIP_SHIFT_MAX_SPEED  = 300.0

# -- Load distribution --------------------------------------------------------
const LOAD_LERP_SPEED = 4.0

# -- Fall detection -----------------------------------------------------------
const FALL_DETECTION_TIME     = 2.0
const FALL_VELOCITY_THRESHOLD = 400.0

# -- Visual -------------------------------------------------------------------
const VISUAL_ANIMATION_SPEED = 0.25

# -- Draw scale / hover jitter ------------------------------------------------
const LIMB_FREE_SCALE_TARGET = 1.15
const LIMB_SCALE_LERP_SPEED  = 8.0
const HOVER_JITTER_RADIUS    = 60.0
const HOVER_JITTER_AMP       = 0.0
const HOVER_JITTER_FREQ      = 22.0

# =============================================================================
#  RUNTIME STATE
# =============================================================================

var _lh_press_time: float = 0.0
var _rh_press_time: float = 0.0
var _lf_press_time: float = 0.0
var _rf_press_time: float = 0.0

const QUICK_TAP_THRESHOLD: float = 0.1

var lh: HandState
var rh: HandState
var lf: FootState
var rf: FootState

var _limbs: Array = []
var _hands: Array = []
var _feet:  Array = []

var com_position:    Vector2 = Vector2.ZERO
var com_velocity:    Vector2 = Vector2.ZERO
var body_velocity:   Vector2 = Vector2.ZERO
var last_held_limbs: int     = 0

var selected_limbs:     Array   = []
var mouse_aim_position: Vector2 = Vector2.ZERO
var use_mouse_aim:      bool    = false
var building_momentum:  bool    = false

var _hip_shift_offset: Vector2      = Vector2.ZERO
var _load:             Array[float] = [0.0, 0.0, 0.0, 0.0]

var rest_mode_active:  bool  = false
var _leg_bonus_smooth: float = 1.0

var spawn_position:    Vector2 = Vector2.ZERO
var climb_started:     bool    = false
var climb_completed:   bool    = false
var _grab_initialized: bool    = false

var fall_timer:        float = 0.0
var _ragdoll_active:   bool  = false

var _ragdoll_elapsed:  float = 0.0
var _ragdoll_max_time: float = 2.0

# -- Rope swing --------------------------------------------------------------
# While the rope holds the climber the body gently pendulums side to side, so
# the reaching arms pass over holds to the left and right — not just overhead.
var _rope_swing_active:   bool  = false
var _rope_swing_center_x: float = 0.0
var _rope_reach_delay:    float = 0.0  # seconds to hang after the catch before reaching
var _reach_time:          float = 0.0  # running clock for the per-hand search wobble
const ROPE_SWING_K    := 3.0   # spring stiffness (higher = faster sway)
const ROPE_SWING_DAMP := 0.8   # damping (higher = settles sooner)
const ROPE_SWING_KICK := 45.0  # sideways nudge (px/s) the moment the rope catches
const ROPE_REACH_DELAY := 0.5  # beat of hanging (arms on rope) before hold-hunting
const ROPE_SEEK_REACH_MULT := 2.4  # how far to look for a hold to strain toward
## A recovery grab off the rope is a committed catch — give the hand a fresh,
## hard grip instead of the normal catch penalty (which spikes pressure to
## failure and rips the hand straight back off).
const ROPE_CATCH_GRIP_BOOST := 0.22
const ROPE_CATCH_GRIP_TIME  := 2.2

var current_discipline: int    = 0
var rope_system:        Node2D = null
var _weather_modifier:  Node   = null
var _wind_influence:    float  = 0.0  # smoothed 0..1 — how much wind moves the climber

# -- Draw scale & hover jitter ------------------------------------------------
var _lh_draw_scale:   float   = 1.0
var _rh_draw_scale:   float   = 1.0
var _lf_draw_scale:   float   = 1.0
var _rf_draw_scale:   float   = 1.0

var _lh_hover_jitter: Vector2 = Vector2.ZERO
var _rh_hover_jitter: Vector2 = Vector2.ZERO
var _lf_hover_jitter: Vector2 = Vector2.ZERO
var _rf_hover_jitter: Vector2 = Vector2.ZERO

# -- Input gate (set by main.gd during route preview) -------------------------
var _input_enabled: bool = true

# -- Per-limb-type input gates (used by tutorial) -----------------------------
var _hands_enabled: bool = true
var _feet_enabled: bool = true

# -- Controller support -------------------------------------------------------
var _controller_aim_pos: Vector2 = Vector2.ZERO
var _is_using_controller: bool = false
const CONTROLLER_AIM_SPEED: float = 800.0
var _frame_delta: float = 0.0


# =============================================================================
#  INIT
# =============================================================================


var _shadow_node: Node2D = null
