class_name CustomerBehaviorProfile
extends Resource

@export_group("Identity")
@export var behavior_id: String = "normal"
@export var display_name: String = "Pelanggan Normal"

@export_group("Queue Behavior")
@export_range(0.1, 300.0, 0.1) var patience_seconds: float = 45.0
@export_range(0, 1000, 1) var spawn_weight: int = 50

@export_group("Preferences")
@export var preferred_categories: Array[String] = []
@export var preferred_dish_types: Array[String] = []
@export var preferred_regions: Array[String] = []
@export_range(0.0, 1.0, 0.01) var preference_strength: float = 0.0

@export_group("Appearance")
@export var shirt_color: Color = Color("#7195AA")


func validate() -> String:
	if behavior_id.strip_edges().is_empty():
		return "Customer behavior ID cannot be empty."
	if not behavior_id.is_valid_identifier() or behavior_id != behavior_id.to_lower():
		return "Customer behavior ID must be a lowercase identifier."
	if display_name.strip_edges().is_empty():
		return "Customer behavior display name cannot be empty."
	if not is_finite(patience_seconds) or patience_seconds <= 0.0:
		return "Customer patience must be a finite positive number."
	if spawn_weight < 0 or spawn_weight > 1000:
		return "Customer behavior spawn weight is out of range."
	if not is_finite(preference_strength) or preference_strength < 0.0 or preference_strength > 1.0:
		return "Customer preference strength must be between zero and one."

	if not _is_unique_string_list(preferred_categories):
		return "Preferred categories contain an empty or duplicate value."
	if not _is_unique_string_list(preferred_dish_types):
		return "Preferred dish types contain an empty or duplicate value."
	if not _is_unique_string_list(preferred_regions):
		return "Preferred regions contain an empty or duplicate value."

	for category in preferred_categories:
		if category not in ["food", "drink"]:
			return "Customer preference contains an unsupported product category."
	for dish_type in preferred_dish_types:
		if dish_type not in ["main_course", "soup", "snack", "drink"]:
			return "Customer preference contains an unsupported dish type."

	var has_preferences: bool = (
		not preferred_categories.is_empty()
		or not preferred_dish_types.is_empty()
		or not preferred_regions.is_empty()
	)
	if not has_preferences and preference_strength > 0.0:
		return "Preference strength requires at least one preference field."

	return ""


func is_valid() -> bool:
	return validate().is_empty()


func get_order_preferences() -> Dictionary:
	return {
		"customer_behavior_id": behavior_id,
		"preferred_categories": preferred_categories.duplicate(),
		"preferred_dish_types": preferred_dish_types.duplicate(),
		"preferred_regions": preferred_regions.duplicate(),
		"preference_strength": preference_strength
	}


func _is_unique_string_list(values: Array[String]) -> bool:
	var seen: Dictionary = {}
	for value in values:
		var normalized: String = value.strip_edges()
		if normalized.is_empty() or seen.has(normalized):
			return false
		seen[normalized] = true
	return true
