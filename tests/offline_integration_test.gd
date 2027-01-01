
extends Node

# Resources
const CUSTOMER_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)

const PRODUCTION_DATA = preload(
	"res://data/upgrades/production_equipment.tres"
)

const EMPLOYEE_DATA = preload(
	"res://data/employees/mas_joko.tres"
)

const SALES_SCRIPT = preload(
	"res://scripts/systems/sales_system.gd"
)

const BASE_TIMESTAMP: int = 1796450000

# Gameplay systems
var _cooking: CookingSystem
var _employee: EmployeeSystem
var _upgrade: UpgradeSystem


func _ready() -> void:
	var money_before: int = GameState.get_money()

	var earnings_before: int = (
		GameState.get_total_earnings()
	)

	_setup_systems()

	var result: Dictionary

	# Test 1: No employee.
	result = _estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 7200
	)

	assert(result["error"] == OK)
	assert(not result["has_automation"])
	assert(result["completed_orders"] == 0)
	assert(result["earnings"] == 0)

	print("[PASS] Employee requirement integration")

	# Test 2: Restore a recruited employee.
	var snapshot: Dictionary = (
		SaveData.create_default()
	)

	var employee_id: String = str(
		_employee.employee_data.employee_id
	)

	snapshot["employees"]["hired_ids"] = [
		employee_id
	]
	snapshot["employees"]["employee_progress"] = {
		employee_id: {"total_experience": 0}
	}

	var restored: bool = (
		_employee.restore_employee_progress(
			snapshot
		)
	)

	assert(restored)
	assert(_employee.is_auto_cooking_unlocked())

	result = _estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 7200
	)

	assert(result["error"] == OK)
	assert(result["has_automation"])
	assert(result["completed_orders"] > 0)
	assert(result["earnings"] > 0)

	print("[PASS] Employee automation integration")

	# Test 3: Actual gameplay configuration.
	var sale_price: int = (
		SALES_SCRIPT.ICED_TEA_PRICE
	)

	var original_duration: float = (
		_cooking.get_configured_duration()
	)

	assert(result["sale_price"] == sale_price)

	assert(
		is_equal_approx(
			result["cooking_duration"],
			original_duration
		)
	)

	assert(
		is_equal_approx(
			result["arrival_interval"],
			CustomerSystem.ARRIVAL_INTERVAL
		)
	)

	var original_earnings: int = (
		result["earnings"]
	)

	print("[PASS] Gameplay configuration integration")

	# Test 4: Equipment upgrade integration.
	snapshot["upgrades"]["production_equipment"] = 2

	restored = _upgrade.restore_upgrade_progress(
		snapshot
	)

	assert(restored)
	assert(_upgrade.get_production_level() == 2)

	var upgraded_duration: float = (
		_cooking.get_configured_duration()
	)

	assert(upgraded_duration < original_duration)

	result = _estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 7200
	)

	assert(result["error"] == OK)

	assert(
		is_equal_approx(
			result["cooking_duration"],
			upgraded_duration
		)
	)

	print("[PASS] Equipment progression integration")

	# Test 5: Customer demand bottleneck.
	assert(
		upgraded_duration
		<= CustomerSystem.ARRIVAL_INTERVAL
	)

	assert(
		is_equal_approx(
			result["effective_interval"],
			CustomerSystem.ARRIVAL_INTERVAL
		)
	)

	assert(
		result["earnings"] == original_earnings
	)

	print("[PASS] Customer demand bottleneck")

	# Test 6: Slower production.
	_cooking.set_production_speed_multiplier(0.5)

	result = _estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 3600
	)

	assert(result["error"] == OK)

	assert(
		is_equal_approx(
			result["cooking_duration"],
			6.0
		)
	)

	assert(
		is_equal_approx(
			result["effective_interval"],
			6.0
		)
	)

	assert(result["completed_orders"] == 30)

	assert(
		result["earnings"] == 30 * sale_price
	)

	print("[PASS] Production capacity integration")

	# Restore the configured upgrade speed.
	_cooking.set_production_speed_multiplier(
		CookingSystem.BASE_COOKING_DURATION
		/ upgraded_duration
	)

	# Test 7: Maximum offline duration.
	result = _estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 43200
	)

	assert(result["error"] == OK)
	assert(result["duration_status"] == "capped")
	assert(result["elapsed_seconds"] == 43200)
	assert(result["capped_seconds"] == 28800)
	assert(result["was_capped"])

	print("[PASS] Maximum offline duration integration")

	# Test 8: Missing timestamp baseline.
	result = _estimate(
		0,
		BASE_TIMESTAMP
	)

	assert(result["error"] == OK)

	assert(
		result["duration_status"]
		== "no_baseline"
	)

	assert(result["earnings"] == 0)

	print("[PASS] Missing baseline reward prevention")

	# Test 9: Clock rollback.
	result = _estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP - 3600
	)

	assert(result["error"] == OK)
	assert(result["clock_rollback"])
	assert(result["earnings"] == 0)

	print("[PASS] Clock rollback integration")

	# Test 10: Invalid timestamp.
	result = _estimate(
		"invalid_timestamp",
		BASE_TIMESTAMP
	)

	assert(
		result["error"] == ERR_INVALID_PARAMETER
	)

	assert(result["earnings"] == 0)

	print("[PASS] Invalid timestamp protection")

	# Test 11: Missing dependencies.
	result = OfflineEarningsSystem.estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 7200,
		null,
		_cooking
	)

	assert(result["error"] == ERR_UNCONFIGURED)
	assert(result["earnings"] == 0)

	result = OfflineEarningsSystem.estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 7200,
		_employee,
		null
	)

	assert(result["error"] == ERR_UNCONFIGURED)
	assert(result["earnings"] == 0)

	print("[PASS] Dependency validation")

	# Test 12: Repeated estimation and economy isolation.
	var first: Dictionary = _estimate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 7200
	)

	for iteration in range(10):
		var repeated: Dictionary = _estimate(
			BASE_TIMESTAMP,
			BASE_TIMESTAMP + 7200
		)

		assert(first == repeated)

	assert(GameState.get_money() == money_before)

	assert(
		GameState.get_total_earnings()
		== earnings_before
	)

	assert(not _cooking.is_cooking())

	print("[PASS] Deterministic and isolated estimation")

	print(
		"[SUCCESS] All OfflineIntegration tests passed!"
	)


func _setup_systems() -> void:
	var customer: CustomerSystem = (
		CUSTOMER_SCENE.instantiate()
		as CustomerSystem
	)

	add_child(customer)

	# Initialize cooking.
	_cooking = CookingSystem.new()
	_cooking.customer_system = customer

	add_child(_cooking)

	# Initialize equipment upgrades.
	_upgrade = UpgradeSystem.new()
	_upgrade.cooking_system = _cooking
	_upgrade.production_data = PRODUCTION_DATA

	add_child(_upgrade)

	# Initialize employee system.
	_employee = EmployeeSystem.new()
	_employee.employee_data = EMPLOYEE_DATA

	add_child(_employee)


func _estimate(
	saved: Variant,
	current: Variant
) -> Dictionary:

	return OfflineEarningsSystem.estimate(
		saved,
		current,
		_employee,
		_cooking
	)
