class_name RestaurantExpansionLandCatalog
extends Resource

const MAX_SAFE_COST: int = 9007199254740991

@export var entries: Dictionary = {}


func validate() -> String:
	if typeof(entries) != TYPE_DICTIONARY or entries.is_empty():
		return "Expansion land catalog must contain entries."
	for chunk_type_value in entries.keys():
		if typeof(chunk_type_value) != TYPE_STRING:
			return "Expansion land catalog contains an invalid chunk type key."
		var chunk_type: String = str(chunk_type_value)
		if not RestaurantExpansionSystem.SUPPORTED_CHUNK_TYPES.has(chunk_type):
			return "Expansion land catalog contains an unsupported chunk type."
		var entry_value: Variant = entries[chunk_type_value]
		if typeof(entry_value) != TYPE_DICTIONARY:
			return "Expansion land catalog entry must be a Dictionary."
		var entry: Dictionary = entry_value
		var display_name: Variant = entry.get("display_name")
		var description: Variant = entry.get("description")
		if typeof(display_name) != TYPE_STRING or str(display_name).strip_edges().is_empty():
			return "Expansion land catalog display name is invalid."
		if typeof(description) != TYPE_STRING:
			return "Expansion land catalog description is invalid."
		for field_name in ["base_cost", "distance_surcharge", "owned_chunk_surcharge"]:
			var numeric_value: Variant = entry.get(field_name)
			if not _is_whole_number(numeric_value, 0, MAX_SAFE_COST):
				return "Expansion land catalog contains an invalid %s." % field_name
		var required_level: Variant = entry.get("required_business_level")
		if not _is_whole_number(required_level, 1, 50):
			return "Expansion land catalog contains an invalid business-level requirement."
	return ""


func is_valid() -> bool:
	return validate().is_empty()


func get_entry(chunk_type: String) -> Dictionary:
	var value: Variant = entries.get(chunk_type, {})
	if typeof(value) != TYPE_DICTIONARY:
		return {}
	var entry: Dictionary = value
	return entry.duplicate(true)


func get_chunk_types() -> Array[String]:
	var result: Array[String] = []
	for value in entries.keys():
		if typeof(value) == TYPE_STRING:
			result.append(str(value))
	result.sort()
	return result


func _is_whole_number(value: Variant, minimum: int, maximum: int) -> bool:
	if typeof(value) == TYPE_INT:
		return value >= minimum and value <= maximum
	if typeof(value) == TYPE_FLOAT:
		var numeric_value: float = value
		return (
			is_finite(numeric_value)
			and numeric_value >= float(minimum)
			and numeric_value <= float(maximum)
			and floorf(numeric_value) == numeric_value
		)
	return false
