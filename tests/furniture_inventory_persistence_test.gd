
extends Node

const CUSTOMER_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCTION_DATA: ProductionUpgradeData = preload(
	"res://data/upgrades/production_equipment.tres"
)
const EMPLOYEE_DATA: EmployeeData = preload(
	"res://data/employees/mas_joko.tres"
)
const FURNITURE_CATALOG: FurnitureCatalog = preload(
	"res://data/furniture/furniture_catalog.tres"
)
const LAYOUT_CATALOG: RestaurantLayoutCatalog = preload(
	"res://data/restaurant_layouts/restaurant_layout_catalog.tres"
)
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)
const VISUAL_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)
const LAYOUT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_system.gd"
)
const OCCUPANCY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_occupancy_system.gd"
)
const PLACEMENT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_placement_system.gd"
)
const INVENTORY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_inventory_system.gd"
)

var _test_path: String = ""
var _passed: int = 0
var _original_economy: Dictionary = {}

var _customer_system: CustomerSystem
var _cooking_system: CookingSystem
var _upgrade_system: UpgradeSystem
var _employee_system: EmployeeSystem

var _visual_controller: Node
var _layout_system: Node
var _occupancy_system: Node
var _placement_system: Node
var _inventory_system: FurnitureInventorySystem

var _session: SaveSession


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_path = "user://furniture_inventory_persistence_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	_original_economy = GameState.capture_economy_progress(
		SaveData.create_default()
	)

	assert(not _original_economy.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))

	_setup_gameplay_dependencies()
	_setup_furniture_dependencies()

	# --------------------------------------------------
	# TEST 1: INITIAL SESSION
	# --------------------------------------------------

	_session = _create_session()

	var start_error: Error = _session.start_session(
		_upgrade_system,
		_employee_system,
		_test_path
	)

	if start_error != OK:
		print("[DEBUG] Initial session failed.")
		print("[DEBUG] Error code: ", start_error)
		print("[DEBUG] Error message: ", error_string(start_error))

		var initial_disk_result: Dictionary = SaveManager.load_game(
			_test_path
		)

		print(
			"[DEBUG] Initial disk load error: ",
			initial_disk_result.get("error")
		)
		print(
			"[DEBUG] Initial disk load message: ",
			initial_disk_result.get("message", "")
		)

	assert(start_error == OK)
	assert(_session.is_active())

	_pass(
		"SaveSession starts before the layout-dependent furniture inventory is available"
	)

	assert(
		_session.attach_furniture_inventory_system(_inventory_system) == OK
	)
	assert(_session.has_furniture_inventory_system())
	assert(
		_session.attach_furniture_inventory_system(_inventory_system)
		== ERR_ALREADY_IN_USE
	)
	_pass(
		"Late inventory attachment restores catalog ownership and connects persistence once"
	)

	# --------------------------------------------------
	# TEST 2: DEFAULT INVENTORY SAVE
	# --------------------------------------------------

	var initial_loaded: Dictionary = SaveManager.load_game(_test_path)

	assert(initial_loaded["error"] == OK)
	assert(
		initial_loaded["data"]["furniture"]["owned_counts"].has(
			"wooden_chair"
		)
	)
	assert(
		initial_loaded["data"]["furniture"]["owned_counts"]["wooden_chair"]
		== 0
	)

	_pass(
		"New game saves include zero-count furniture catalog entries"
	)

	# --------------------------------------------------
	# TEST 3: CAPTURE INVENTORY
	# --------------------------------------------------

	assert(_inventory_system.grant_owned("wooden_chair", 3))

	var captured: Dictionary = _session.capture_progress()

	assert(SaveData.is_valid(captured))
	assert(
		captured["furniture"]["owned_counts"]["wooden_chair"] == 3
	)

	_pass(
		"Captured progression includes the current furniture ownership snapshot"
	)

	# --------------------------------------------------
	# TEST 4: SAVE INVENTORY TO DISK
	# --------------------------------------------------

	assert(_session.save_now() == OK)

	var persisted: Dictionary = SaveManager.load_game(_test_path)

	assert(persisted["error"] == OK)
	assert(
		persisted["data"]["furniture"]["owned_counts"]["wooden_chair"]
		== 3
	)

	_pass(
		"Explicit save writes purchased furniture ownership to disk"
	)

	# --------------------------------------------------
	# TEST 5: CLOSE FIRST SESSION
	# --------------------------------------------------

	_session.queue_free()
	await get_tree().process_frame

	assert(_inventory_system.set_owned_count("wooden_chair", 0))
	assert(_inventory_system.get_owned_count("wooden_chair") == 0)

	# --------------------------------------------------
	# TEST 6: RESTORE INVENTORY IN A NEW SESSION
	# --------------------------------------------------

	_session = _create_session()

	var restart_error: Error = _session.start_session(
		_upgrade_system,
		_employee_system,
		_test_path
	)

	# Detailed diagnostic if the second session cannot restore.
	if restart_error != OK:
		print("")
		print("========================================")
		print("[DEBUG] SECOND SESSION RESTORATION FAILED")
		print("========================================")

		print("[DEBUG] Restart error code: ", restart_error)
		print("[DEBUG] Restart error message: ", error_string(restart_error))

		var restart_disk_result: Dictionary = SaveManager.load_game(
			_test_path
		)

		print(
			"[DEBUG] Disk load error: ",
			restart_disk_result.get("error")
		)
		print(
			"[DEBUG] Disk load message: ",
			restart_disk_result.get("message", "")
		)

		if restart_disk_result.get("error") == OK:
			var restart_snapshot: Dictionary = restart_disk_result["data"]

			var restart_furniture_data: Dictionary = (
				restart_snapshot.get("furniture", {})
			)

			var restart_owned_counts: Dictionary = (
				restart_furniture_data.get("owned_counts", {})
			)

			print(
				"[DEBUG] SaveData valid: ",
				SaveData.is_valid(restart_snapshot)
			)

			print(
				"[DEBUG] Upgrade progress valid: ",
				_upgrade_system.can_restore_upgrade_progress(
					restart_snapshot
				)
			)

			print(
				"[DEBUG] Employee progress valid: ",
				_employee_system.can_restore_employee_progress(
					restart_snapshot
				)
			)

			print(
				"[DEBUG] Furniture inventory valid: ",
				_inventory_system.can_restore_owned_counts(
					restart_owned_counts
				)
			)

			print(
				"[DEBUG] Saved chair count: ",
				restart_owned_counts.get("wooden_chair", -1)
			)

			print(
				"[DEBUG] Current chair count: ",
				_inventory_system.get_owned_count("wooden_chair")
			)

		print("========================================")
		print("")

	# A session can load economy/business progression first. Furniture is
	# restored only after the runtime layout and inventory dependencies exist.
	assert(restart_error == OK)
	assert(_session.is_active())
	assert(_inventory_system.get_owned_count("wooden_chair") == 0)
	assert(
		_session.attach_furniture_inventory_system(_inventory_system) == OK
	)
	assert(_session.has_furniture_inventory_system())

	assert(
		_inventory_system.get_owned_count("wooden_chair") == 3
	)

	assert(
		_inventory_system.get_available_count("wooden_chair") == 3
	)

	_pass(
		"A fresh session restores owned furniture counts after late runtime attachment"
	)

	# --------------------------------------------------
	# TEST 7: UNKNOWN FURNITURE ID
	# --------------------------------------------------

	assert(
		not _inventory_system.can_restore_owned_counts(
			{"unknown_chair": 1}
		)
	)

	_pass(
		"Unknown furniture IDs are rejected during catalog-aware restoration"
	)

	# --------------------------------------------------
	# CLEANUP
	# --------------------------------------------------

	_session.queue_free()
	await get_tree().process_frame

	assert(_inventory_system.set_owned_count("wooden_chair", 0))

	assert(
		GameState.restore_economy_progress(_original_economy)
	)

	_cleanup_test_files()

	print("")
	print(
		"[SUCCESS] All FurnitureInventoryPersistence tests passed! (%d checks)"
		% _passed
	)
	print("")

func _setup_gameplay_dependencies() -> void:
	_customer_system = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(_customer_system)

	# Disable automatic customer arrivals during persistence testing.
	var arrival_timer: Timer = _customer_system.get_node(
		"ArrivalTimer"
	) as Timer

	arrival_timer.stop()

	_cooking_system = CookingSystem.new()
	_cooking_system.customer_system = _customer_system
	add_child(_cooking_system)

	_upgrade_system = UpgradeSystem.new()
	_upgrade_system.cooking_system = _cooking_system
	_upgrade_system.production_data = PRODUCTION_DATA
	add_child(_upgrade_system)

	_employee_system = EmployeeSystem.new()
	_employee_system.employee_data = EMPLOYEE_DATA
	add_child(_employee_system)


func _setup_furniture_dependencies() -> void:
	var environment_root: Node2D = Node2D.new()
	environment_root.name = "FurniturePersistenceEnvironment"
	add_child(environment_root)

	_visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	add_child(_visual_controller)

	assert(
		_visual_controller.setup(
			environment_root,
			VISUAL_CATALOG,
			BUSINESS_CATALOG,
			1
		)
	)

	_layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	add_child(_layout_system)

	assert(
		_layout_system.setup(
			LAYOUT_CATALOG,
			BUSINESS_CATALOG,
			VISUAL_CATALOG,
			_visual_controller,
			1
		)
	)

	_occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new()
	add_child(_occupancy_system)

	assert(
		_occupancy_system.setup(_layout_system)
	)

	_placement_system = PLACEMENT_SYSTEM_SCRIPT.new()
	add_child(_placement_system)

	assert(
		_placement_system.setup(
			FURNITURE_CATALOG,
			_layout_system,
			_occupancy_system
		)
	)

	_inventory_system = INVENTORY_SYSTEM_SCRIPT.new() as FurnitureInventorySystem
	add_child(_inventory_system)

	assert(
		_inventory_system.setup(
			FURNITURE_CATALOG,
			_placement_system
		)
	)


func _create_session() -> SaveSession:
	var session := SaveSession.new()
	session.autosave_interval = 60.0
	add_child(session)
	return session


func _cleanup_test_files() -> void:
	var paths: Array[String] = [
		_test_path,
		_test_path + ".tmp",
		_test_path + ".bak"
	]

	for path in paths:
		if FileAccess.file_exists(path):
			var remove_error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)

			assert(remove_error == OK)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)
