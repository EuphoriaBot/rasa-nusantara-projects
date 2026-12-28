class_name RestaurantExpansionBuildingCatalog
extends Resource

@export var buildings: Array[RestaurantExpansionBuildingData] = []


func is_valid() -> bool:
	return validate().is_empty()


func validate() -> String:
	if buildings.size() != RestaurantExpansionBuildingData.VALID_LAND_TYPES.size():
		return "Expansion building catalog must define one building for every land type."

	var registered_ids: Dictionary = {}
	var registered_land_types: Dictionary = {}
	for index in range(buildings.size()):
		var building: RestaurantExpansionBuildingData = buildings[index]
		if building == null:
			return "Expansion building catalog contains a missing entry at index %d." % index
		var building_error: String = building.validate()
		if not building_error.is_empty():
			return "Invalid expansion building at index %d (%s): %s" % [
				index,
				building.building_id,
				building_error
			]
		if registered_ids.has(building.building_id):
			return "Duplicate expansion building ID: %s" % building.building_id
		if registered_land_types.has(building.required_land_type):
			return "More than one expansion building is assigned to land type: %s" % building.required_land_type
		registered_ids[building.building_id] = true
		registered_land_types[building.required_land_type] = true

	for land_type in RestaurantExpansionBuildingData.VALID_LAND_TYPES:
		if not registered_land_types.has(land_type):
			return "Expansion building catalog is missing land type: %s" % land_type

	return ""


func get_building_count() -> int:
	return buildings.size()


func has_building(building_id: String) -> bool:
	return get_building(building_id) != null


func get_building(building_id: String) -> RestaurantExpansionBuildingData:
	if building_id.strip_edges() != building_id or building_id.is_empty():
		return null
	for building in buildings:
		if building != null and building.building_id == building_id:
			return building.duplicate(true) as RestaurantExpansionBuildingData
	return null


func get_buildings_for_business_level(
	business_level: int
) -> Array[RestaurantExpansionBuildingData]:
	var result: Array[RestaurantExpansionBuildingData] = []
	if business_level < 1:
		return result
	var sorted_buildings: Array[RestaurantExpansionBuildingData] = []
	for building in buildings:
		if building != null:
			sorted_buildings.append(building)
	sorted_buildings.sort_custom(_sort_buildings)
	for building in sorted_buildings:
		if building.is_available_at_business_level(business_level):
			result.append(building.duplicate(true) as RestaurantExpansionBuildingData)
	return result


func get_building_ids() -> Array[String]:
	var result: Array[String] = []
	var sorted_buildings: Array[RestaurantExpansionBuildingData] = []
	for building in buildings:
		if building != null:
			sorted_buildings.append(building)
	sorted_buildings.sort_custom(_sort_buildings)
	for building in sorted_buildings:
		result.append(building.building_id)
	return result


func _sort_buildings(
	left: RestaurantExpansionBuildingData,
	right: RestaurantExpansionBuildingData
) -> bool:
	if left.display_order == right.display_order:
		return left.building_id < right.building_id
	return left.display_order < right.display_order
