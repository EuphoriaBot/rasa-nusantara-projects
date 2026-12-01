
class_name EmployeeSystem
extends Node

# Signals
signal employee_hired

# Dependencies
@export var employee_data: EmployeeData

# Runtime state
var _is_hired: bool = false


func _ready() -> void:
	if employee_data == null:
		push_error("EmployeeData is not assigned.")


# Public getters
func is_hired() -> bool:
	return _is_hired


func get_employee_name() -> String:
	return employee_data.display_name


func get_employee_role() -> String:
	return employee_data.role


func get_employee_description() -> String:
	return employee_data.description


func get_hire_cost() -> int:
	return employee_data.hire_cost


func is_auto_cooking_unlocked() -> bool:
	if employee_data == null:
		return false

	return _is_hired and employee_data.unlocks_auto_cooking


# Recruitment validation
func can_hire() -> bool:
	if employee_data == null:
		return false

	if _is_hired:
		return false

	if get_hire_cost() <= 0:
		return false

	return GameState.can_afford(get_hire_cost())


# Recruitment operation
func try_hire() -> bool:
	if not can_hire():
		return false

	var cost: int = get_hire_cost()

	if not GameState.spend_money(cost):
		return false

	_is_hired = true

	employee_hired.emit()

	return true
