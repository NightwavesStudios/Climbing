extends CanvasLayer
class_name SpeedTimer

var time_limit: float = 30.0
var time_remaining: float = 30.0
var is_running: bool = false
var timer_started: bool = false

var timer_label: Label
var background_panel: PanelContainer

signal time_expired
signal timer_started_signal
signal time_warning(seconds_remaining: float)

func _ready():
	layer = 100
	setup_ui()
	visible = false

func _process(delta):
	if is_running:
		time_remaining -= delta

		if time_remaining <= 0:
			time_remaining = 0
			is_running = false
			update_display()
			time_expired.emit()
			print("SpeedTimer: TIME EXPIRED!")
			return

		var prev_time = time_remaining + delta
		if prev_time > 10.0 and time_remaining <= 10.0:
			time_warning.emit(10.0)
			print("SpeedTimer: 10 seconds warning")
		elif prev_time > 5.0 and time_remaining <= 5.0:
			time_warning.emit(5.0)
			print("SpeedTimer: 5 seconds warning!")

		update_display()

func setup_ui():
	# Guard: if not in scene tree, skip UI setup (e.g. during tests)
	if not is_inside_tree():
		return

	var viewport_size = get_viewport().get_visible_rect().size

	background_panel = PanelContainer.new()
	background_panel.position = Vector2((viewport_size.x - 200) / 2, 20)
	background_panel.custom_minimum_size = Vector2(200, 80)
	add_child(background_panel)

	# Same card treatment as the rest of the UI: dark panel, hairline border,
	# rounded corners.
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.055, 0.075, 0.82)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(1, 1, 1, 0.10)
	style.corner_radius_top_left    = 12
	style.corner_radius_top_right   = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	background_panel.add_theme_stylebox_override("panel", style)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   20)
	margin.add_theme_constant_override("margin_right",  20)
	margin.add_theme_constant_override("margin_top",    15)
	margin.add_theme_constant_override("margin_bottom", 15)
	background_panel.add_child(margin)

	timer_label = Label.new()
	timer_label.text = format_time(time_limit)
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	timer_label.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	timer_label.add_theme_font_size_override("font_size", 40)
	timer_label.add_theme_color_override("font_color", Color.WHITE)
	margin.add_child(timer_label)

	update_display()

func set_time_limit(seconds: float):
	time_limit     = seconds
	time_remaining = seconds
	print("SpeedTimer: Time limit set to ", seconds, " seconds")
	update_display()

func start_timer():
	if not timer_started:
		is_running     = true
		timer_started  = true
		timer_started_signal.emit()
		print("SpeedTimer: STARTED — ", time_limit, " seconds")

func pause_timer():
	is_running = false
	print("SpeedTimer: PAUSED at ", format_time(time_remaining))

func resume_timer():
	if timer_started:
		is_running = true
		print("SpeedTimer: RESUMED")

func stop_timer():
	is_running    = false
	timer_started = false
	time_remaining = time_limit
	print("SpeedTimer: STOPPED and RESET")
	update_display()

func add_time(seconds: float):
	time_remaining = min(time_remaining + seconds, time_limit * 1.5)
	print("SpeedTimer: Added ", seconds, " seconds")
	update_display()

func update_display():
	if not timer_label:
		return

	timer_label.text = format_time(time_remaining)

	# Colour feedback for urgency
	if time_remaining <= 5.0:
		timer_label.add_theme_color_override("font_color", Color(1.0, 0.15, 0.15))  # red
	elif time_remaining <= 10.0:
		timer_label.add_theme_color_override("font_color", Color(1.0, 0.70, 0.10))  # amber
	else:
		timer_label.add_theme_color_override("font_color", Color.WHITE)

func format_time(seconds: float) -> String:
	var mins   = int(seconds / 60)
	var secs   = int(seconds) % 60
	var millis = int((seconds - int(seconds)) * 100)
	return "%02d:%02d.%02d" % [mins, secs, millis]

func get_time_remaining() -> float:
	return time_remaining

func get_elapsed_time() -> float:
	return time_limit - time_remaining

func is_time_expired() -> bool:
	return time_remaining <= 0

func show_timer():
	visible = true
	print("SpeedTimer: Shown")

func hide_timer():
	visible = false
	print("SpeedTimer: Hidden")

func cleanup():
	print("SpeedTimer: Cleaning up")
	queue_free()
