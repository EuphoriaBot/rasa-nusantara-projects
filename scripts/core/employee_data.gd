class_name EmployeeData
extends Resource

@export var employee_id: String = ""
@export var display_name: String = ""
@export var role: String = ""
@export var description: String = ""

@export var hire_cost: int = 0
@export var unlocks_auto_cooking: bool = false

# The station this employee should be assigned to when the roster is created.
# Runtime reassignment will be managed by EmployeeSystem, not by mutating this Resource.
@export_group("Station Assignment")
@export var default_station_id: String = ""


func has_valid_default_station_assignment() -> bool:
	return _is_valid_station_id(default_station_id)


func _is_valid_station_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)
