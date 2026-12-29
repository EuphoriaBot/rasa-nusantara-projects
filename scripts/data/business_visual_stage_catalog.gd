class_name BusinessVisualStageCatalog
extends Resource

@export var stages: Array[BusinessVisualStageData] = []


func validate() -> String:
	if stages.is_empty():
		return "Business visual stage catalog cannot be empty."

	var registered_ids: Dictionary = {}

	for index in range(stages.size()):
		var stage_data: BusinessVisualStageData = stages[index]
		if stage_data == null:
			return "Business visual stage catalog contains a missing resource."

		var data_error: String = stage_data.validate()
		if not data_error.is_empty():
			return "Invalid business visual stage at index %d: %s" % [index, data_error]

		var expected_level: int = index + 1
		if stage_data.business_level != expected_level:
			return "Business visual stages must be ordered contiguously from level 1."
		if registered_ids.has(stage_data.visual_stage_id):
			return "Duplicate business visual stage ID."

		registered_ids[stage_data.visual_stage_id] = true

	return ""


func is_valid() -> bool:
	return validate().is_empty()


func validate_against_business_catalog(
	business_catalog: BusinessLevelCatalog
) -> String:
	var catalog_error: String = validate()
	if not catalog_error.is_empty():
		return catalog_error
	if business_catalog == null or not business_catalog.is_valid():
		return "Business level catalog is invalid."
	if stages.size() != 10:
		return "Business visual catalog must contain exactly ten transformation stages."
	if business_catalog.get_max_level() < stages.size():
		return "Business progression does not contain all transformation levels."

	for stage_data in stages:
		var business_data: BusinessLevelData = business_catalog.get_level_data(
			stage_data.business_level
		)
		if business_data == null:
			return "Business level is missing for visual stage: %s" % stage_data.visual_stage_id
		if business_data.visual_stage_id != stage_data.visual_stage_id:
			return "Business level and visual stage IDs do not match."

	var final_stage_id: String = stages[-1].visual_stage_id
	for business_level in range(stages.size() + 1, business_catalog.get_max_level() + 1):
		var business_data: BusinessLevelData = business_catalog.get_level_data(business_level)
		if business_data == null or business_data.visual_stage_id != final_stage_id:
			return "Business expansion levels must reuse the final transformation stage."

	return ""


func get_stage_count() -> int:
	return stages.size()


func get_stage_data_for_level(level: int) -> BusinessVisualStageData:
	for stage_data in stages:
		if stage_data == null or stage_data.business_level != level:
			continue
		return stage_data.duplicate(false) as BusinessVisualStageData
	return null


func get_stage_data_by_id(stage_id: String) -> BusinessVisualStageData:
	for stage_data in stages:
		if stage_data == null or stage_data.visual_stage_id != stage_id:
			continue
		return stage_data.duplicate(false) as BusinessVisualStageData
	return null


func get_scene_for_level(level: int) -> PackedScene:
	var stage_data: BusinessVisualStageData = get_stage_data_for_level(level)
	if stage_data == null:
		return null
	return stage_data.scene


func get_scene_for_id(stage_id: String) -> PackedScene:
	var stage_data: BusinessVisualStageData = get_stage_data_by_id(stage_id)
	if stage_data == null:
		return null
	return stage_data.scene
