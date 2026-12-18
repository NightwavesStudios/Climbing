extends CanvasLayer
## Overlay shown after completing a level.
##
## Weekly levels: full overlay showing best time, Retry, Share on Discord, Home.
## Normal levels:  simple layout with only a Next Climb button.

signal next_level_requested(next_level_path: String)
signal menu_requested
signal restart_requested
## Emitted when the player completes the last demo level (gym tutorial).
signal level_completed_closed

const DISCORD_URL  := "https://discord.gg/5JyxqfsAbq"

# ── Weekly overlay nodes (hidden for normal levels) ─────────────────────────
@onready var backdrop: ColorRect      = $Backdrop
@onready var box: Panel           = $Box
@onready var title_label: Label        = $Box/VBox/Title
@onready var time_label: Label         = $Box/VBox/TimeLabel
@onready var best_time_label: Label    = $Box/VBox/BestTimeLabel
@onready var restart_button: Button    = $Box/VBox/RestartButton
@onready var discord_button: Button    = $Box/VBox/DiscordButton
@onready var menu_button: Button       = $Box/VBox/MenuButton

# ── Leaderboard nodes ────────────────────────────────────────────────
@onready var leaderboard_title: Label      = $Box/VBox/LeaderboardTitle
@onready var leaderboard_entries: VBoxContainer = $Box/VBox/LeaderboardEntries
@onready var leaderboard_status: Label     = $Box/VBox/LeaderboardStatus
@onready var full_leaderboard_button: Button = $Box/VBox/FullLeaderboardButton

# ── Simple Next button (used for normal levels) ─────────────────────────────
@onready var next_button: Button       = $NextButton

## Last collection accessible in the demo — levels beyond this are gated.


var _completed_level_path: String = ""
var _active_tweens: Array[Tween] = []
var _is_weekly := false
var _leaderboard_data_received := false  # Prevents timeout from overwriting loaded data
var _leaderboard_displayed := false  # True once rows have been shown (skip re-fade on name refresh)
var _showing_full_leaderboard: bool = false


