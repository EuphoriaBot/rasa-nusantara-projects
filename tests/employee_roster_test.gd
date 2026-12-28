extends Node

const EMPLOYEE_CATALOG: Array[EmployeeData] = [
	preload("res://data/employees/mas_joko.tres"),
	preload("res://data/employees/mbak_sari.tres"),
	preload("res://data/employees/bang_budi.tres"),
	preload("res://data/employees/mbak_rina.tres"),
	preload("res://data/employees/mas_wayan.tres"),
	preload("res://data/employees/mbak_dewi.tres"),
	preload("res://data/employees/mas_fajar.tres"),
	preload("res://data/employees/mbak_nia.tres")
]
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]

var _original_economy: Dictionary = {}


func _ready() -> void:
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	_run_tests()


func _run_tests() -> void:
	var station_manager := ProductionStationManager.new()
	add_child(station_manager)
	assert(station_manager.setup(STATION_RESOURCES))
	assert(station_manager.restore_unlocked_station_ids(["drink_counter"]))

	var employee := EmployeeSystem.new()
	employee.employee_data = EMPLOYEE_CATALOG[0]
	add_child(employee)
	assert(employee.configure_employee_catalog(EMPLOYEE_CATALOG, BUSINESS_CATALOG))
	assert(employee.setup_station_assignments(station_manager))

	_set_business_progress(1, 1000000)
	assert(employee.get_employee_capacity() == 1)
	assert(employee.get_remaining_employee_capacity() == 1)
	assert(employee.try_hire_employee("mas_joko"))
	assert(employee.get_hired_employee_ids() == ["mas_joko"])
	assert(employee.get_hired_employee_count() == 1)
	assert(employee.get_remaining_employee_capacity() == 0)
	assert(not employee.can_hire_employee("bang_budi"))
	print("[PASS] Level 1 roster capacity is one employee")

	_set_business_progress(5, 1000000)
	assert(employee.get_employee_capacity() == 2)
	assert(station_manager.set_station_unlocked("fryer", true))
	assert(employee.can_hire_employee("bang_budi"))
	assert(employee.try_hire_employee("bang_budi"))
	assert(employee.get_assigned_station_id("bang_budi") == "fryer")
	assert(employee.get_hired_employee_count() == 2)
	assert(not employee.can_recruit_more_employees())
	print("[PASS] Level 5 capacity supports a second employee with a default station")

	_set_business_progress(7, 1000000)
	assert(employee.get_employee_capacity() == 3)
	assert(station_manager.set_station_unlocked("stove", true))
	assert(employee.try_hire_employee("mbak_rina"))
	assert(employee.get_assigned_station_id("mbak_rina") == "stove")
	assert(employee.get_hired_employee_count() == 3)
	print("[PASS] Level 7 capacity supports three employees")

	_set_business_progress(8, 1000000)
	assert(employee.get_employee_capacity() == 5)
	assert(station_manager.set_station_unlocked("boiling_pot", true))
	assert(station_manager.set_station_unlocked("grill", true))
	assert(employee.try_hire_employee("mas_wayan"))
	assert(employee.try_hire_employee("mbak_dewi"))
	assert(employee.get_hired_employee_count() == 5)
	print("[PASS] Level 8 capacity supports five employees")

	_set_business_progress(10, 1000000)
	assert(employee.get_employee_capacity() == 8)
	assert(employee.try_hire_employee("mas_fajar"))
	assert(employee.try_hire_employee("mbak_nia"))
	assert(employee.try_hire_employee("mbak_sari"))
	assert(employee.get_hired_employee_count() == 8)
	assert(employee.get_remaining_employee_capacity() == 0)
	print("[PASS] Level 10 roster expands to support eight employees")

	# Every hired employee is persisted, including independent station duties.
	assert(employee.assign_employee_to_station("mas_fajar", "grill"))
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["business"]["level"] = 10
	snapshot["economy"]["money"] = GameState.get_money()
	snapshot["economy"]["total_earnings"] = GameState.get_total_earnings()
	snapshot["stations"]["unlocked_ids"] = station_manager.get_unlocked_station_ids()
	var captured: Dictionary = employee.capture_employee_progress(snapshot)
	assert(not captured.is_empty())
	assert(captured["employees"]["hired_ids"].size() == 8)
	assert(captured["employees"]["station_assignments"]["bang_budi"] == "fryer")
	assert(captured["employees"]["station_assignments"]["mbak_rina"] == "stove")
	assert(captured["employees"]["station_assignments"]["mas_fajar"] == "grill")
	print("[PASS] Multiple hires and individual station assignments are captured")

	var manager_two := ProductionStationManager.new()
	add_child(manager_two)
	assert(manager_two.setup(STATION_RESOURCES))
	assert(manager_two.restore_unlocked_station_ids(captured["stations"]["unlocked_ids"]))
	var restored_employee := EmployeeSystem.new()
	restored_employee.employee_data = EMPLOYEE_CATALOG[0]
	add_child(restored_employee)
	assert(restored_employee.configure_employee_catalog(EMPLOYEE_CATALOG, BUSINESS_CATALOG))
	assert(restored_employee.restore_employee_progress(captured))
	assert(restored_employee.get_hired_employee_count() == 8)
	assert(restored_employee.setup_station_assignments(manager_two))
	assert(restored_employee.get_assigned_station_id("bang_budi") == "fryer")
	assert(restored_employee.get_assigned_station_id("mbak_rina") == "stove")
	assert(restored_employee.get_assigned_station_id("mas_fajar") == "grill")
	assert(restored_employee.get_assigned_station_ids().size() >= 4)
	print("[PASS] Multi-employee roster and station assignments restore from SaveData v6")

	# When a shared assigned station is locked, every worker is safely unassigned
	# or moved to their own unlocked default station.
	assert(manager_two.set_station_unlocked("fryer", false))
	assert(restored_employee.get_assigned_station_id("bang_budi").is_empty())
	print("[PASS] Station locking updates the affected employee assignment safely")

	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All EmployeeRoster tests passed!")


func _set_business_progress(level: int, balance: int) -> void:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["business"]["level"] = level
	snapshot["economy"]["money"] = balance
	snapshot["economy"]["total_earnings"] = 1000000
	assert(GameState.restore_economy_progress(snapshot))
