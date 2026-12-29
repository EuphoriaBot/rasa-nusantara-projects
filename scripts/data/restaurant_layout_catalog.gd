class_name RestaurantLayoutCatalog
extends Resource

@export var profiles: Array[RestaurantLayoutProfileData] = []


func validate() -> String:
	if profiles.is_empty():
		return "Restaurant layout catalog cannot be empty."

	var registered_ids: Dictionary = {}
	for index in range(profiles.size()):
		var profile: RestaurantLayoutProfileData = profiles[index]
		if profile == null:
			return "Restaurant layout catalog contains a missing profile."

		var profile_error: String = profile.validate()
		if not profile_error.is_empty():
			return "Invalid restaurant layout at index %d: %s" % [
				index,
				profile_error
			]

		var expected_level: int = index + 1
		if profile.business_level != expected_level:
			for previous_index in range(index):
				if profiles[previous_index].business_level == profile.business_level:
					return "Duplicate restaurant layout business level."
			return "Restaurant layout profiles must be contiguous from level 1."

		if registered_ids.has(profile.layout_id):
			return "Duplicate restaurant layout ID."
		registered_ids[profile.layout_id] = true

	return ""


func is_valid() -> bool:
	return validate().is_empty()


func validate_against_business_catalog(
	business_catalog: BusinessLevelCatalog,
	visual_catalog: BusinessVisualStageCatalog
) -> String:
	var catalog_error: String = validate()
	if not catalog_error.is_empty():
		return catalog_error
	if business_catalog == null or not business_catalog.is_valid():
		return "Business level catalog is invalid."
	if visual_catalog == null or not visual_catalog.is_valid():
		return "Business visual stage catalog is invalid."
	if profiles.size() != visual_catalog.get_stage_count():
		return "Restaurant layout count does not match business transformation stages."
	if business_catalog.get_max_level() < profiles.size():
		return "Business progression does not contain every restaurant layout stage."

	for profile in profiles:
		var business_data: BusinessLevelData = (
			business_catalog.get_level_data(profile.business_level)
		)
		if business_data == null:
			return "Missing business level for layout: %s" % profile.layout_id
		if business_data.visual_stage_id != profile.layout_id:
			return "Restaurant layout ID does not match its business visual stage."

		var expected_placement: bool = (
			business_data.unlocked_feature_ids.has("furniture_placement")
		)
		if profile.furniture_placement_enabled != expected_placement:
			return "Furniture placement availability does not match business progression."

		var visual_data: BusinessVisualStageData = (
			visual_catalog.get_stage_data_for_level(profile.business_level)
		)
		if visual_data == null or visual_data.visual_stage_id != profile.layout_id:
			return "Restaurant layout ID does not match the visual stage catalog."

		var stage_node: Node = visual_data.scene.instantiate()
		if not (stage_node is BusinessVisualStage):
			stage_node.free()
			return "Restaurant layout visual stage has an invalid root node."

		var stage: BusinessVisualStage = stage_node as BusinessVisualStage
		var stage_error: String = stage.validate()
		if not stage_error.is_empty():
			stage.free()
			return "Restaurant layout visual stage is invalid: %s" % stage_error

		var footprint_half: Vector2 = stage.footprint_size * 0.5
		var stage_bounds := Rect2(-footprint_half, stage.footprint_size)
		var grid_is_inside_stage: bool = stage_bounds.encloses(
			profile.get_grid_bounds()
		)
		stage.free()

		if not grid_is_inside_stage:
			return "Restaurant layout grid exceeds the visual stage footprint."

	var final_layout_id: String = profiles[-1].layout_id
	for business_level in range(profiles.size() + 1, business_catalog.get_max_level() + 1):
		var business_data: BusinessLevelData = business_catalog.get_level_data(business_level)
		if business_data == null or business_data.visual_stage_id != final_layout_id:
			return "Expansion levels must reuse the final restaurant layout."

	return ""


func get_profile_count() -> int:
	return profiles.size()


func get_profile_for_level(level: int) -> RestaurantLayoutProfileData:
	for profile in profiles:
		if profile == null or profile.business_level != level:
			continue
		return profile.duplicate(true) as RestaurantLayoutProfileData
	return null


func get_profile_by_id(layout_id: String) -> RestaurantLayoutProfileData:
	for profile in profiles:
		if profile == null or profile.layout_id != layout_id:
			continue
		return profile.duplicate(true) as RestaurantLayoutProfileData
	return null
