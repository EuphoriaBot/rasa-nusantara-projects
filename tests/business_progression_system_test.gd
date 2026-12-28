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

var _customer: CustomerSystem
var _cooking: CookingSystem
var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _session: SaveSession
var _progression: BusinessProgressionSystem
var _test_path: String
var _upgrade_signal_count: int = 0
var _last_upgraded_level: int = 0


func _ready() -> void:
	_test_path = "user://business_progression_test_%s_%s.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var original_snapshot: Dictionary = GameState.capture_economy_progress(SaveData.create_default())
	assert(not original_snapshot.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))
	_setup_dependencies()
	await get_tree().process_frame
	await _run_tests()
	_cleanup_test_files()
	if is_instance_valid(_progression): _progression.queue_free()
	if is_instance_valid(_session): _session.queue_free()
	if is_instance_valid(_upgrade): _upgrade.queue_free()
	if is_instance_valid(_cooking): _cooking.queue_free()
	if is_instance_valid(_customer): _customer.queue_free()
	if is_instance_valid(_employee): _employee.queue_free()
	await get_tree().process_frame
	assert(GameState.restore_economy_progress(original_snapshot))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All BusinessProgressionSystem tests passed!")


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


func _create_progression_system() -> bool:
	_progression = BusinessProgressionSystem.new()
	add_child(_progression)
	if not _progression.setup(BUSINESS_CATALOG, _session):
		return false
	_progression.business_level_upgraded.connect(_on_business_level_upgraded)
	return true


func _run_tests() -> void:
	assert(_create_session() == OK)
	assert(_session.is_active())
	assert(_create_progression_system())
	assert(_progression.is_initialized())
	assert(GameState.get_warung_level() == 1)
	print("[PASS] Progression system initializes against the active Save Schema v10 session")

	var preview: Dictionary = _progression.get_upgrade_preview()
	assert(preview["current_level"] == 1)
	assert(preview["current_name"] == "Gerobak Dorong")
	assert(preview["target_level"] == 2)
	assert(preview["target_name"] == "Gerobak Motor")
	assert(preview["upgrade_cost"] == 50000)
	assert(preview["required_total_earnings"] == 100000)
	assert(not preview["can_upgrade"])
	assert(preview["reason"] == BusinessProgressionSystem.REASON_EARNINGS_REQUIREMENT)
	print("[PASS] Upgrade preview exposes Gerobak Motor requirements")

	GameState.add_money(50000)
	assert(not _progression.can_upgrade())
	assert(_progression.get_upgrade_block_reason() == BusinessProgressionSystem.REASON_EARNINGS_REQUIREMENT)
	assert(GameState.get_warung_level() == 1)
	print("[PASS] Lifetime earnings requirement blocks an affordable upgrade")

	GameState.add_money(50000)
	assert(GameState.get_total_earnings() == 100000)
	assert(GameState.get_money() == 100000)
	assert(GameState.spend_money(75000))
	assert(not _progression.can_upgrade())
	assert(_progression.get_upgrade_block_reason() == BusinessProgressionSystem.REASON_INSUFFICIENT_FUNDS)
	assert(GameState.get_warung_level() == 1)
	GameState.add_money(25000)
	assert(_progression.can_upgrade())
	assert(_progression.try_upgrade())
	assert(GameState.get_warung_level() == 2)
	assert(GameState.get_money() == 0)
	assert(_upgrade_signal_count == 1)
	assert(_last_upgraded_level == 2)
	print("[PASS] Level 1 to Level 2 transaction enforces earnings and balance requirements")

	var loaded: Dictionary = SaveManager.load_game(_test_path)
	assert(loaded["error"] == OK)
	assert(loaded["data"]["business"]["level"] == 2)
	assert(loaded["data"]["economy"]["money"] == 0)
	assert(loaded["data"]["economy"]["total_earnings"] == 125000)
	print("[PASS] Business upgrade and economy persist together")

	var before_balance: int = GameState.get_money()
	assert(not _progression.try_upgrade())
	assert(GameState.get_warung_level() == 2)
	assert(GameState.get_money() == before_balance)
	assert(_session.commit_business_level_upgrade(1, 3, 85000, 175000) != OK)
	assert(GameState.get_warung_level() == 2)
	assert(GameState.get_money() == before_balance)
	print("[PASS] Duplicate and skipped-level transactions are rejected")

	_progression.queue_free()
	_progression = null
	_session.queue_free()
	_session = null
	await get_tree().process_frame
	assert(_create_session() == OK)
	assert(GameState.get_warung_level() == 2)
	assert(GameState.get_money() == 0)
	assert(GameState.get_total_earnings() == 125000)
	assert(_create_progression_system())
	print("[PASS] Fresh session restores the committed Level 2 business and balance")

	for target_level in range(3, 11):
		var next_data: BusinessLevelData = BUSINESS_CATALOG.get_level_data(target_level)
		assert(next_data != null)
		var required_balance: int = maxi(0, next_data.upgrade_cost - GameState.get_money())
		var required_earnings: int = maxi(0, next_data.required_total_earnings - GameState.get_total_earnings())
		GameState.add_money(maxi(required_balance, required_earnings))
		var next_preview: Dictionary = _progression.get_upgrade_preview()
		assert(next_preview["target_level"] == target_level)
		assert(next_preview["target_name"] == next_data.display_name)
		assert(_progression.can_upgrade())
		assert(_progression.try_upgrade())
		assert(GameState.get_warung_level() == target_level)
		assert(_last_upgraded_level == target_level)
		var saved: Dictionary = SaveManager.load_game(_test_path)
		assert(saved["error"] == OK)
		assert(saved["data"]["business"]["level"] == target_level)
		assert(saved["data"]["economy"]["money"] == GameState.get_money())
		print("[PASS] Sequential catalog-driven upgrade reaches Level %d (%s)" % [target_level, next_data.display_name])

	assert(GameState.get_warung_level() == 10)
	assert(_progression.is_max_level())
	assert(not _progression.can_upgrade())
	assert(_progression.get_upgrade_block_reason() == BusinessProgressionSystem.REASON_MAX_LEVEL)
	before_balance = GameState.get_money()
	assert(not _progression.try_upgrade())
	assert(GameState.get_warung_level() == 10)
	assert(GameState.get_money() == before_balance)
	print("[PASS] Level 10 is the end of the transformation phase and rejects further upgrades")

	loaded = SaveManager.load_game(_test_path)
	assert(loaded["error"] == OK)
	assert(loaded["data"]["business"]["level"] == 10)
	assert(loaded["data"]["economy"]["money"] == GameState.get_money())
	print("[PASS] Level 10 business progression and economy remain persisted")


func _on_business_level_upgraded(_previous_level: int, new_level: int, _remaining_balance: int) -> void:
	_upgrade_signal_count += 1
	_last_upgraded_level = new_level


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			assert(error == OK)
