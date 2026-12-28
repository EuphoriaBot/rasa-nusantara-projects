class_name EmployeeData
extends Resource

@export var employee_id: String = ""
@export var display_name: String = ""
@export var role: String = ""
@export var description: String = ""

@export var hire_cost: int = 0
@export var unlocks_auto_cooking: bool = false
@export_range(1, 10, 1) var required_business_level: int = 1

# The station this employee should be assigned to when the roster is created.
# Runtime reassignment will be managed by EmployeeSystem, not by mutating this Resource.
@export_group("Station Assignment")
@export var default_station_id: String = ""


func has_valid_default_station_assignment() -> bool:
	return _is_valid_station_id(default_station_id)


func has_default_station_assignment() -> bool:
	return not default_station_id.is_empty() and has_valid_default_station_assignment()


func _is_valid_station_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)
