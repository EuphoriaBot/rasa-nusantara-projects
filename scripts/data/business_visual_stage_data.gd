class_name BusinessVisualStageData
extends Resource

@export var business_level: int = 0
@export var visual_stage_id: String = ""
@export var display_name: String = ""
@export var scene: PackedScene


func validate() -> String:
	if business_level < 1:
		return "Business visual stage data level must be positive."
	if visual_stage_id.is_empty() or not visual_stage_id.is_valid_identifier():
		return "Business visual stage data ID is invalid."
	if visual_stage_id != visual_stage_id.to_lower():
		return "Business visual stage data ID must be lowercase."
	if display_name.strip_edges().is_empty():
		return "Business visual stage data name cannot be empty."
	if scene == null:
		return "Business visual stage scene is missing."
	return ""


func is_valid() -> bool:
	return validate().is_empty()
