extends RefCounted
class_name ClimbingDiscipline

## Defines the climbing disciplines available in the game.

enum Type {
	BOULDERING,    # No rope, short routes, completion by reaching top holds
	ROPED,         # Rope attached, belayer at bottom, completion by reaching top
}

## Convert discipline enum to string
static func type_to_string(discipline: Type) -> String:
	match discipline:
		Type.BOULDERING:
			return "bouldering"
		Type.ROPED:
			return "roped"
	return "bouldering"

## Convert string to discipline enum
static func from_string(discipline_str: String) -> Type:
	match discipline_str.to_lower():
		"bouldering":
			return Type.BOULDERING
		"roped":
			return Type.ROPED
	return Type.BOULDERING

## Get display name for discipline
static func get_display_name(discipline: Type) -> String:
	match discipline:
		Type.BOULDERING:
			return "Bouldering"
		Type.ROPED:
			return "Roped Climbing"
	return "Bouldering"

## Get description for discipline
static func get_description(discipline: Type) -> String:
	match discipline:
		Type.BOULDERING:
			return "Climb without ropes to reach the top holds"
		Type.ROPED:
			return "Climb with a rope and belayer for safety"
	return ""
