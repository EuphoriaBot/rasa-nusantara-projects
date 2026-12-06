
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


# Persistence operations
func capture_employee_progress(
	base_snapshot: Dictionary
) -> Dictionary:

	if not SaveData.is_valid(base_snapshot):
		return {}

	if employee_data == null:
		return {}

	var snapshot: Dictionary = (
		base_snapshot.duplicate(true)
	)

	var hired_ids: Array[String] = []

	if _is_hired:
		hired_ids.append(
			str(employee_data.employee_id)
		)

	snapshot["employees"]["hired_ids"] = hired_ids

	if not SaveData.is_valid(snapshot):
		return {}

	return snapshot


func can_restore_employee_progress(
	data: Variant
) -> bool:

	if not SaveData.is_valid(data):
		return false

	if employee_data == null:
		return false

	var hired_ids: Array = (
		data["employees"]["hired_ids"]
	)

	var registered_id: String = (
		str(employee_data.employee_id)
	)

	if registered_id.strip_edges().is_empty():
		return false

	for employee_id in hired_ids:
		if employee_id != registered_id:
			return false

	return true


func restore_employee_progress(
	data: Variant
) -> bool:

	if not can_restore_employee_progress(data):
		return false

	var hired_ids: Array = (
		data["employees"]["hired_ids"]
	)

	_is_hired = hired_ids.has(
		str(employee_data.employee_id)
	)

	return true
