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
const LAND_CATALOG: RestaurantExpansionLandCatalog = preload(
	"res://data/expansion/restaurant_expansion_land_catalog.tres"
)
const PURCHASE_PANEL_SCENE: PackedScene = preload(
	"res://scenes/ui/restaurant_expansion_purchase_panel.tscn"
)

var _customer: CustomerSystem
var _cooking: CookingSystem
var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _session: SaveSession
var _expansion_root: Node2D
var _expansion_system: RestaurantExpansionSystem
var _purchase_system: RestaurantExpansionPurchaseSystem
var _test_path: String
var _purchase_success_count: int = 0
var _purchase_rejection_count: int = 0
var _original_economy: Dictionary = {}


func _ready() -> void:
	_test_path = "user://restaurant_expansion_purchase_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	assert(not _original_economy.is_empty())
	var starting_progress: Dictionary = SaveData.create_default()
	starting_progress["business"]["level"] = 7
	assert(GameState.restore_economy_progress(starting_progress))
	_setup_dependencies()
	assert(LAND_CATALOG.is_valid())
	assert(LAND_CATALOG.get_chunk_types().size() == 8)
	print("[PASS] Expansion land catalog exposes eight valid area types")

	assert(_create_session() == OK)
	assert(_create_expansion_runtime())
	assert(_session.attach_restaurant_expansion_system(_expansion_system) == OK)
	assert(_session.has_restaurant_expansion_system())
	assert(_create_purchase_system())
	_purchase_system.purchase_succeeded.connect(_on_purchase_succeeded)
	_purchase_system.purchase_rejected.connect(_on_purchase_rejected)
	print("[PASS] Purchase system initializes only after expansion persistence is attached")

	var purchase_panel: RestaurantExpansionPurchasePanel = (
		PURCHASE_PANEL_SCENE.instantiate() as RestaurantExpansionPurchasePanel
	)
	add_child(purchase_panel)
	assert(purchase_panel.setup(_purchase_system))
	purchase_panel.open_for_chunk(Vector2i(4, 0))
	assert(purchase_panel.is_open())
	assert(purchase_panel.get_selected_coordinate() == Vector2i(4, 0))
	assert(int(purchase_panel.get_current_quote().get("cost", 0)) == 250000)
	purchase_panel.close_panel()
	assert(not purchase_panel.is_open())
	purchase_panel.queue_free()
	print("[PASS] Purchase panel opens for a preview chunk, displays its quote, and closes safely")

	# Insufficient funds, business-level requirements, and structural rules are previews only.
	var quote: Dictionary = _purchase_system.get_purchase_quote(Vector2i(4, 0), "dining_area")
	assert(not bool(quote.get("can_purchase", true)))
	assert(quote.get("reason", "") == RestaurantExpansionPurchaseSystem.REASON_INSUFFICIENT_FUNDS)
	assert(not _purchase_system.try_purchase_chunk(Vector2i(4, 0), "dining_area"))
	assert(GameState.get_money() == 0)
	assert(_expansion_system.get_expansion_chunk_count() == 0)
	print("[PASS] Insufficient balance rejects purchase without changing money or ownership")

	quote = _purchase_system.get_purchase_quote(Vector2i(4, 0), "regional_pavilion")
	assert(not bool(quote.get("can_purchase", true)))
	assert(quote.get("reason", "") == RestaurantExpansionPurchaseSystem.REASON_BUSINESS_LEVEL)
	quote = _purchase_system.get_purchase_quote(Vector2i(10, 10), "garden")
	assert(not bool(quote.get("can_purchase", true)))
	assert(quote.get("reason", "") == RestaurantExpansionPurchaseSystem.REASON_DISCONNECTED)
	quote = _purchase_system.get_purchase_quote(Vector2i(0, 0), "garden")
	assert(quote.get("reason", "") == RestaurantExpansionPurchaseSystem.REASON_CORE_PROPERTY)
	print("[PASS] Business-level, disconnected, and core-property purchase restrictions are enforced")

	# First adjacent chunk: base cost only.
	GameState.add_money(1000000)
	quote = _purchase_system.get_purchase_quote(Vector2i(4, 0), "dining_area")
	assert(bool(quote.get("can_purchase", false)))
	assert(int(quote.get("distance_from_core", -1)) == 1)
	assert(int(quote.get("cost", 0)) == 250000)
	assert(_purchase_system.try_purchase_chunk(Vector2i(4, 0), "dining_area"))
	assert(GameState.get_money() == 750000)
	assert(_expansion_system.has_expansion_chunk(Vector2i(4, 0)))
	assert(_purchase_success_count == 1)
	print("[PASS] First adjacent land purchase charges the catalog price exactly once")

	var disk_result: Dictionary = SaveManager.load_game(_test_path)
	assert(disk_result["error"] == OK)
	var saved_records: Array = disk_result["data"]["restaurant_expansion"]["records"]
	assert(saved_records.size() == 1)
	assert(saved_records[0]["chunk_id"] == "expansion_p4_p0")
	assert(int(saved_records[0]["purchase_cost"]) == 250000)
	assert(int(disk_result["data"]["economy"]["money"]) == 750000)
	print("[PASS] Land ownership and economy are committed to the same save snapshot")

	# Extremely large but individually valid catalog values must not overflow
	# the purchase quote's integer cost calculation.
	var oversized_catalog: RestaurantExpansionLandCatalog = (
		LAND_CATALOG.duplicate(true) as RestaurantExpansionLandCatalog
	)
	var oversized_entries: Dictionary = oversized_catalog.entries.duplicate(true)
	var oversized_dining: Dictionary = oversized_entries["dining_area"].duplicate(true)
	oversized_dining["base_cost"] = SaveData.MAX_SAFE_INTEGER
	oversized_dining["distance_surcharge"] = 1
	oversized_entries["dining_area"] = oversized_dining
	oversized_catalog.entries = oversized_entries
	var oversized_purchase_system := RestaurantExpansionPurchaseSystem.new()
	add_child(oversized_purchase_system)
	assert(oversized_purchase_system.setup(_expansion_system, oversized_catalog, _session))
	var oversized_quote: Dictionary = oversized_purchase_system.get_purchase_quote(
		Vector2i(5, 0),
		"dining_area"
	)
	assert(oversized_quote.get("reason", "") == RestaurantExpansionPurchaseSystem.REASON_TRANSACTION_FAILED)
	oversized_purchase_system.queue_free()
	print("[PASS] Purchase price calculation rejects overflow beyond the safe JSON integer range")

	# Duplicate purchase cannot charge again.
	quote = _purchase_system.get_purchase_quote(Vector2i(4, 0), "dining_area")
	assert(not bool(quote.get("can_purchase", true)))
	assert(quote.get("reason", "") == RestaurantExpansionPurchaseSystem.REASON_ALREADY_OWNED)
	assert(not _purchase_system.try_purchase_chunk(Vector2i(4, 0), "dining_area"))
	assert(GameState.get_money() == 750000)
	print("[PASS] Duplicate land purchase is rejected without a second charge")

	# A farther chunk costs more due to distance and previously-owned land.
	quote = _purchase_system.get_purchase_quote(Vector2i(5, 0), "kitchen")
	assert(bool(quote.get("can_purchase", false)))
	assert(int(quote.get("distance_from_core", -1)) == 2)
	assert(int(quote.get("cost", 0)) == 575000)
	assert(_purchase_system.try_purchase_chunk(Vector2i(5, 0), "kitchen"))
	assert(GameState.get_money() == 175000)
	assert(_expansion_system.get_expansion_chunk_count() == 2)
	print("[PASS] Distance and owned-land surcharges increase subsequent purchase price")

	# Fresh session restores purchased land and balance.
	_session.queue_free()
	_expansion_system.queue_free()
	_purchase_system.queue_free()
	await get_tree().process_frame
	_session = _create_session_instance()
	assert(_session.start_session(_upgrade, _employee, _test_path) == OK)
	assert(GameState.get_money() == 175000)
	assert(GameState.get_warung_level() == 7)
	assert(_create_expansion_runtime())
	assert(_session.attach_restaurant_expansion_system(_expansion_system) == OK)
	assert(_expansion_system.get_expansion_chunk_count() == 2)
	assert(_expansion_system.has_expansion_chunk(Vector2i(4, 0)))
	assert(_expansion_system.has_expansion_chunk(Vector2i(5, 0)))
	assert(_create_purchase_system())
	print("[PASS] Purchased expansion chunks and balance restore in a fresh session")

	# Force the save path to fail; both money and chunk ownership must roll back.
	GameState.add_money(1000000)
	var previous_balance: int = GameState.get_money()
	var previous_count: int = _expansion_system.get_expansion_chunk_count()
	var valid_path: String = _test_path
	_session._save_path = "user://missing_expansion_purchase_directory_%s/save.json" % OS.get_process_id()
	var purchase_result: bool = _purchase_system.try_purchase_chunk(Vector2i(6, 0), "dining_area")
	assert(not purchase_result)
	assert(GameState.get_money() == previous_balance)
	assert(_expansion_system.get_expansion_chunk_count() == previous_count)
	assert(not _expansion_system.has_expansion_chunk(Vector2i(6, 0)))
	assert(_purchase_rejection_count >= 1)
	_session._save_path = valid_path
	print("[PASS] Failed save rolls back both the purchase cost and claimed land")

	_cleanup_test_files()
	_session.queue_free()
	_expansion_system.queue_free()
	_purchase_system.queue_free()
	_upgrade.queue_free()
	_employee.queue_free()
	_cooking.queue_free()
	_customer.queue_free()
	await get_tree().process_frame
	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All RestaurantExpansionPurchaseSystem tests passed!")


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
	_session = _create_session_instance()
	return _session.start_session(_upgrade, _employee, _test_path)


func _create_session_instance() -> SaveSession:
	var session := SaveSession.new()
	session.autosave_interval = 3600.0
	add_child(session)
	return session


func _create_expansion_runtime() -> bool:
	_expansion_root = Node2D.new()
	add_child(_expansion_root)
	_expansion_system = RestaurantExpansionSystem.new()
	add_child(_expansion_system)
	return _expansion_system.setup(GRID_DATA, _expansion_root)


func _create_purchase_system() -> bool:
	_purchase_system = RestaurantExpansionPurchaseSystem.new()
	add_child(_purchase_system)
	return _purchase_system.setup(_expansion_system, LAND_CATALOG, _session)


func _on_purchase_succeeded(
	_coordinate: Vector2i,
	_chunk_id: String,
	_chunk_type: String,
	_cost: int,
	_remaining_balance: int
) -> void:
	_purchase_success_count += 1


func _on_purchase_rejected(
	_coordinate: Vector2i,
	_chunk_type: String,
	_reason: String
) -> void:
	_purchase_rejection_count += 1


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)
			assert(error == OK)
