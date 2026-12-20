extends Node
## Tracks routes saved by the level editor in `user://levels/`.
## Shipped routes live in `data/collections.json` and are read by GameState and
## the editor's shipped-route list, so this autoload only owns user files.

const USER_LEVELS_DIR := "user://levels/"

class UserLevel:
	var name: String
	var path: String

	func _init(p_name: String, p_path: String):
		name = p_name
		path = p_path

var available_levels: Array[UserLevel] = []


func _ready() -> void:
	ensure_user_directory()
	refresh_levels()


func ensure_user_directory() -> void:
	var dir := DirAccess.open("user://")
	if dir and not dir.dir_exists("levels"):
		dir.make_dir("levels")


func refresh_levels() -> void:
	available_levels.clear()
	var dir := DirAccess.open(USER_LEVELS_DIR)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and (file_name.ends_with(".climb") or file_name.ends_with(".json")):
			available_levels.append(UserLevel.new(file_name.get_basename(), USER_LEVELS_DIR + file_name))
		file_name = dir.get_next()
	dir.list_dir_end()
	available_levels.sort_custom(func(a: UserLevel, b: UserLevel): return a.name < b.name)


func get_user_levels() -> Array[UserLevel]:
	return available_levels


func get_level_by_path(level_path: String) -> UserLevel:
	for level in available_levels:
		if level.path == level_path:
			return level
	return null


func delete_user_level(level_info: UserLevel) -> bool:
	if level_info == null or not level_info.path.begins_with(USER_LEVELS_DIR):
		return false
	var dir := DirAccess.open("user://")
	if dir and dir.file_exists(level_info.path):
		dir.remove(level_info.path)
		refresh_levels()
		return true
	return false
