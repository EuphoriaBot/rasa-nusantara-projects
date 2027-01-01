
extends Node

const CUSTOMER_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)

const PRODUCTION_DATA = preload(
	"res://data/upgrades/production_equipment.tres"
)

const EMPLOYEE_DATA = preload(
	"res://data/employees/mas_joko.tres"
)

var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _cooking: CookingSystem

var _upgrade_notifications: int = 0
var _hire_notifications: int = 0

var _test_path: String


func _ready() -> void:
	_test_path = "user://progression_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	_setup_systems()

	var initial_money: int = GameState.get_money()
	var initial_earnings: int = (
		GameState.get_total_earnings()
	)

	var defaults: Dictionary = SaveData.create_default()

	var target_level: int = mini(
		4,
		_upgrade.production_data.max_level
	)

	assert(target_level > 1)

	var employee_id: String = str(
		_employee.employee_data.employee_id
	)

	# Test 1: Initial progression
	assert(_upgrade.get_production_level() == 1)
	assert(not _employee.is_hired())

	print("[PASS] Initial progression state")

	# Listen for real purchase notifications.
	_upgrade.upgrade_purchased.connect(
		_on_upgrade_purchased
	)

	_employee.employee_hired.connect(
		_on_employee_hired
	)

	# Test 2: Upgrade restoration
	var data: Dictionary = defaults.duplicate(true)

	data["upgrades"]["production_equipment"] = (
		target_level
	)

	var restored: bool = (
		_upgrade.restore_upgrade_progress(data)
	)

	assert(restored)

	assert(
		_upgrade.get_production_level()
		== target_level
	)

	print("[PASS] Upgrade level restoration")

	# Test 3: Cooking speed restoration
	var expected_duration: float = (
		CookingSystem.BASE_COOKING_DURATION
		/ _upgrade.get_speed_multiplier()
	)

	assert(
		is_equal_approx(
			_cooking.get_configured_duration(),
			expected_duration
		)
	)

	assert(
		_cooking.get_configured_duration()
		< CookingSystem.BASE_COOKING_DURATION
	)

	print("[PASS] Production speed restoration")

	# Test 4: Employee restoration
	data["employees"]["hired_ids"] = [employee_id]
	data["employees"]["employee_progress"] = {
		employee_id: {"total_experience": 0}
	}

	restored = _employee.restore_employee_progress(
		data
	)

	assert(restored)
	assert(_employee.is_hired())

	print("[PASS] Employee recruitment restoration")

	# Test 5: Automation eligibility
	assert(_employee.is_auto_cooking_unlocked())

	print("[PASS] Automatic production eligibility")

	# Test 6: Economy protection
	assert(GameState.get_money() == initial_money)

	assert(
		GameState.get_total_earnings()
		== initial_earnings
	)

	assert(_upgrade_notifications == 0)
	assert(_hire_notifications == 0)

	print("[PASS] Transaction-free restoration")

	# Test 7: Capture complete progression
	var snapshot: Dictionary = (
		GameState.capture_economy_progress(defaults)
	)

	snapshot = _upgrade.capture_upgrade_progress(
		snapshot
	)

	snapshot = _employee.capture_employee_progress(
		snapshot
	)

	assert(SaveData.is_valid(snapshot))

	assert(
		snapshot["upgrades"]["production_equipment"]
		== target_level
	)

	assert(
		snapshot["employees"]["hired_ids"]
		== [employee_id]
	)

	assert(
		defaults["upgrades"]["production_equipment"]
		== 1
	)

	assert(
		defaults["employees"]["hired_ids"].is_empty()
	)

	print("[PASS] Combined progression capture")

	# Test 8: Save actual progression
	var save_error: Error = SaveManager.save_game(
		snapshot,
		_test_path
	)

	assert(save_error == OK)

	print("[PASS] Progression file saved")

	# Test 9: Reset runtime progression
	restored = _upgrade.restore_upgrade_progress(
		defaults
	)

	assert(restored)

	restored = _employee.restore_employee_progress(
		defaults
	)

	assert(restored)
	assert(_upgrade.get_production_level() == 1)
	assert(not _employee.is_hired())
	assert(not _employee.is_auto_cooking_unlocked())

	assert(
		is_equal_approx(
			_cooking.get_configured_duration(),
			CookingSystem.BASE_COOKING_DURATION
		)
	)

	print("[PASS] Fresh progression simulation")

	# Test 10: Load and restore saved progression
	var loaded: Dictionary = SaveManager.load_game(
		_test_path
	)

	assert(loaded["error"] == OK)

	restored = _upgrade.restore_upgrade_progress(
		loaded["data"]
	)

	assert(restored)

	restored = _employee.restore_employee_progress(
		loaded["data"]
	)

	assert(restored)

	assert(
		_upgrade.get_production_level()
		== target_level
	)

	assert(_employee.is_hired())

	assert(
		is_equal_approx(
			_cooking.get_configured_duration(),
			expected_duration
		)
	)

	print("[PASS] Saved progression restored")

	# Test 11: Repeated restoration
	for i in range(3):
		restored = _upgrade.restore_upgrade_progress(
			loaded["data"]
		)

		assert(restored)

		restored = _employee.restore_employee_progress(
			loaded["data"]
		)

		assert(restored)

	assert(
		_upgrade.get_production_level()
		== target_level
	)

	assert(_employee.is_hired())
	assert(GameState.get_money() == initial_money)

	print("[PASS] Duplicate restoration prevention")

	# Test 12: Invalid upgrade level
	var invalid: Dictionary = snapshot.duplicate(true)

	invalid["upgrades"]["production_equipment"] = (
		_upgrade.production_data.max_level + 1
	)

	restored = _upgrade.restore_upgrade_progress(
		invalid
	)

	assert(not restored)

	assert(
		_upgrade.get_production_level()
		== target_level
	)

	print("[PASS] Maximum upgrade level validation")

	# Test 13: Unknown employee validation
	invalid = snapshot.duplicate(true)

	invalid["employees"]["hired_ids"] = [
		"unknown_employee"
	]

	restored = _employee.restore_employee_progress(
		invalid
	)

	assert(not restored)
	assert(_employee.is_hired())

	print("[PASS] Unknown employee rejection")

	# Test 14: Duplicate employee validation
	invalid = snapshot.duplicate(true)

	invalid["employees"]["hired_ids"] = [
		employee_id,
		employee_id
	]

	restored = _employee.restore_employee_progress(
		invalid
	)

	assert(not restored)
	assert(_employee.is_hired())

	print("[PASS] Duplicate employee rejection")

	# Test 15: Final economy and signal protection
	assert(GameState.get_money() == initial_money)

	assert(
		GameState.get_total_earnings()
		== initial_earnings
	)

	assert(_upgrade_notifications == 0)
	assert(_hire_notifications == 0)

	print("[PASS] Economy and purchase signal protection")

	# Test 16: Cleanup
	_cleanup_test_files()

	assert(not FileAccess.file_exists(_test_path))
	assert(
		not FileAccess.file_exists(_test_path + ".tmp")
	)
	assert(
		not FileAccess.file_exists(_test_path + ".bak")
	)

	print("[PASS] Isolated storage cleanup")

	print(
		"[SUCCESS] All ProgressionPersistence tests passed!"
	)


func _setup_systems() -> void:
	var customer: CustomerSystem = (
		CUSTOMER_SCENE.instantiate()
		as CustomerSystem
	)

	add_child(customer)

	_cooking = CookingSystem.new()
	_cooking.customer_system = customer

	add_child(_cooking)

	_upgrade = UpgradeSystem.new()
	_upgrade.cooking_system = _cooking
	_upgrade.production_data = PRODUCTION_DATA

	add_child(_upgrade)

	_employee = EmployeeSystem.new()
	_employee.employee_data = EMPLOYEE_DATA

	add_child(_employee)


func _on_upgrade_purchased(
	_new_level: int
) -> void:

	_upgrade_notifications += 1


func _on_employee_hired() -> void:
	_hire_notifications += 1


func _cleanup_test_files() -> void:
	var paths: Array[String] = [
		_test_path,
		_test_path + ".tmp",
		_test_path + ".bak"
	]

	for path in paths:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)

			assert(error == OK)
