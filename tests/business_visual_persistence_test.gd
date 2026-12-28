extends Node

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)
const CUSTOMER_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCTION_DATA: ProductionUpgradeData = preload(
	"res://data/upgrades/production_equipment.tres"
)
const EMPLOYEE_DATA: EmployeeData = preload(
	"res://data/employees/mas_joko.tres"
)
const VISUAL_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)

var _test_file_name: String = ""
var _test_path: String = ""
var _original_economy_snapshot: Dictionary = {}

var _runtime_root: Node
var _customer: CustomerSystem
var _cooking: CookingSystem
var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _session: SaveSession
var _progression: BusinessProgressionSystem
var _environment_root: Node2D
var _visual_controller: BusinessVisualStageController

var _last_transition_accepted: bool = false
var _transition_finished_levels: Array[int] = []


func _ready() -> void:
	_test_file_name = "business_visual_persistence_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_test_path = "user://" + _test_file_name

	var defaults: Dictionary = SaveData.create_default()
	_original_economy_snapshot = GameState.capture_economy_progress(defaults)
	assert(not _original_economy_snapshot.is_empty())

	_cleanup_test_files()
	assert(GameState.restore_economy_progress(defaults))

	await _run_tests()
	await _dispose_runtime()
	_cleanup_test_files()

	assert(GameState.restore_economy_progress(_original_economy_snapshot))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All BusinessVisualPersistence tests passed!")


func _run_tests() -> void:
	assert(BUSINESS_CATALOG != null and BUSINESS_CATALOG.is_valid())
	assert(VISUAL_CATALOG != null)
	assert(VISUAL_CATALOG.validate_against_business_catalog(BUSINESS_CATALOG).is_empty())

	# Test 1: A clean profile creates Level 1 and the matching cart visual.
	assert(_create_runtime())
	assert(GameState.get_warung_level() == 1)
	assert(_visual_controller.get_active_business_level() == 1)
	assert(_visual_controller.get_active_visual_stage_id() == "cart")
	assert(_visual_controller.get_active_display_name() == "Gerobak Dorong")
	assert(_environment_root.get_child_count() == 1)
	var initial_save: Dictionary = SaveManager.load_game(_test_path)
	assert(initial_save["error"] == OK)
	assert(int(initial_save["data"]["business"]["level"]) == 1)
	print("[PASS] New game saves Level 1 and initializes the matching cart visual")

	# Keep enough lifetime earnings and balance for all sequential upgrades.
	GameState.add_money(13000000)

	var expected_stage_ids: Dictionary = {
		2: "motor_cart",
		3: "street_food_stall",
		4: "food_kiosk",
		5: "street_warung",
		6: "food_truck_hub",
		7: "warung",
		8: "restaurant",
		9: "family_restaurant",
		10: "premium_restaurant"
	}

	# Test 2: Upgrade through every stage and verify the visual and save together.
	for target_level in range(2, 11):
		_last_transition_accepted = false
		assert(_progression.try_upgrade())
		assert(GameState.get_warung_level() == target_level)
		assert(_last_transition_accepted)

		var transition_succeeded: bool = await _visual_controller.wait_for_transition()
		assert(transition_succeeded)
		assert(not _visual_controller.is_transitioning())
		assert(_visual_controller.get_active_business_level() == target_level)
		assert(
			_visual_controller.get_active_visual_stage_id()
			== str(expected_stage_ids[target_level])
		)
		assert(_environment_root.get_child_count() == 1)

		var saved_progress: Dictionary = SaveManager.load_game(_test_path)
		assert(saved_progress["error"] == OK)
		assert(int(saved_progress["data"]["business"]["level"]) == target_level)
		assert(
			int(saved_progress["data"]["economy"]["money"])
			== GameState.get_money()
		)
		assert(
			int(saved_progress["data"]["economy"]["total_earnings"])
			== GameState.get_total_earnings()
		)
		print(
			"[PASS] Upgrade to Level ",
			target_level,
			" persists the matching visual stage and economy"
		)

		# Simulate a clean process restart after each committed level.
		await _dispose_runtime()
		assert(_create_runtime())
		assert(GameState.get_warung_level() == target_level)
		assert(_visual_controller.get_active_business_level() == target_level)
		assert(
			_visual_controller.get_active_visual_stage_id()
			== str(expected_stage_ids[target_level])
		)
		assert(_environment_root.get_child_count() == 1)
		print(
			"[PASS] Fresh session restores Level ",
			target_level,
			" with the matching business visual"
		)

	# Test 3: Level 10 should have a valid Level 9 backup from the previous committed upgrade.
	var backup_result: Dictionary = SaveManager.load_game(_test_path + ".bak")
	assert(backup_result["error"] == OK)
	assert(int(backup_result["data"]["business"]["level"]) == 9)
	print("[PASS] Previous committed business level is preserved in the save backup")

	# Test 4: Corrupt the primary save and verify recovery selects the valid backup.
	var corrupt_file := FileAccess.open(_test_path, FileAccess.WRITE)
	assert(corrupt_file != null)
	var corrupt_written: bool = corrupt_file.store_string("{ invalid primary save")
	corrupt_file.flush()
	corrupt_file.close()
	assert(corrupt_written)

	await _dispose_runtime()
	assert(_create_runtime())
	assert(GameState.get_warung_level() == 9)
	assert(_visual_controller.get_active_business_level() == 9)
	assert(_visual_controller.get_active_visual_stage_id() == "family_restaurant")
	assert(_visual_controller.get_active_display_name() == "Restoran Keluarga")

	var recovered_primary: Dictionary = SaveManager.load_game(_test_path)
	assert(recovered_primary["error"] == OK)
	assert(int(recovered_primary["data"]["business"]["level"]) == 9)
	print("[PASS] Backup recovery restores Level 9 and its matching family restaurant visual")

	# Test 5: Recovery must not duplicate or leave extra visual stages.
	assert(_visual_controller.get_active_stage() != null)
	assert(_visual_controller.get_active_stage().get_parent() == _environment_root)
	assert(_environment_root.get_child_count() == 1)
	print("[PASS] Recovered business visual initializes exactly one active stage")

	assert(_transition_finished_levels == [2, 3, 4, 5, 6, 7, 8, 9, 10])
	print("[PASS] Transition completion signals fire once per committed upgrade")


func _create_runtime() -> bool:
	if is_instance_valid(_runtime_root):
		return false

	_runtime_root = Node.new()
	_runtime_root.name = "BusinessVisualPersistenceRuntime"
	add_child(_runtime_root)

	_customer = CUSTOMER_SCENE.instantiate() as CustomerSystem
	if _customer == null:
		return false
	_runtime_root.add_child(_customer)

	_cooking = CookingSystem.new()
	_cooking.customer_system = _customer
	_runtime_root.add_child(_cooking)

	_upgrade = UpgradeSystem.new()
	_upgrade.cooking_system = _cooking
	_upgrade.production_data = PRODUCTION_DATA
	_runtime_root.add_child(_upgrade)

	_employee = EmployeeSystem.new()
	_employee.employee_data = EMPLOYEE_DATA
	_runtime_root.add_child(_employee)

	_session = SaveSession.new()
	_session.autosave_interval = 3600.0
	_runtime_root.add_child(_session)

	var session_error: Error = _session.start_session(
		_upgrade,
		_employee,
		_test_path
	)
	if session_error != OK:
		push_error("Business visual persistence test could not start SaveSession.")
		return false

	_progression = BusinessProgressionSystem.new()
	_runtime_root.add_child(_progression)
	if not _progression.setup(BUSINESS_CATALOG, _session):
		push_error("Business visual persistence test could not initialize progression.")
		return false

	_environment_root = Node2D.new()
	_environment_root.name = "Environment"
	_runtime_root.add_child(_environment_root)

	_visual_controller = VISUAL_CONTROLLER_SCRIPT.new() as BusinessVisualStageController
	if _visual_controller == null:
		return false
	_runtime_root.add_child(_visual_controller)

	if not _visual_controller.setup(
		_environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		GameState.get_warung_level()
	):
		push_error("Business visual persistence test could not restore the current stage.")
		return false

	_progression.business_level_upgraded.connect(
		_on_business_level_upgraded
	)
	_visual_controller.transition_finished.connect(
		_on_visual_transition_finished
	)

	return true


func _dispose_runtime() -> void:
	if is_instance_valid(_runtime_root):
		_runtime_root.queue_free()
		await get_tree().process_frame

	_runtime_root = null
	_customer = null
	_cooking = null
	_upgrade = null
	_employee = null
	_session = null
	_progression = null
	_environment_root = null
	_visual_controller = null
	_last_transition_accepted = false


func _on_business_level_upgraded(
	_previous_level: int,
	new_level: int,
	_remaining_balance: int
) -> void:
	_last_transition_accepted = _visual_controller.transition_to_business_level(
		new_level,
		0.01,
		0.01
	)


func _on_visual_transition_finished(
	business_level: int,
	_visual_stage_id: String,
	_display_name: String
) -> void:
	_transition_finished_levels.append(business_level)


func _cleanup_test_files() -> void:
	var paths: Array[String] = [
		_test_path,
		_test_path + ".tmp",
		_test_path + ".bak",
		_test_path + ".recover.tmp"
	]

	for path in paths:
		if path.is_empty() or not FileAccess.file_exists(path):
			continue
		var remove_error: Error = DirAccess.remove_absolute(
			ProjectSettings.globalize_path(path)
		)
		assert(remove_error == OK)

	for file_name in DirAccess.get_files_at("user://"):
		if not file_name.begins_with(_test_file_name + ".corrupt."):
			continue
		var archived_path: String = "user://" + file_name
		var archive_error: Error = DirAccess.remove_absolute(
			ProjectSettings.globalize_path(archived_path)
		)
		assert(archive_error == OK)
