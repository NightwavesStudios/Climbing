extends Control
## Collection picker.
##
## One card per collection in data/collections.json — its own icon, name and a
## state badge. The scene only authors the chrome, so adding a collection to the
## JSON is all it takes for it to appear here. (Previously every card was a
## duplicate of the first authored button, which is why every collection showed
## the gym icon.)

@onready var scroll_container: ScrollContainer = $CollectionScroll
@onready var card_row: HBoxContainer = $CollectionScroll/HBoxContainer
@onready var scroll_left_button: Button = $ScrollLeft
@onready var scroll_right_button: Button = $ScrollRight

## Every card shares these metrics so the row reads as one set.
const CARD_SIZE := Vector2(158, 200)
const CARD_ICON_WIDTH := 92
const CARD_FONT_SIZE := 18
const SCROLL_STEP := 340.0
const LOCKED_TINT := Color(0.42, 0.42, 0.48, 1.0)

const CHECKMARK := "res://assets/checkmark.png"
const LOCK_ICON := "res://assets/locked.png"

var button_to_collection: Dictionary = {}


func _ready() -> void:
	MenuBackgroundManager.show()

	if scroll_container == null or card_row == null:
		push_error("collections_select: expected $CollectionScroll/HBoxContainer")
		return

	card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_build_cards()
	_refresh_states()
	print("collections_select: built %d cards" % button_to_collection.size())

	scroll_container.resized.connect(_update_scroll_arrows)
	card_row.resized.connect(_update_scroll_arrows)
	call_deferred(&"_update_scroll_arrows")
	call_deferred(&"_focus_first_button")


# ── Cards ──────────────────────────────────────────────────────────────────

func _build_cards() -> void:
	for id in GameState.get_all_collection_ids():
		var data := GameState.get_collection_data(id)

		var card := Button.new()
		card.name = _collection_node_name(String(id))
		card.text = String(data.get("name", id))
		card.tooltip_text = String(data.get("description", ""))
		card.custom_minimum_size = CARD_SIZE
		card.expand_icon = true
		# icon_max_width is a theme constant on Button, not a property.
		card.add_theme_constant_override(&"icon_max_width", CARD_ICON_WIDTH)
		card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		card.add_theme_font_size_override("font_size", CARD_FONT_SIZE)
		# Long names ("Deep Water Solo") wrap inside the card instead of clipping.
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

		var icon := _load_texture(String(data.get("icon", "")))
		if icon:
			card.icon = icon

		card_row.add_child(card)
		button_to_collection[card] = id
		card.pressed.connect(_on_button_pressed.bind(card))


func _load_texture(path: String) -> Texture2D:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _refresh_states() -> void:
	for card in button_to_collection.keys():
		var id: String = button_to_collection[card]
		var unlocked := GameState.is_collection_unlocked(id)
		var completed := GameState.is_collection_completed(id)

		card.disabled = false
		card.modulate = Color.WHITE if (unlocked or completed) else LOCKED_TINT

		var badge := ""
		if completed:
			badge = CHECKMARK
		elif not unlocked:
			badge = LOCK_ICON
		_set_badge(card, _load_texture(badge))


func _set_badge(card: Button, texture: Texture2D) -> void:
	var existing := card.get_node_or_null("Badge")
	if existing:
		# Detach first so the replacement can keep the same node name.
		card.remove_child(existing)
		existing.queue_free()
	if texture == null:
		return

	var badge := TextureRect.new()
	badge.name = "Badge"
	badge.texture = texture
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.anchor_left = 1.0
	badge.anchor_right = 1.0
	badge.offset_left = -34.0
	badge.offset_top = 8.0
	badge.offset_right = -8.0
	badge.offset_bottom = 34.0
	card.add_child(badge)


## "intro-gym" -> "IntroGym" (node names cannot contain '-' and must be unique).
func _collection_node_name(id: String) -> String:
	var result := ""
	for part in id.replace("_", "-").split("-", false):
		result += part.substr(0, 1).to_upper() + part.substr(1)
	return result if result != "" else "Collection"


# ── Selection ──────────────────────────────────────────────────────────────

func _on_button_pressed(card: Button) -> void:
	if card in button_to_collection:
		_select_collection(button_to_collection[card])


func _select_collection(id: String) -> void:
	if not GameState.is_collection_unlocked(id):
		_show_unlock_requirement(id)
		return

	GameState.set_current_collection(id)
	Transition.to("res://scenes/menus/level_select.tscn")


func _show_unlock_requirement(id: String) -> void:
	var data := GameState.get_collection_data(id)
	var req = data.unlock_requirement
	var msg := "LOCKED\n\n"

	match req.type:
		"collection_complete":
			var req_name = GameState.get_collection_data(req.collection).get("name", req.collection)
			msg += "Complete '%s' to unlock" % req_name
		"total_levels":
			msg += "Complete %d levels to unlock\nProgress: %d/%d" \
				% [req.count, GameState.get_total_completed_levels(), req.count]
		"collections_complete":
			msg += "Complete %d collections to unlock\nProgress: %d/%d" \
				% [req.count, GameState.completed_collections.size(), req.count]

	print(msg)


func _focus_first_button() -> void:
	for card in card_row.get_children():
		if card is Button and card.visible and not card.disabled:
			card.grab_focus()
			return


# ── Chrome ─────────────────────────────────────────────────────────────────

func _on_scroll_left_pressed() -> void:
	_scroll_by(-SCROLL_STEP)


func _on_scroll_right_pressed() -> void:
	_scroll_by(SCROLL_STEP)


func _scroll_by(amount: float) -> void:
	if scroll_container == null:
		return
	# ScrollContainer clamps the value, so out-of-range targets are safe.
	var target := float(scroll_container.scroll_horizontal) + amount
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(scroll_container, "scroll_horizontal", target, 0.18)


func _update_scroll_arrows() -> void:
	if scroll_container == null or card_row == null:
		return
	# Use the minimum (content) size: the row may be stretched to the viewport
	# width even when its children still overflow.
	var overflow := card_row.get_combined_minimum_size().x > scroll_container.size.x + 1.0
	for button in [scroll_left_button, scroll_right_button]:
		if button:
			button.visible = overflow
			button.disabled = not overflow


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()


func _on_back_pressed() -> void:
	Transition.to("res://scenes/menus/main_menu.tscn")
