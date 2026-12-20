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
	_test_path = "user://business_progression_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	var original_snapshot: Dictionary = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not original_snapshot.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))

	_setup_dependencies()
	await get_tree().process_frame
	await _run_tests()

	_cleanup_test_files()
	if is_instance_valid(_progression):
		_progression.queue_free()
	if is_instance_valid(_session):
		_session.queue_free()
	if is_instance_valid(_upgrade):
		_upgrade.queue_free()
	if is_instance_valid(_cooking):
		_cooking.queue_free()
	if is_instance_valid(_customer):
		_customer.queue_free()
	if is_instance_valid(_employee):
		_employee.queue_free()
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
	return _session.start_session(
		_upgrade,
		_employee,
		_test_path
	)


func _create_progression_system() -> bool:
	_progression = BusinessProgressionSystem.new()
	add_child(_progression)
	if not _progression.setup(BUSINESS_CATALOG, _session):
		return false
	_progression.business_level_upgraded.connect(_on_business_level_upgraded)
	return true


func _run_tests() -> void:
	# Test 1: New session and catalog initialization.
	assert(_create_session() == OK)
	assert(_session.is_active())
	assert(_create_progression_system())
	assert(_progression.is_initialized())
	assert(GameState.get_warung_level() == 1)
	print("[PASS] Progression system initializes against the active save session")

	# Test 2: Preview reflects the next level without changing state.
	var preview: Dictionary = _progression.get_upgrade_preview()
	assert(preview["current_level"] == 1)
	assert(preview["current_name"] == "Gerobak Kecil")
	assert(preview["target_level"] == 2)
	assert(preview["target_name"] == "Warung Tenda")
	assert(preview["upgrade_cost"] == 150000)
	assert(preview["required_total_earnings"] == 300000)
	assert(not preview["can_upgrade"])
	assert(preview["reason"] == BusinessProgressionSystem.REASON_EARNINGS_REQUIREMENT)
	print("[PASS] Upgrade preview exposes the next-level requirements")

	# Test 3: Total-earnings requirement is checked independently of balance.
	GameState.add_money(150000)
	assert(GameState.get_money() == 150000)
	assert(GameState.get_total_earnings() == 150000)
	assert(not _progression.can_upgrade())
	assert(_progression.get_upgrade_block_reason() == BusinessProgressionSystem.REASON_EARNINGS_REQUIREMENT)
	assert(not _progression.try_upgrade())
	assert(GameState.get_money() == 150000)
	assert(GameState.get_warung_level() == 1)
	print("[PASS] Lifetime earnings requirement blocks an otherwise affordable upgrade")

	# Test 4: Current balance is checked separately from lifetime earnings.
	GameState.add_money(150000)
	assert(GameState.get_total_earnings() == 300000)
	assert(GameState.spend_money(200000))
	assert(GameState.get_money() == 100000)
	assert(GameState.get_total_earnings() == 300000)
	assert(not _progression.can_upgrade())
	assert(_progression.get_upgrade_block_reason() == BusinessProgressionSystem.REASON_INSUFFICIENT_FUNDS)
	assert(not _progression.try_upgrade())
	assert(GameState.get_warung_level() == 1)
	assert(GameState.get_money() == 100000)
	print("[PASS] Insufficient current balance blocks upgrade without changing progression")

	# Test 5: Valid Level 1 -> Level 2 purchase.
	GameState.add_money(200000)
	assert(GameState.get_money() == 300000)
	assert(GameState.get_total_earnings() == 500000)
	assert(_progression.can_upgrade())
	assert(_progression.try_upgrade())
	assert(GameState.get_warung_level() == 2)
	assert(GameState.get_money() == 150000)
	assert(GameState.get_total_earnings() == 500000)
	assert(_upgrade_signal_count == 1)
	assert(_last_upgraded_level == 2)
	print("[PASS] Level 1 to Level 2 upgrade charges the correct cost and emits once")

	# Test 6: Business level and economy are committed to the save file.
	var loaded: Dictionary = SaveManager.load_game(_test_path)
	assert(loaded["error"] == OK)
	assert(loaded["data"]["business"]["level"] == 2)
	assert(loaded["data"]["economy"]["money"] == 150000)
	assert(loaded["data"]["economy"]["total_earnings"] == 500000)
	print("[PASS] Business upgrade and economy are persisted together")

	# Test 7: Repeated purchase cannot skip or duplicate a level.
	var before_balance: int = GameState.get_money()
	var before_level: int = GameState.get_warung_level()
	assert(not _progression.try_upgrade())
	assert(GameState.get_warung_level() == before_level)
	assert(GameState.get_money() == before_balance)
	assert(_session.commit_business_level_upgrade(1, 3, 500000, 1000000) != OK)
	assert(GameState.get_warung_level() == before_level)
	assert(GameState.get_money() == before_balance)
	print("[PASS] Duplicate and skipped-level transactions are rejected safely")

	# Test 8: Restart restores the committed business level.
	_progression.queue_free()
	_progression = null
	_session.queue_free()
	_session = null
	await get_tree().process_frame
	assert(_create_session() == OK)
	assert(GameState.get_warung_level() == 2)
	assert(GameState.get_money() == 150000)
	assert(GameState.get_total_earnings() == 500000)
	assert(_create_progression_system())
	print("[PASS] Business level and balance are restored after a fresh session")

	# Test 9: Higher levels use catalog-driven earnings and cost requirements.
	GameState.add_money(500000)
	assert(GameState.get_total_earnings() == 1000000)
	assert(GameState.get_money() == 650000)
	assert(_progression.get_upgrade_preview()["target_level"] == 3)
	assert(_progression.get_upgrade_preview()["upgrade_cost"] == 500000)
	assert(_progression.try_upgrade())
	assert(GameState.get_warung_level() == 3)
	assert(GameState.get_money() == 150000)
	print("[PASS] Level 2 to Level 3 uses the catalog requirements")

	# Test 10: Progression continues sequentially through Levels 4 and 5.
	GameState.add_money(3500000)
	assert(GameState.get_total_earnings() == 4500000)
	assert(GameState.get_money() == 3650000)
	assert(_progression.get_upgrade_preview()["target_level"] == 4)
	assert(_progression.try_upgrade())
	assert(GameState.get_warung_level() == 4)
	assert(GameState.get_money() == 2150000)

	GameState.add_money(8500000)
	assert(GameState.get_total_earnings() == 13000000)
	assert(GameState.get_money() == 10650000)
	assert(_progression.get_upgrade_preview()["target_level"] == 5)
	assert(_progression.try_upgrade())
	assert(GameState.get_warung_level() == 5)
	assert(GameState.get_money() == 5650000)
	print("[PASS] Sequential business upgrades reach Level 5")

	# Test 11: Maximum level cannot be upgraded again.
	assert(_progression.is_max_level())
	assert(not _progression.can_upgrade())
	assert(_progression.get_upgrade_block_reason() == BusinessProgressionSystem.REASON_MAX_LEVEL)
	before_balance = GameState.get_money()
	assert(not _progression.try_upgrade())
	assert(GameState.get_warung_level() == 5)
	assert(GameState.get_money() == before_balance)
	print("[PASS] Maximum business level rejects further upgrades")

	# Test 12: Final level is persisted.
	loaded = SaveManager.load_game(_test_path)
	assert(loaded["error"] == OK)
	assert(loaded["data"]["business"]["level"] == 5)
	assert(loaded["data"]["economy"]["money"] == 5650000)
	assert(loaded["data"]["economy"]["total_earnings"] == 13000000)
	print("[PASS] Final business level and economy remain persisted")


func _on_business_level_upgraded(
	_previous_level: int,
	new_level: int,
	_remaining_balance: int
) -> void:
	_upgrade_signal_count += 1
	_last_upgraded_level = new_level


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)
			assert(error == OK)
