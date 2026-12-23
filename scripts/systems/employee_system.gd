class_name EmployeeSystem
extends Node

# Signals
signal employee_hired
signal employee_assignment_changed(
	employee_id: String,
	previous_station_id: String,
	new_station_id: String
)

# Dependencies
@export var employee_data: EmployeeData

# Runtime state
var _is_hired: bool = false
var _station_manager: ProductionStationManager
var _station_assignments: Dictionary = {}
var _restored_station_assignment_id: String = ""


func _ready() -> void:
	if employee_data == null:
		push_error("EmployeeData is not assigned.")


# --------------------------------------------------
# Station assignment setup and queries
# --------------------------------------------------

func setup_station_assignments(
	station_manager: ProductionStationManager
) -> bool:
	if _station_manager != null:
		return false

	if not is_instance_valid(station_manager):
		return false

	if not station_manager.is_initialized():
		return false

	_station_manager = station_manager

	if not _station_manager.station_availability_changed.is_connected(
		_on_station_availability_changed
	):
		_station_manager.station_availability_changed.connect(
			_on_station_availability_changed
		)

	# SaveSession restores the saved station ID before Main configures assignments.
	# Reapply it when owned, otherwise fall back to EmployeeData default.
	if _is_hired:
		_assign_restored_or_default_station()

	return true


func is_station_assignment_initialized() -> bool:
	return is_instance_valid(_station_manager)


func get_assigned_station_id(employee_id: String = "") -> String:
	if employee_data == null:
		return ""

	var resolved_employee_id: String = employee_id
	if resolved_employee_id.is_empty():
		resolved_employee_id = employee_data.employee_id

	return str(_station_assignments.get(resolved_employee_id, ""))


func get_assigned_station_ids() -> Array[String]:
	var result: Array[String] = []
	if not is_station_assignment_initialized():
		return result

	for employee_id_variant in _station_assignments:
		var station_id: String = str(
			_station_assignments[employee_id_variant]
		)
		if not _station_manager.is_station_unlocked(station_id):
			continue
		if not result.has(station_id):
			result.append(station_id)

	return result


func get_employee_ids_for_station(
	station_id: String
) -> Array[String]:
	var result: Array[String] = []
	if not is_station_assignment_initialized():
		return result
	if not _station_manager.is_station_unlocked(station_id):
		return result

	for employee_id_variant in _station_assignments:
		if str(_station_assignments[employee_id_variant]) == station_id:
			result.append(str(employee_id_variant))

	return result


func has_employee_assigned_to_station(station_id: String) -> bool:
	return not get_employee_ids_for_station(station_id).is_empty()


func is_employee_assigned(employee_id: String) -> bool:
	return not get_assigned_station_id(employee_id).is_empty()


func can_assign_employee_to_station(
	employee_id: String,
	station_id: String
) -> bool:
	if not _is_hired or employee_data == null:
		return false
	if employee_id.strip_edges().is_empty():
		return false
	if employee_id != employee_data.employee_id:
		return false
	if station_id.strip_edges().is_empty():
		return false
	if not is_station_assignment_initialized():
		return false
	if not _station_manager.has_station(station_id):
		return false
	if not _station_manager.is_station_unlocked(station_id):
		return false

	return true


func assign_employee_to_station(
	employee_id: String,
	station_id: String
) -> bool:
	if not can_assign_employee_to_station(employee_id, station_id):
		return false

	var previous_station_id: String = get_assigned_station_id(employee_id)
	if previous_station_id == station_id:
		return true

	# A dictionary entry gives each employee exactly one active assignment.
	_station_assignments[employee_id] = station_id
	employee_assignment_changed.emit(
		employee_id,
		previous_station_id,
		station_id
	)
	return true


func unassign_employee_from_station(employee_id: String) -> bool:
	if employee_data == null or employee_id != employee_data.employee_id:
		return false
	if not _station_assignments.has(employee_id):
		return false

	var previous_station_id: String = str(
		_station_assignments[employee_id]
	)
	_station_assignments.erase(employee_id)
	employee_assignment_changed.emit(
		employee_id,
		previous_station_id,
		""
	)
	return true


func _assign_default_station_if_available() -> bool:
	if not _is_hired or employee_data == null:
		return false
	if not employee_data.has_valid_default_station_assignment():
		return false
	if not is_station_assignment_initialized():
		return false

	return assign_employee_to_station(
		employee_data.employee_id,
		employee_data.default_station_id
	)


func _assign_restored_or_default_station() -> bool:
	if not _is_hired or not is_station_assignment_initialized():
		return false

	if (
		not _restored_station_assignment_id.is_empty()
		and _station_manager.is_station_unlocked(
			_restored_station_assignment_id
		)
	):
		var restored_station_id: String = _restored_station_assignment_id
		_restored_station_assignment_id = ""
		return assign_employee_to_station(
			employee_data.employee_id,
			restored_station_id
		)

	_restored_station_assignment_id = ""
	return _assign_default_station_if_available()


func _on_station_availability_changed(
	station_id: String,
	is_unlocked: bool
) -> void:
	if not _is_hired or employee_data == null:
		return

	var employee_id: String = employee_data.employee_id
	var current_station_id: String = get_assigned_station_id(employee_id)

	if not is_unlocked:
		if current_station_id == station_id:
			unassign_employee_from_station(employee_id)
			# Fall back to the configured default if it is still available.
			if (
				employee_data.default_station_id != station_id
				and _station_manager.is_station_unlocked(
					employee_data.default_station_id
				)
			):
				_assign_default_station_if_available()
		return

	# If the default station was locked when the employee was hired or loaded,
	# automatically place the employee there when it becomes available.
	if (
		current_station_id.is_empty()
		and station_id == employee_data.default_station_id
	):
		_assign_default_station_if_available()


# --------------------------------------------------
# Public employee queries
# --------------------------------------------------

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


# --------------------------------------------------
# Recruitment validation
# --------------------------------------------------

func can_hire() -> bool:
	if employee_data == null:
		return false

	if _is_hired:
		return false

	if get_hire_cost() <= 0:
		return false

	# Main gameplay requires the employee's configured default facility to
	# exist and be unlocked before charging the player for recruitment.
	if is_station_assignment_initialized():
		if not employee_data.has_valid_default_station_assignment():
			return false
		if not _station_manager.is_station_unlocked(
			employee_data.default_station_id
		):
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

	if is_station_assignment_initialized():
		if not _assign_default_station_if_available():
			# This should be unreachable after can_hire() validation.
			_is_hired = false
			GameState.add_money(cost)
			push_error("Employee could not be assigned to the default station.")
			return false

	employee_hired.emit()
	return true


# --------------------------------------------------
# Persistence operations
# --------------------------------------------------

func capture_employee_progress(
	base_snapshot: Dictionary
) -> Dictionary:
	if typeof(base_snapshot) != TYPE_DICTIONARY:
		return {}
	if employee_data == null:
		return {}
	if typeof(base_snapshot.get("employees")) != TYPE_DICTIONARY:
		return {}

	var snapshot: Dictionary = base_snapshot.duplicate(true)
	var hired_ids: Array[String] = []
	if _is_hired:
		hired_ids.append(str(employee_data.employee_id))

	snapshot["employees"]["hired_ids"] = hired_ids
	var station_assignments: Dictionary = {}
	if _is_hired:
		var assigned_station_id: String = get_assigned_station_id()
		if assigned_station_id.is_empty():
			assigned_station_id = _restored_station_assignment_id
		if not assigned_station_id.is_empty():
			station_assignments[str(employee_data.employee_id)] = assigned_station_id
	snapshot["employees"]["station_assignments"] = station_assignments
	if not SaveData.is_valid(snapshot):
		return {}
	return snapshot


func can_restore_employee_progress(data: Variant) -> bool:
	if not SaveData.is_valid(data):
		return false
	if employee_data == null:
		return false

	var hired_ids: Array = data["employees"]["hired_ids"]
	var registered_id: String = str(employee_data.employee_id)
	if registered_id.strip_edges().is_empty():
		return false

	for employee_id in hired_ids:
		if employee_id != registered_id:
			return false
	var assignment_data: Variant = data["employees"].get(
		"station_assignments",
		{}
	)
	if typeof(assignment_data) != TYPE_DICTIONARY:
		return false
	var assignment_map: Dictionary = assignment_data
	for assignment_employee_id_variant in assignment_map.keys():
		if str(assignment_employee_id_variant) != registered_id:
			return false
		var station_id_variant: Variant = assignment_map[assignment_employee_id_variant]
		if typeof(station_id_variant) != TYPE_STRING:
			return false
		var station_id: String = str(station_id_variant)
		if station_id.strip_edges().is_empty():
			return false
		if is_station_assignment_initialized():
			if not _station_manager.has_station(station_id):
				return false
	return true


func restore_employee_progress(data: Variant) -> bool:
	if not can_restore_employee_progress(data):
		return false

	var hired_ids: Array = data["employees"]["hired_ids"]
	_is_hired = hired_ids.has(str(employee_data.employee_id))
	_station_assignments.clear()
	_restored_station_assignment_id = ""
	if _is_hired:
		var assignment_map: Dictionary = data["employees"].get(
			"station_assignments",
			{}
		)
		_restored_station_assignment_id = str(
			assignment_map.get(str(employee_data.employee_id), "")
		)
		if is_station_assignment_initialized():
			_assign_restored_or_default_station()
	return true
