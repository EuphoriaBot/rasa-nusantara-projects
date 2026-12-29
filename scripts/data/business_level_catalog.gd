class_name BusinessLevelCatalog
extends Resource

@export var levels: Array[BusinessLevelData] = []


func is_valid() -> bool:
	return validate().is_empty()


func validate() -> String:
	if levels.size() != BusinessLevelData.MAX_BUSINESS_LEVEL:
		return "Business level catalog must contain exactly 50 levels."

	var registered_visual_stages: Dictionary = {}
	var previous_level: BusinessLevelData = null
	var registered_features: Dictionary = {}

	for index in range(levels.size()):
		var level_data: BusinessLevelData = levels[index]
		if level_data == null:
			return "Missing business level resource."

		var data_error: String = level_data.validate()
		if not data_error.is_empty():
			return (
				"Invalid business level %d: %s"
				% [index + 1, data_error]
			)

		var expected_level: int = index + 1
		if level_data.level != expected_level:
			for prior_index in range(index):
				if levels[prior_index].level == level_data.level:
					return "Duplicate business level number."
			return "Business levels must be contiguous and ordered from level 1."

		if expected_level <= 10:
			if registered_visual_stages.has(level_data.visual_stage_id):
				return "Duplicate business visual stage ID in the transformation phase."
			registered_visual_stages[level_data.visual_stage_id] = true
		else:
			if level_data.visual_stage_id != "premium_restaurant":
				return "Expansion levels must reuse the premium restaurant visual stage."

		if previous_level != null:
			if level_data.upgrade_cost <= previous_level.upgrade_cost:
				return "Business upgrade costs must increase with each level."
			if level_data.required_total_earnings <= previous_level.required_total_earnings:
				return "Required total earnings must increase with each level."
			if level_data.max_customer_capacity < previous_level.max_customer_capacity:
				return "Customer capacity cannot decrease with business level."
			if level_data.max_employee_capacity < previous_level.max_employee_capacity:
				return "Employee capacity cannot decrease with business level."
			if level_data.max_active_menu_slots < previous_level.max_active_menu_slots:
				return "Menu capacity cannot decrease with business level."

		for feature_id in level_data.unlocked_feature_ids:
			registered_features[feature_id] = true

		if previous_level != null:
			for previous_feature in previous_level.unlocked_feature_ids:
				if not level_data.unlocked_feature_ids.has(previous_feature):
					return "Business feature progression must preserve previously unlocked features."

		previous_level = level_data

	return ""


func get_level_count() -> int:
	return levels.size()


func get_max_level() -> int:
	if levels.is_empty():
		return 0
	return levels[-1].level


func has_level(level_number: int) -> bool:
	return get_level_data(level_number) != null


func get_level_data(level_number: int) -> BusinessLevelData:
	for level_data in levels:
		if level_data == null:
			continue
		if level_data.level == level_number:
			return level_data.duplicate(true) as BusinessLevelData
	return null


func get_next_level_data(current_level: int) -> BusinessLevelData:
	return get_level_data(current_level + 1)


func get_all_levels() -> Array[BusinessLevelData]:
	var result: Array[BusinessLevelData] = []
	for level_data in levels:
		if level_data == null:
			continue
		result.append(level_data.duplicate(true) as BusinessLevelData)
	return result


func get_max_customer_capacity() -> int:
	var maximum: int = 0
	for level_data in levels:
		if level_data == null:
			continue
		maximum = maxi(maximum, level_data.max_customer_capacity)
	return maximum


func get_max_active_menu_slots() -> int:
	var maximum: int = 0
	for level_data in levels:
		if level_data == null:
			continue
		maximum = maxi(maximum, level_data.max_active_menu_slots)
	return maximum
