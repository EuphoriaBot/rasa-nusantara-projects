extends Node

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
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
const STATION_PANEL_SCENE: PackedScene = preload(
	"res://scenes/ui/production_station_panel.tscn"
)
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]

var _customer: CustomerSystem
var _cooking: CookingSystem
var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _manager: ProductionStationManager
var _session: SaveSession
var _unlock_system: ProductionStationUnlockSystem
var _panel: ProductionStationPanel
var _test_path: String
var _purchase_signal_count: int = 0


func _ready() -> void:
	_test_path = "user://production_station_unlock_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	var original_snapshot: Dictionary = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not original_snapshot.is_empty())

	_setup_dependencies()
	await get_tree().process_frame
	await _run_tests()
	_cleanup_test_files()
	_cleanup_runtime()
	await get_tree().process_frame
	assert(GameState.restore_economy_progress(original_snapshot))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All ProductionStationUnlockSystem tests passed!")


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


func _create_manager() -> ProductionStationManager:
	var manager := ProductionStationManager.new()
	add_child(manager)
	assert(manager.setup(STATION_RESOURCES))
	return manager


func _create_session(manager: ProductionStationManager) -> SaveSession:
	var session := SaveSession.new()
	session.autosave_interval = 3600.0
	add_child(session)
	var error: Error = session.start_session(
		_upgrade,
		_employee,
		_test_path,
		null,
		null,
		null,
		null,
		manager
	)
	assert(error == OK)
	assert(session.is_active())
	return session


func _create_unlock_system(
	manager: ProductionStationManager,
	session: SaveSession
) -> ProductionStationUnlockSystem:
	var system := ProductionStationUnlockSystem.new()
	add_child(system)
	assert(system.setup(manager, BUSINESS_CATALOG, session))
	system.station_purchased.connect(_on_station_purchased)
	return system


func _run_tests() -> void:
	# Start at Level 5 with enough funds for Fryer and Stove.
	var starting_progress: Dictionary = SaveData.create_default()
	starting_progress["business"]["level"] = 5
	starting_progress["economy"]["money"] = 300000
	starting_progress["economy"]["total_earnings"] = 500000
	assert(GameState.restore_economy_progress(starting_progress))

	_manager = _create_manager()
	assert(_manager.get_unlocked_station_ids() == ["drink_counter"])
	_session = _create_session(_manager)
	_unlock_system = _create_unlock_system(_manager, _session)
	print("[PASS] Unlock system initializes with saved Level 5 Warung Tenda business and active station manager")

	# Business level and feature flags independently gate station purchase.
	var fryer_preview: Dictionary = _unlock_system.get_station_preview("fryer")
	var stove_preview: Dictionary = _unlock_system.get_station_preview("stove")
	var boiling_preview: Dictionary = _unlock_system.get_station_preview("boiling_pot")
	var grill_preview: Dictionary = _unlock_system.get_station_preview("grill")
	assert(bool(fryer_preview["can_purchase"]))
	assert(bool(stove_preview["can_purchase"]))
	assert(not bool(boiling_preview["can_purchase"]))
	assert(boiling_preview["reason"] == ProductionStationUnlockSystem.REASON_BUSINESS_LEVEL)
	assert(not bool(grill_preview["can_purchase"]))
	assert(grill_preview["reason"] == ProductionStationUnlockSystem.REASON_BUSINESS_LEVEL)
	assert(int(grill_preview["required_business_level"]) == 7)
	assert(int(grill_preview["unlock_cost"]) == 350000)
	assert(not _unlock_system.can_purchase_station("unknown_station"))
	print("[PASS] Business level and feature requirements gate station purchases")

	# The real runtime panel lists all configured facilities and reflects state.
	_panel = STATION_PANEL_SCENE.instantiate() as ProductionStationPanel
	assert(is_instance_valid(_panel))
	add_child(_panel)
	assert(_panel.configure(_unlock_system))
	_panel.open_panel()
	assert(_panel.visible)
	assert(_panel.get_station_row_count() == 5)
	assert(not _panel.get_station_purchase_button("fryer").disabled)
	assert(_panel.get_station_purchase_button("boiling_pot").disabled)
	assert(_panel.get_station_purchase_button("grill").disabled)
	print("[PASS] Production station panel displays all facilities and purchase eligibility")

	# Purchase is charged exactly once and persisted together with station ownership.
	assert(_unlock_system.try_purchase_station("fryer"))
	assert(_manager.is_station_unlocked("fryer"))
	assert(GameState.get_money() == 225000)
	assert(_purchase_signal_count == 1)
	var saved: Dictionary = SaveManager.load_game(_test_path)
	assert(saved["error"] == OK)
	assert(saved["data"]["stations"]["unlocked_ids"].has("fryer"))
	assert(saved["data"]["economy"]["money"] == 225000)
	print("[PASS] Fryer purchase unlocks the station and atomically saves ownership and balance")

	var balance_before_duplicate: int = GameState.get_money()
	assert(not _unlock_system.try_purchase_station("fryer"))
	assert(GameState.get_money() == balance_before_duplicate)
	assert(_purchase_signal_count == 1)
	print("[PASS] Duplicate station purchase is rejected without charging again")

	assert(_unlock_system.try_purchase_station("stove"))
	assert(_manager.is_station_unlocked("stove"))
	assert(GameState.get_money() == 75000)
	assert(_purchase_signal_count == 2)
	assert(not _unlock_system.try_purchase_station("boiling_pot"))
	assert(GameState.get_money() == 75000)
	print("[PASS] Stove purchase succeeds while Level 7 facilities remain locked before Level 7")

	# Insufficient funds block a station even when its business feature is available.
	var level_seven_progress: Dictionary = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	level_seven_progress["business"]["level"] = 7
	level_seven_progress["economy"]["money"] = 100000
	level_seven_progress["economy"]["total_earnings"] = 1500000
	assert(GameState.restore_economy_progress(level_seven_progress))
	boiling_preview = _unlock_system.get_station_preview("boiling_pot")
	assert(not bool(boiling_preview["can_purchase"]))
	assert(boiling_preview["reason"] == ProductionStationUnlockSystem.REASON_INSUFFICIENT_FUNDS)
	assert(not _unlock_system.try_purchase_station("boiling_pot"))
	assert(GameState.get_money() == 100000)
	print("[PASS] Insufficient balance blocks an otherwise level-eligible station")

	# Sufficient funds at Level 7 allow the Boiling Pot purchase.
	GameState.add_money(200000)
	assert(GameState.get_money() == 300000)
	assert(_unlock_system.can_purchase_station("boiling_pot"))
	assert(_unlock_system.try_purchase_station("boiling_pot"))
	assert(_manager.is_station_unlocked("boiling_pot"))
	assert(GameState.get_money() == 50000)
	assert(_purchase_signal_count == 3)
	print("[PASS] Level 7 Boiling Pot purchase uses the catalog cost and feature requirement")

	# Grill is a separate Level 7 facility and requires its own purchase.
	GameState.add_money(350000)
	grill_preview = _unlock_system.get_station_preview("grill")
	assert(bool(grill_preview["can_purchase"]))
	assert(_unlock_system.try_purchase_station("grill"))
	assert(_manager.is_station_unlocked("grill"))
	assert(GameState.get_money() == 50000)
	assert(_purchase_signal_count == 4)
	print("[PASS] Level 7 Grill purchase unlocks the separate grilling facility")

	# Save ownership is restored into a fresh station manager/session.
	saved = SaveManager.load_game(_test_path)
	assert(saved["error"] == OK)
	var saved_station_ids: Array = saved["data"]["stations"]["unlocked_ids"]
	assert(saved_station_ids.has("drink_counter"))
	assert(saved_station_ids.has("fryer"))
	assert(saved_station_ids.has("stove"))
	assert(saved_station_ids.has("boiling_pot"))
	assert(saved_station_ids.has("grill"))
	assert(saved["data"]["business"]["level"] == 7)
	assert(saved["data"]["economy"]["money"] == 50000)
	print("[PASS] All purchased production stations are written to the current SaveData schema")

	_panel.close_panel()
	_panel.queue_free()
	_unlock_system.queue_free()
	_session.queue_free()
	_manager.queue_free()
	await get_tree().process_frame

	assert(GameState.restore_economy_progress(SaveData.create_default()))
	_manager = _create_manager()
	_session = _create_session(_manager)
	assert(GameState.get_warung_level() == 7)
	assert(GameState.get_money() == 50000)
	assert(_manager.is_station_unlocked("drink_counter"))
	assert(_manager.is_station_unlocked("fryer"))
	assert(_manager.is_station_unlocked("stove"))
	assert(_manager.is_station_unlocked("boiling_pot"))
	assert(_manager.is_station_unlocked("grill"))
	print("[PASS] Fresh session restores purchased station ownership and business economy")


func _on_station_purchased(
	_station_id: String,
	_price: int,
	_remaining_balance: int
) -> void:
	_purchase_signal_count += 1


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)
			assert(error == OK)


func _cleanup_runtime() -> void:
	for node in [
		_panel,
		_unlock_system,
		_session,
		_manager,
		_employee,
		_upgrade,
		_cooking,
		_customer
	]:
		if is_instance_valid(node):
			node.queue_free()
