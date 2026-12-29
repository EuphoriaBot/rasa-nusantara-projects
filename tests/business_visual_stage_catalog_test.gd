extends Node

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)

const EXPECTED_STAGE_IDS: Array[String] = [
	"cart", "motor_cart", "street_food_stall", "food_kiosk", "street_warung",
	"food_truck_hub", "warung", "restaurant", "family_restaurant", "premium_restaurant"
]


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	# Test 1: Both catalog resources are available and internally valid.
	assert(BUSINESS_CATALOG != null)
	assert(VISUAL_CATALOG != null)
	assert(VISUAL_CATALOG.is_valid())
	print("[PASS] Business visual stage catalog initializes with valid resources")

	# Test 2: Every business level has exactly one ordered visual stage.
	assert(VISUAL_CATALOG.get_stage_count() == 10)
	assert(VISUAL_CATALOG.validate_against_business_catalog(BUSINESS_CATALOG).is_empty())
	assert(VISUAL_CATALOG.validate_against_business_catalog(BUSINESS_CATALOG).is_empty())
	print("[PASS] Ten visual stages map one-to-one to business transformation levels")

	# Test 3: Visual IDs remain aligned with the existing business level data.
	for index in range(EXPECTED_STAGE_IDS.size()):
		var stage_data: BusinessVisualStageData = (
			VISUAL_CATALOG.get_stage_data_for_level(index + 1)
		)
		var business_data: BusinessLevelData = (
			BUSINESS_CATALOG.get_level_data(index + 1)
		)
		assert(stage_data != null)
		assert(business_data != null)
		assert(stage_data.visual_stage_id == EXPECTED_STAGE_IDS[index])
		assert(stage_data.visual_stage_id == business_data.visual_stage_id)
		assert(stage_data.display_name == business_data.display_name)
	print("[PASS] Visual stage IDs and names match the business level catalog")

	# Test 4: Each scene instantiates the expected stage root and metadata.
	for index in range(EXPECTED_STAGE_IDS.size()):
		var stage_data: BusinessVisualStageData = (
			VISUAL_CATALOG.get_stage_data_for_level(index + 1)
		)
		var stage_instance: Node = stage_data.scene.instantiate()
		assert(stage_instance is BusinessVisualStage)
		var stage: BusinessVisualStage = stage_instance as BusinessVisualStage
		assert(stage.is_valid())
		assert(stage.visual_stage_id == stage_data.visual_stage_id)
		assert(stage.business_level == stage_data.business_level)
		assert(stage.display_name == stage_data.display_name)
		stage_instance.free()
	print("[PASS] All ten business stage scenes instantiate with matching metadata")

	# Test 5: Every stage supplies customer, station, and employee anchors.
	for stage_data in VISUAL_CATALOG.stages:
		var stage: BusinessVisualStage = (
			stage_data.scene.instantiate() as BusinessVisualStage
		)
		assert(stage.get_customer_entrance_anchor() != null)
		for station_id in BusinessVisualStage.SUPPORTED_STATION_IDS:
			assert(stage.get_station_anchor(station_id) != null)
			assert(stage.get_employee_anchor(station_id) != null)
		stage.free()
	print("[PASS] Every stage contains stable entrance, station, and employee anchors")

	# Test 6: All stages preserve the current customer entrance connection point.
	for stage_data in VISUAL_CATALOG.stages:
		var stage: BusinessVisualStage = (
			stage_data.scene.instantiate() as BusinessVisualStage
		)
		assert(stage.get_customer_entrance_anchor().position == Vector2(0, 215))
		stage.free()
	print("[PASS] Customer entrance anchor remains compatible with the current NPC path")

	# Test 7: The original Level 1 cart scene is retained as the starting business.
	var cart_stage: BusinessVisualStage = (
		VISUAL_CATALOG.get_scene_for_level(1).instantiate() as BusinessVisualStage
	)
	assert(cart_stage.has_node("KioskEnvironment"))
	assert(cart_stage.get_node("KioskEnvironment") is Node2D)
	cart_stage.free()
	print("[PASS] Level 1 reuses the existing kiosk environment without replacing it")

	# Test 8: Stage footprints progress without shrinking.
	var previous_width: float = 0.0
	var previous_height: float = 0.0
	for stage_data in VISUAL_CATALOG.stages:
		var stage: BusinessVisualStage = (
			stage_data.scene.instantiate() as BusinessVisualStage
		)
		assert(stage.footprint_size.x >= previous_width)
		assert(stage.footprint_size.y >= previous_height)
		previous_width = stage.footprint_size.x
		previous_height = stage.footprint_size.y
		stage.free()
	print("[PASS] Business visual footprints expand progressively")

	# Test 9: Lookup methods safely reject unknown IDs and levels.
	assert(VISUAL_CATALOG.get_stage_data_for_level(0) == null)
	assert(VISUAL_CATALOG.get_stage_data_for_level(11) == null)
	assert(VISUAL_CATALOG.get_stage_data_by_id("unknown_stage") == null)
	assert(VISUAL_CATALOG.get_scene_for_level(99) == null)
	assert(VISUAL_CATALOG.get_scene_for_id("street_warung") != null)
	assert(VISUAL_CATALOG.get_stage_data_by_id("street_warung").business_level == 5)
	print("[PASS] Stage lookup by ID and level safely resolves the correct scene")

	# Test 10: Invalid catalogs reject duplicates and skipped levels.
	var invalid_catalog := BusinessVisualStageCatalog.new()
	invalid_catalog.stages = VISUAL_CATALOG.stages.duplicate()
	invalid_catalog.stages[1] = invalid_catalog.stages[0]
	assert(not invalid_catalog.is_valid())

	invalid_catalog = BusinessVisualStageCatalog.new()
	invalid_catalog.stages = VISUAL_CATALOG.stages.duplicate()
	var skipped_data: BusinessVisualStageData = (
		invalid_catalog.stages[1].duplicate(false) as BusinessVisualStageData
	)
	skipped_data.business_level = 3
	invalid_catalog.stages[1] = skipped_data
	assert(not invalid_catalog.is_valid())
	print("[PASS] Duplicate and skipped visual stage entries are rejected")

	# Test 11: Visual catalog cannot silently drift from business progression.
	var mismatched_business_catalog := BusinessLevelCatalog.new()
	mismatched_business_catalog.levels = BUSINESS_CATALOG.get_all_levels()
	mismatched_business_catalog.levels[1].visual_stage_id = "different_stage"
	assert(not VISUAL_CATALOG.validate_against_business_catalog(
		mismatched_business_catalog
	).is_empty())
	print("[PASS] Visual catalog rejects mismatched business progression IDs")

	# Test 12: Stage metadata lookups return isolated data resources.
	var modified_data: BusinessVisualStageData = (
		VISUAL_CATALOG.get_stage_data_for_level(2)
	)
	modified_data.display_name = "Changed Stage"
	var original_data: BusinessVisualStageData = (
		VISUAL_CATALOG.get_stage_data_for_level(2)
	)
	assert(original_data.display_name == "Gerobak Motor")
	print("[PASS] Stage data lookups return isolated Resource copies")

	# Test 13: Invalid stage data is rejected.
	var invalid_data := BusinessVisualStageData.new()
	assert(not invalid_data.is_valid())
	invalid_data.business_level = 1
	invalid_data.visual_stage_id = "cart"
	invalid_data.display_name = "Gerobak Dorong"
	assert(not invalid_data.is_valid())
	invalid_data.scene = VISUAL_CATALOG.get_scene_for_level(1)
	assert(invalid_data.is_valid())
	invalid_data.visual_stage_id = "Bad Stage ID"
	assert(not invalid_data.is_valid())
	print("[PASS] Missing scenes and malformed stage identities are rejected")

	print("[SUCCESS] All BusinessVisualStageCatalog tests passed!")
