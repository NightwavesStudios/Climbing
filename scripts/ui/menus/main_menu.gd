## main_menu.gd – attach to your MainMenu Control node.
extends Control

const ENTRY_DURATION    := 0.45  # duration of each element's tween

@onready var buttons: VBoxContainer = $CanvasLayer/Buttons
@onready var title_sprite: Sprite2D = $"Climbing(14)"
@onready var discord_btn: Button = $Discord

# ── Lifecycle ────────────────────────────────────────────────────────────────
func _ready() -> void:
	# Show the shared persistent menu background
	MenuBackgroundManager.show()
	
	# No FPS cap on the menu — it causes visual stutter/glitching
	Engine.max_fps = 0
	
	# Force the sunset menu theme
	EnvironmentConfig.set_environment(EnvironmentConfig.EnvironmentType.MENU_SUNSET)

	# Animate menu elements in with a staggered reveal
	_play_entry_animation()

	# One column, one width: the menu reads as a set instead of five ragged
	# buttons. Deferred so every button has laid out at its natural width.
	call_deferred(&"_equalize_button_widths")

	# Auto-focus the first button so controller D-pad navigation starts immediately
	call_deferred(&"_focus_first_button")


func _equalize_button_widths() -> void:
	var visible_buttons: Array[Button] = []
	for child in buttons.get_children():
		if child is Button and child.visible:
			visible_buttons.append(child)
	UniversalButton.equalize_widths(visible_buttons)

func _focus_first_button() -> void:
	var btns := buttons.get_children()
	for btn in btns:
		if btn is Button and not btn.disabled and btn.visible:
			btn.grab_focus()
			return

## Guaranteed FPS-cap restore: fires no matter how this scene is left (button
## press mid-animation, transition, etc.), so Engine.max_fps is never stuck
## at 0 (uncapped) when the player enters a level.
func _exit_tree() -> void:
	if get_node_or_null("/root/SettingsLoader"):
		SettingsLoader.apply_fps_cap()

# ── Entry animation ──────────────────────────────────────────────────────────

## Staggered fade-and-slide-in for title, buttons, and Discord button so
## the menu feels polished when revealed after the splash-transition fade-in.
func _play_entry_animation() -> void:
	var title_y := title_sprite.position.y
	var buttons_y := buttons.position.y
	var discord_pos := discord_btn.position

	# Set initial states: invisible + slightly offset
	title_sprite.modulate = Color(1, 1, 1, 0.0)
	title_sprite.position.y = title_y - 20.0

	buttons.modulate = Color(1, 1, 1, 0.0)
	buttons.position.y = buttons_y + 30.0

	discord_btn.modulate = Color(1, 1, 1, 0.0)
	discord_btn.position.y = discord_pos.y + 20.0

	# Staggered reveal: title first, then buttons, then discord
	var tween := create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

	# 1. Title drops in and fades up
	tween.tween_interval(0.05)
	var t := tween.parallel()
	t.tween_property(title_sprite, "modulate:a", 1.0, ENTRY_DURATION * 1.2)
	t.tween_property(title_sprite, "position:y", title_y, ENTRY_DURATION * 1.2)

	# 2. Buttons slide up in their container (animate the container)
	tween.tween_interval(0.12)
	var b := tween.parallel()
	b.tween_property(buttons, "modulate:a", 1.0, ENTRY_DURATION)
	b.tween_property(buttons, "position:y", buttons_y, ENTRY_DURATION)

	# 3. Discord button fades in last
	tween.tween_interval(0.08)
	var d := tween.parallel()
	d.tween_property(discord_btn, "modulate:a", 1.0, ENTRY_DURATION * 0.8)
	d.tween_property(discord_btn, "position:y", discord_pos.y, ENTRY_DURATION * 0.8)

	# Restore the saved FPS cap after the animation finishes, so the cap
	# isn't stuck at 0 (unlimited) when the player enters the game.
	tween.finished.connect(_restore_fps_cap, CONNECT_ONE_SHOT)


# ── FPS cap ───────────────────────────────────────────────────────────────────

## Re-applies the saved VSync/FPS cap after the entry animation finishes.
## The menu starts with Engine.max_fps = 0 to avoid animation stutter,
## but after the animation finishes we restore the user's chosen cap.
## _exit_tree() also calls this, so leaving mid-animation can't leak
## an uncapped frame rate into the game.
func _restore_fps_cap() -> void:
	if get_node_or_null("/root/SettingsLoader"):
		SettingsLoader.apply_fps_cap()


# ── Button callbacks ─────────────────────────────────────────────────────────
func _on_play_pressed() -> void:
	Transition.to("res://scenes/menus/collections_select.tscn")

func _on_weekly_pressed() -> void:
	var level_path := WeeklyRotation.get_current_weekly_level_path()
	if level_path.is_empty():
		push_error("main_menu: No weekly level available!")
		return
	GameState.set_current_level(level_path)
	Transition.to("res://scenes/main/main_scene.tscn")

func _on_settings_pressed() -> void:
	Transition.to("res://scenes/menus/settings.tscn")

func _on_quit_pressed() -> void:
	# Show the quit confirmation popup instead of quitting directly
	var popup := $QuitConfirmation as QuitConfirmation
	if popup:
		popup.show_popup()

func _on_button_pressed() -> void:
	var url = "https://docs.google.com/document/d/1N6-leO-syXynmaG4eIWHm48-PhJm5FvxIoEAVukUTqs/edit?usp=sharing"
	if OS.get_name() == "Web":
		JavaScriptBridge.eval("""
			var a = document.createElement('a');
			a.href = '""" + url + """';
			a.target = '_blank';
			a.rel = 'noopener noreferrer';
            document.body.appendChild(a);
            a.click();
            document.body.removeChild(a);
		""", true)
	else:
		OS.shell_open(url)


func _on_discord_pressed() -> void:
	OS.shell_open("https://discord.gg/5JyxqfsAbq")
