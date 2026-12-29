extends Node

const CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)

var _captured_stage_levels: Array[int] = []
var _captured_rejected_levels: Array[int] = []


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	assert(BUSINESS_CATALOG != null and BUSINESS_CATALOG.is_valid())
	assert(VISUAL_CATALOG != null and VISUAL_CATALOG.is_valid())

	var environment_root := Node2D.new()
	environment_root.name = "TestBusinessEnvironment"
	add_child(environment_root)

	var controller = CONTROLLER_SCRIPT.new()
	controller.name = "BusinessVisualStageController"
	add_child(controller)
	controller.stage_changed.connect(_on_stage_changed)
	controller.stage_change_rejected.connect(_on_stage_change_rejected)

	# Test 1: Startup applies the currently saved Level 1 stage.
	assert(controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))
	assert(controller.is_initialized())
	assert(controller.get_active_business_level() == 1)
	assert(controller.get_active_visual_stage_id() == "cart")
	assert(controller.get_active_display_name() == "Gerobak Dorong")
	assert(environment_root.get_child_count() == 1)
	assert(controller.get_active_stage().has_node("KioskEnvironment"))
	print("[PASS] Runtime visual controller starts with the saved Level 1 cart stage")

	# Test 2: The current anchors remain available through the controller API.
	var customer_anchor: Marker2D = controller.get_customer_entrance_anchor()
	assert(customer_anchor != null)
	assert(customer_anchor.position == Vector2(0, 215))
	var drink_employee_anchor: Marker2D = controller.get_employee_anchor(
		"drink_counter"
	)
	assert(drink_employee_anchor != null)
	assert(drink_employee_anchor.position == Vector2(-75, -122))
	assert(controller.get_station_anchor("drink_counter") != null)
	print("[PASS] Level 1 customer, station, and employee anchors remain available")

	# Test 3: Reapplying the active level does not duplicate or replace the scene.
	var original_stage: BusinessVisualStage = controller.get_active_stage()
	assert(controller.apply_business_level(1))
	assert(controller.get_active_stage() == original_stage)
	assert(environment_root.get_child_count() == 1)
	print("[PASS] Reapplying the current level does not create duplicate visual stages")

	# Test 4: All progression levels replace the active scene with the matching stage.
	for level in range(2, 11):
		var previous_stage: BusinessVisualStage = controller.get_active_stage()
		assert(controller.apply_business_level(level))

		var active_stage: BusinessVisualStage = controller.get_active_stage()
		var expected_data: BusinessLevelData = (
			BUSINESS_CATALOG.get_level_data(level)
		)
		assert(active_stage != null)
		assert(active_stage.business_level == level)
		assert(active_stage.visual_stage_id == expected_data.visual_stage_id)
		assert(active_stage.display_name == expected_data.display_name)
		assert(active_stage.get_parent() == environment_root)
		assert(environment_root.get_child_count() == 1)
		assert(previous_stage.get_parent() == null)
		assert(previous_stage.is_queued_for_deletion())
		assert(controller.get_customer_entrance_anchor() != null)
		assert(controller.get_station_anchor("fryer") != null)
		assert(controller.get_employee_anchor("stove") != null)
	print("[PASS] Level 2 through Level 10 apply their matching visual stages independently")

	# Test 5: Expansion levels reuse the Level 10 restaurant without scene replacement.
	var level_ten_stage: BusinessVisualStage = controller.get_active_stage()
	assert(controller.apply_business_level(11))
	assert(controller.apply_business_level(25))
	assert(controller.apply_business_level(50))
	assert(controller.get_active_stage() == level_ten_stage)
	assert(controller.get_active_business_level() == 10)
	assert(environment_root.get_child_count() == 1)
	assert(not controller.apply_business_level(51))
	assert(controller.get_active_stage() == level_ten_stage)
	assert(_captured_rejected_levels == [51])
	print("[PASS] Level 11-50 preserve the same Level 10 restaurant scene; out-of-range levels are rejected")

	# Test 6: Stage change notifications fire once for each successful stage swap.
	assert(_captured_stage_levels == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	print("[PASS] Stage change signal emits once for each applied business level")

	# Test 7: Invalid setup is rejected without adding or replacing environment nodes.
	var invalid_environment_root := Node2D.new()
	invalid_environment_root.name = "InvalidBusinessEnvironment"
	add_child(invalid_environment_root)
	var invalid_controller = CONTROLLER_SCRIPT.new()
	invalid_controller.name = "InvalidBusinessVisualStageController"
	add_child(invalid_controller)
	var invalid_catalog := BusinessVisualStageCatalog.new()
	assert(not invalid_controller.setup(
		invalid_environment_root,
		invalid_catalog,
		BUSINESS_CATALOG,
		1
	))
	assert(invalid_environment_root.get_child_count() == 0)
	print("[PASS] Invalid catalog setup is rejected without partial scene initialization")

	print("[SUCCESS] All BusinessVisualStageController tests passed!")


func _on_stage_changed(
	business_level: int,
	_visual_stage_id: String,
	_display_name: String
) -> void:
	_captured_stage_levels.append(business_level)


func _on_stage_change_rejected(business_level: int, _reason: String) -> void:
	_captured_rejected_levels.append(business_level)
