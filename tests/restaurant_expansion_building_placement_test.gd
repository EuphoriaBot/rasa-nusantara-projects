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
const GRID_DATA: RestaurantExpansionGridData = preload(
	"res://data/expansion/restaurant_expansion_grid.tres"
)
const BUILDING_CATALOG: RestaurantExpansionBuildingCatalog = preload(
	"res://data/expansion/restaurant_expansion_building_catalog.tres"
)
const BUILDING_PANEL_SCENE: PackedScene = preload(
	"res://scenes/ui/restaurant_expansion_building_panel.tscn"
)

var _customer: CustomerSystem
var _cooking: CookingSystem
var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _session: SaveSession
var _property_root: Node2D
var _expansion_system: RestaurantExpansionSystem
var _building_system: RestaurantExpansionBuildingSystem
var _renderer: RestaurantExpansionBuildingRenderer
var _panel: RestaurantExpansionBuildingPanel
var _test_path: String
var _original_economy: Dictionary = {}


func _ready() -> void:
	_test_path = "user://restaurant_expansion_building_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	assert(not _original_economy.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))

	var invalid_system := RestaurantExpansionBuildingSystem.new()
	add_child(invalid_system)
	assert(not invalid_system.setup(null, null))
	invalid_system.queue_free()
	print("[PASS] Expansion building setup rejects missing dependencies")

	assert(BUILDING_CATALOG.is_valid())
	assert(BUILDING_CATALOG.get_building_count() == 8)
	assert(BUILDING_CATALOG.get_building_ids().size() == 8)
	assert(BUILDING_CATALOG.get_buildings_for_business_level(7).size() == 6)
	print("[PASS] Building catalog exposes eight valid land-compatible building types")

	_setup_dependencies()
	var starting_progress: Dictionary = SaveData.create_default()
	starting_progress["business"]["level"] = 7
	starting_progress["economy"]["money"] = 8000000
	starting_progress["economy"]["total_earnings"] = 12000000
	assert(GameState.restore_economy_progress(starting_progress))
	assert(_create_session() == OK)
	assert(_session.save_now() == OK)
	assert(_create_expansion_runtime())
	assert(_session.attach_restaurant_expansion_system(_expansion_system) == OK)

	# Prepare three owned expansion chunks with compatible land types.
	assert(_session.commit_expansion_chunk_purchase(
		Vector2i(4, 0),
		"dining_area",
		250000
	) == OK)
	assert(_session.commit_expansion_chunk_purchase(
		Vector2i(5, 0),
		"dining_area",
		275000
	) == OK)
	assert(_session.commit_expansion_chunk_purchase(
		Vector2i(4, 1),
		"garden",
		200000
	) == OK)

	assert(_create_building_system())
	assert(_session.attach_restaurant_expansion_building_system(_building_system) == OK)
	assert(_session.has_restaurant_expansion_building_system())
	assert(not _building_system.setup(BUILDING_CATALOG, _expansion_system))
	print("[PASS] Building placement initializes only after expansion ownership and persistence are attached")

	_panel = BUILDING_PANEL_SCENE.instantiate() as RestaurantExpansionBuildingPanel
	add_child(_panel)
	assert(_panel.setup(_building_system))
	_panel.open_panel()
	assert(_panel.is_open())
	assert(_panel.get_building_button_count() == 6)
	_panel.close_panel()
	assert(not _panel.is_open())
	print("[PASS] Building panel lists level-available buildings and closes safely")

	_renderer = RestaurantExpansionBuildingRenderer.new()
	add_child(_renderer)
	assert(_renderer.setup(_building_system, _expansion_system, _session))
	_renderer.set_active(true)
	assert(_renderer.is_active())
	_renderer.set_active(false)
	assert(not _renderer.is_active())
	print("[PASS] Building renderer initializes and can be safely enabled or disabled")

	# Business-level restrictions are applied before the player selects a building.
	assert(not _building_system.select_building("parking_lot"))
	assert(not _building_system.select_building("regional_pavilion"))
	print("[PASS] Level-locked buildings cannot be selected")

	# Buildings must be placed only on owned land with a matching land type.
	assert(_building_system.select_building("kitchen_annex"))
	var garden_world: Vector2 = _expansion_system.chunk_cell_to_world(
		Vector2i(4, 1),
		Vector2i(2, 2)
	)
	assert(not _building_system.update_preview_world_position(garden_world))
	var preview: Dictionary = _building_system.get_preview_state()
	assert(preview.get("reason", "") == RestaurantExpansionBuildingSystem.REASON_WRONG_LAND_TYPE)

	assert(_building_system.select_building("dining_hall"))
	var unowned_world: Vector2 = _expansion_system.chunk_cell_to_world(
		Vector2i(8, 0),
		Vector2i(2, 2)
	)
	assert(not _building_system.update_preview_world_position(unowned_world))
	preview = _building_system.get_preview_state()
	assert(preview.get("reason", "") == RestaurantExpansionBuildingSystem.REASON_NO_OWNED_CHUNK)

	var out_of_bounds_world: Vector2 = _expansion_system.chunk_cell_to_world(
		Vector2i(5, 0),
		Vector2i(10, 10)
	)
	assert(not _building_system.update_preview_world_position(out_of_bounds_world))
	preview = _building_system.get_preview_state()
	assert(preview.get("reason", "") == RestaurantExpansionBuildingSystem.REASON_OUT_OF_BOUNDS)
	print("[PASS] Placement rejects unowned chunks, mismatched land types, and out-of-bounds footprints")

	# Place a dining hall in the first owned dining chunk.
	var first_world: Vector2 = _expansion_system.chunk_cell_to_world(
		Vector2i(4, 0),
		Vector2i(2, 2)
	)
	assert(_building_system.update_preview_world_position(first_world))
	preview = _building_system.get_preview_state()
	assert(bool(preview.get("is_valid", false)))
	assert(preview.get("footprint_cells") == Vector2i(12, 10))
	var first_record: Dictionary = (
		_building_system.create_placement_record_at_world_position(first_world)
	)
	assert(not first_record.is_empty())
	var tampered_record: Dictionary = first_record.duplicate(true)
	tampered_record["purchase_cost"] = int(tampered_record["purchase_cost"]) + 1
	assert(not _building_system.can_register_placement(tampered_record))
	tampered_record = first_record.duplicate(true)
	tampered_record["footprint_x"] = 11
	assert(not _building_system.can_register_placement(tampered_record))
	print("[PASS] New placements must match the current catalog price and footprint")
	var balance_before_first: int = GameState.get_money()
	assert(_session.commit_restaurant_expansion_building_placement(
		first_record,
		int(first_record.get("purchase_cost", 0))
	) == OK)
	assert(GameState.get_money() == balance_before_first - 1500000)
	assert(_building_system.get_placement_count() == 1)
	assert(_building_system.get_occupied_cell_count() == 120)
	assert(_building_system.has_placement(str(first_record["placement_id"])))
	print("[PASS] Valid building placement charges once and registers its complete footprint")

	# Existing occupancy blocks a second building from overlapping the first.
	assert(_building_system.select_building("dining_hall"))
	assert(not _building_system.update_preview_world_position(first_world))
	preview = _building_system.get_preview_state()
	assert(preview.get("reason", "") == RestaurantExpansionBuildingSystem.REASON_OCCUPIED)
	assert(not _building_system.register_placement(first_record))
	print("[PASS] Occupied footprints and duplicate placement identities are rejected")

	# Rotation swaps the footprint dimensions and remains constrained to one chunk.
	assert(_building_system.select_building("dining_hall"))
	assert(_building_system.rotate_selected(true))
	assert(_building_system.get_selected_rotation_degrees() == 90)
	var rotated_world: Vector2 = _expansion_system.chunk_cell_to_world(
		Vector2i(5, 0),
		Vector2i(0, 0)
	)
	assert(_building_system.update_preview_world_position(rotated_world))
	preview = _building_system.get_preview_state()
	assert(preview.get("footprint_cells") == Vector2i(10, 12))
	var rotated_record: Dictionary = (
		_building_system.create_placement_record_at_world_position(rotated_world)
	)
	assert(not rotated_record.is_empty())
	assert(_session.commit_restaurant_expansion_building_placement(
		rotated_record,
		int(rotated_record.get("purchase_cost", 0))
	) == OK)
	assert(_building_system.get_placement_count() == 2)
	print("[PASS] Rotation changes the building footprint and a rotated building can be placed")

	# A garden building must match the purchased garden chunk.
	assert(_building_system.select_building("tropical_garden"))
	var garden_place_world: Vector2 = _expansion_system.chunk_cell_to_world(
		Vector2i(4, 1),
		Vector2i(2, 2)
	)
	assert(_building_system.update_preview_world_position(garden_place_world))
	var garden_record: Dictionary = (
		_building_system.create_placement_record_at_world_position(garden_place_world)
	)
	assert(not garden_record.is_empty())
	assert(_session.commit_restaurant_expansion_building_placement(
		garden_record,
		int(garden_record.get("purchase_cost", 0))
	) == OK)
	assert(_building_system.get_placement_count() == 3)
	print("[PASS] Building placement enforces land-type compatibility")

	# Historical manual placements remain persisted, but the current automatic
	# connected-property presentation must not show their obsolete detached art.
	assert(not _renderer.are_legacy_placements_visible())
	_renderer.set_legacy_placements_visible(false)
	assert(not _renderer.are_legacy_placements_visible())
	assert(_building_system.get_placement_count() == 3)
	assert(_building_system.has_placement(str(first_record["placement_id"])))
	assert(_building_system.has_placement(str(rotated_record["placement_id"])))
	assert(_building_system.has_placement(str(garden_record["placement_id"])))
	print("[PASS] Legacy detached building visuals stay hidden without deleting historical placement records")

	# The authoritative JSON snapshot must contain both building records and economy changes.
	var disk_result: Dictionary = SaveManager.load_game(_test_path)
	assert(disk_result.get("error", ERR_FILE_NOT_FOUND) == OK)
	var saved_records: Array = disk_result["data"]["restaurant_expansion_buildings"]["records"]
	assert(saved_records.size() == 3)
	assert(int(disk_result["data"]["economy"]["money"]) == GameState.get_money())
	print("[PASS] Building placements and their purchase costs persist in the same save snapshot")

	# Invalid snapshot restore must not replace the valid active placement state.
	var active_snapshot: Dictionary = _building_system.create_snapshot()
	var invalid_snapshot: Dictionary = active_snapshot.duplicate(true)
	invalid_snapshot["records"].append(invalid_snapshot["records"][0].duplicate(true))
	assert(not _building_system.restore_snapshot(invalid_snapshot))
	assert(_building_system.create_snapshot() == active_snapshot)
	print("[PASS] Invalid building snapshots are rejected without replacing active placements")

	# Existing buildings are historical purchases. Catalog price/footprint balance
	# changes must not invalidate an otherwise safe, owned, non-overlapping save.
	var rebalanced_snapshot: Dictionary = active_snapshot.duplicate(true)
	var historical_record: Dictionary = rebalanced_snapshot["records"][0]
	historical_record["footprint_x"] = 11
	historical_record["purchase_cost"] = 1350000
	assert(_building_system.restore_snapshot(rebalanced_snapshot))
	assert(_building_system.get_placement_count() == 3)
	assert(_building_system.get_placement(str(historical_record["placement_id"]))["purchase_cost"] == 1350000)
	assert(_building_system.restore_snapshot(active_snapshot))
	print("[PASS] Historical building placements survive future catalog price and footprint changes")

	# A separate land chunk is reserved for the failed-save rollback test.
	GameState.add_money(1000000)
	assert(_session.save_now() == OK)
	assert(_session.commit_expansion_chunk_purchase(
		Vector2i(6, 0),
		"dining_area",
		325000
	) == OK)
	assert(_building_system.select_building("dining_hall"))
	var rollback_world: Vector2 = _expansion_system.chunk_cell_to_world(
		Vector2i(6, 0),
		Vector2i(1, 1)
	)
	assert(_building_system.update_preview_world_position(rollback_world))
	var rollback_record: Dictionary = (
		_building_system.create_placement_record_at_world_position(rollback_world)
	)
	assert(not rollback_record.is_empty())
	var rollback_balance: int = GameState.get_money()
	var rollback_count: int = _building_system.get_placement_count()
	var valid_save_path: String = _test_path
	_session._save_path = "user://missing_expansion_building_directory_%s/save.json" % OS.get_process_id()
	var rollback_error: Error = _session.commit_restaurant_expansion_building_placement(
		rollback_record,
		int(rollback_record.get("purchase_cost", 0))
	)
	assert(rollback_error != OK)
	assert(GameState.get_money() == rollback_balance)
	assert(_building_system.get_placement_count() == rollback_count)
	assert(not _building_system.has_placement(str(rollback_record["placement_id"])))
	_session._save_path = valid_save_path
	print("[PASS] Failed building save rolls back both the purchase cost and placement occupancy")

	# Fresh runtime and SaveSession must restore the land/building relationship.
	var expected_balance: int = GameState.get_money()
	var expected_building_count: int = _building_system.get_placement_count()
	_free_runtime_nodes()
	await get_tree().process_frame

	assert(_create_session() == OK)
	assert(GameState.get_money() == expected_balance)
	assert(GameState.get_warung_level() == 7)
	assert(_create_expansion_runtime())
	assert(_session.attach_restaurant_expansion_system(_expansion_system) == OK)
	assert(_expansion_system.get_expansion_chunk_count() == 4)
	assert(_create_building_system())
	assert(_session.attach_restaurant_expansion_building_system(_building_system) == OK)
	assert(_building_system.get_placement_count() == expected_building_count)
	assert(_building_system.has_placement(str(first_record["placement_id"])))
	assert(_building_system.has_placement(str(rotated_record["placement_id"])))
	assert(_building_system.has_placement(str(garden_record["placement_id"])))
	_renderer = RestaurantExpansionBuildingRenderer.new()
	add_child(_renderer)
	assert(_renderer.setup(_building_system, _expansion_system, _session))
	assert(_renderer.is_initialized())
	assert(_renderer.get_preview_state().is_empty() == false)
	print("[PASS] Placed buildings, occupied cells, land ownership, and balance restore in a fresh session")
	print("[PASS] Expansion building renderer reattaches to the restored placements")

	_cleanup_runtime()
	await get_tree().process_frame
	assert(GameState.restore_economy_progress(_original_economy))
	_cleanup_test_files()
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All RestaurantExpansionBuildingPlacement tests passed!")


func _setup_dependencies() -> void:
	_customer = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(_customer)
	_cooking = CookingSystem.new()
	_cooking.customer_system = _customer
	add_child(_cooking)
	_upgrade = UpgradeSystem.new()
	_upgrade.cooking_system = _cooking
	_upgrade.production_data = PRODUCTION_DATA
	add_child(_upgrade)
	_employee = EmployeeSystem.new()
	_employee.employee_data = EMPLOYEE_DATA
	add_child(_employee)


func _create_session() -> Error:
	_session = SaveSession.new()
	_session.autosave_interval = 3600.0
	add_child(_session)
	return _session.start_session(_upgrade, _employee, _test_path)


func _create_expansion_runtime() -> bool:
	_property_root = Node2D.new()
	_property_root.position = Vector2(160.0, 96.0)
	_property_root.rotation = deg_to_rad(7.0)
	add_child(_property_root)
	_expansion_system = RestaurantExpansionSystem.new()
	add_child(_expansion_system)
	return _expansion_system.setup(GRID_DATA, _property_root)


func _create_building_system() -> bool:
	_building_system = RestaurantExpansionBuildingSystem.new()
	add_child(_building_system)
	return _building_system.setup(BUILDING_CATALOG, _expansion_system)


func _free_runtime_nodes() -> void:
	if is_instance_valid(_panel):
		_panel.queue_free()
		_panel = null
	if is_instance_valid(_renderer):
		_renderer.queue_free()
		_renderer = null
	if is_instance_valid(_building_system):
		_building_system.queue_free()
		_building_system = null
	if is_instance_valid(_session):
		_session.queue_free()
		_session = null
	if is_instance_valid(_expansion_system):
		_expansion_system.queue_free()
		_expansion_system = null
	if is_instance_valid(_property_root):
		_property_root.queue_free()
		_property_root = null


func _cleanup_runtime() -> void:
	_free_runtime_nodes()
	if is_instance_valid(_upgrade):
		_upgrade.queue_free()
	if is_instance_valid(_employee):
		_employee.queue_free()
	if is_instance_valid(_cooking):
		_cooking.queue_free()
	if is_instance_valid(_customer):
		_customer.queue_free()


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var remove_error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)
			assert(remove_error == OK)
