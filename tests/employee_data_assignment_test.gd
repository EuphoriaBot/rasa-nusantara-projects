extends Node

const MAS_JOKO_DATA = preload(
	"res://data/employees/mas_joko.tres"
)


func _ready() -> void:
	var employee: EmployeeData = MAS_JOKO_DATA

	# Test 1: Existing employee resource remains available.
	assert(employee != null)
	assert(employee.employee_id == "mas_joko")
	assert(employee.display_name == "Mas Joko")
	print("[PASS] Mas Joko employee resource remains valid")

	# Test 2: Mas Joko has an explicit default production station.
	assert(employee.default_station_id == "drink_counter")
	assert(employee.has_valid_default_station_assignment())
	print("[PASS] Mas Joko default station assignment is Drink Counter")

	# Test 3: All currently supported station ID formats are valid.
	var candidate: EmployeeData = employee.duplicate(true) as EmployeeData
	candidate.default_station_id = "fryer"
	assert(candidate.has_valid_default_station_assignment())

	candidate.default_station_id = "stove"
	assert(candidate.has_valid_default_station_assignment())

	candidate.default_station_id = "boiling_pot"
	assert(candidate.has_valid_default_station_assignment())
	print("[PASS] Existing production station IDs are accepted")

	# Test 4: Empty and malformed assignments are rejected.
	candidate.default_station_id = ""
	assert(not candidate.has_valid_default_station_assignment())

	candidate.default_station_id = "   "
	assert(not candidate.has_valid_default_station_assignment())

	candidate.default_station_id = "Drink_Counter"
	assert(not candidate.has_valid_default_station_assignment())

	candidate.default_station_id = "drink counter"
	assert(not candidate.has_valid_default_station_assignment())

	candidate.default_station_id = "drink-counter"
	assert(not candidate.has_valid_default_station_assignment())
	print("[PASS] Empty and malformed station assignments are rejected")

	# Test 5: Editing a duplicate does not mutate the original resource.
	assert(employee.default_station_id == "drink_counter")
	assert(employee.has_valid_default_station_assignment())
	print("[PASS] Employee station assignment resource isolation")

	# Test 6: Existing employee recruitment and automation data is unchanged.
	assert(employee.hire_cost == 10000)
	assert(employee.required_business_level == 1)
	assert(employee.unlocks_auto_cooking)
	print("[PASS] Existing employee recruitment configuration is preserved")

	print("[SUCCESS] All EmployeeDataAssignment tests passed!")
