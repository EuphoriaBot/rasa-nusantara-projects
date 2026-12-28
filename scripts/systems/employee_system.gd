class_name EmployeeSystem
extends Node

# Signals
signal employee_hired
signal employee_member_hired(employee_id: String)
signal employee_roster_changed
signal employee_assignment_changed(
	employee_id: String,
	previous_station_id: String,
	new_station_id: String
)

# Dependencies
@export var employee_data: EmployeeData

# Runtime catalog and progression configuration. `employee_data` remains the
# legacy/default employee so existing scenes and tests can use the old API.
var _employee_catalog: Array[EmployeeData] = []
var _business_level_catalog: BusinessLevelCatalog
var _station_manager: ProductionStationManager
var _hired_employee_ids: Dictionary = {}
var _station_assignments: Dictionary = {}
var _restored_station_assignments: Dictionary = {}


func _ready() -> void:
	if employee_data == null:
		push_error("EmployeeData is not assigned.")


# --------------------------------------------------
# Catalog and capacity
# --------------------------------------------------

func configure_employee_catalog(
	employee_records: Array[EmployeeData],
	business_level_catalog: BusinessLevelCatalog
) -> bool:
	if employee_records.is_empty() or business_level_catalog == null:
		return false
	if not business_level_catalog.is_valid():
		return false

	var registered_ids: Dictionary = {}
	var copied_records: Array[EmployeeData] = []
	for record in employee_records:
		if record == null:
			return false
		if not _is_valid_employee_data(record):
			return false
		if registered_ids.has(record.employee_id):
			return false
		registered_ids[record.employee_id] = true
		copied_records.append(record)

	if employee_data != null and not registered_ids.has(employee_data.employee_id):
		return false

	_employee_catalog = copied_records
	_business_level_catalog = business_level_catalog
	return true


func get_employee_data(employee_id: String) -> EmployeeData:
	for record in _get_registered_employee_records():
		if record.employee_id == employee_id:
			return record
	return null


func get_employee_ids() -> Array[String]:
	var result: Array[String] = []
	for record in _get_registered_employee_records():
		result.append(record.employee_id)
	return result


func get_hired_employee_ids() -> Array[String]:
	var result: Array[String] = []
	for record in _get_registered_employee_records():
		if _hired_employee_ids.has(record.employee_id):
			result.append(record.employee_id)
	return result


func get_recruitable_employee_ids() -> Array[String]:
	var result: Array[String] = []
	for record in _get_registered_employee_records():
		if _hired_employee_ids.has(record.employee_id):
			continue
		if record.required_business_level > GameState.get_warung_level():
			continue
		result.append(record.employee_id)
	return result


func get_hired_employee_count() -> int:
	return _hired_employee_ids.size()


func get_employee_capacity() -> int:
	if _business_level_catalog == null:
		return 1
	var level_data: BusinessLevelData = (
		_business_level_catalog.get_level_data(GameState.get_warung_level())
	)
	if level_data == null:
		return 1
	return level_data.max_employee_capacity


func get_remaining_employee_capacity() -> int:
	return maxi(0, get_employee_capacity() - get_hired_employee_count())


func can_recruit_more_employees() -> bool:
	return get_remaining_employee_capacity() > 0


func _get_registered_employee_records() -> Array[EmployeeData]:
	var result: Array[EmployeeData] = []
	var registered_ids: Dictionary = {}
	if employee_data != null:
		result.append(employee_data)
		registered_ids[employee_data.employee_id] = true
	for record in _employee_catalog:
		if record == null or registered_ids.has(record.employee_id):
			continue
		result.append(record)
		registered_ids[record.employee_id] = true
	return result


func _is_valid_employee_data(record: EmployeeData) -> bool:
	return (
		record != null
		and not record.employee_id.strip_edges().is_empty()
		and record.employee_id.is_valid_identifier()
		and record.employee_id == record.employee_id.to_lower()
		and not record.display_name.strip_edges().is_empty()
		and record.hire_cost > 0
		and record.required_business_level >= 1
		and record.required_business_level <= 10
		and (
			record.default_station_id.is_empty()
			or record.has_valid_default_station_assignment()
		)
	)


func _resolve_employee_id(employee_id: String = "") -> String:
	if not employee_id.strip_edges().is_empty():
		return employee_id
	if employee_data != null:
		return employee_data.employee_id
	return ""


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

	for employee_id in get_hired_employee_ids():
		_assign_restored_or_default_station(employee_id)
	return true


func is_station_assignment_initialized() -> bool:
	return is_instance_valid(_station_manager)


func get_assigned_station_id(employee_id: String = "") -> String:
	var resolved_id: String = _resolve_employee_id(employee_id)
	if resolved_id.is_empty():
		return ""
	return str(_station_assignments.get(resolved_id, ""))


func get_assigned_station_ids() -> Array[String]:
	var result: Array[String] = []
	if not is_station_assignment_initialized():
		return result

	for employee_id in get_hired_employee_ids():
		var station_id: String = str(_station_assignments.get(employee_id, ""))
		if station_id.is_empty() or not _station_manager.is_station_unlocked(station_id):
			continue
		if not result.has(station_id):
			result.append(station_id)
	return result


func get_employee_ids_for_station(station_id: String) -> Array[String]:
	var result: Array[String] = []
	if not is_station_assignment_initialized():
		return result
	if not _station_manager.is_station_unlocked(station_id):
		return result

	for employee_id in get_hired_employee_ids():
		if str(_station_assignments.get(employee_id, "")) == station_id:
			result.append(employee_id)
	return result


func has_employee_assigned_to_station(station_id: String) -> bool:
	return not get_employee_ids_for_station(station_id).is_empty()


func is_employee_assigned(employee_id: String) -> bool:
	return not get_assigned_station_id(employee_id).is_empty()


func can_assign_employee_to_station(
	employee_id: String,
	station_id: String
) -> bool:
	if not is_employee_hired(employee_id):
		return false
	if employee_id.strip_edges().is_empty() or station_id.strip_edges().is_empty():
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

	_station_assignments[employee_id] = station_id
	_restored_station_assignments.erase(employee_id)
	employee_assignment_changed.emit(
		employee_id,
		previous_station_id,
		station_id
	)
	return true


func unassign_employee_from_station(employee_id: String) -> bool:
	if not is_employee_hired(employee_id):
		return false
	if not _station_assignments.has(employee_id):
		return false

	var previous_station_id: String = str(_station_assignments[employee_id])
	_station_assignments.erase(employee_id)
	employee_assignment_changed.emit(employee_id, previous_station_id, "")
	return true


func _assign_default_station_if_available(employee_id: String) -> bool:
	var record: EmployeeData = get_employee_data(employee_id)
	if record == null or not is_employee_hired(employee_id):
		return false
	if not is_station_assignment_initialized():
		return false
	if record.default_station_id.is_empty():
		return true
	if not _station_manager.is_station_unlocked(record.default_station_id):
		return true
	return assign_employee_to_station(employee_id, record.default_station_id)


func _assign_restored_or_default_station(employee_id: String) -> bool:
	if not is_station_assignment_initialized() or not is_employee_hired(employee_id):
		return false

	var restored_station_id: String = str(
		_restored_station_assignments.get(employee_id, "")
	)
	if (
		not restored_station_id.is_empty()
		and _station_manager.is_station_unlocked(restored_station_id)
	):
		_restored_station_assignments.erase(employee_id)
		return assign_employee_to_station(employee_id, restored_station_id)

	_restored_station_assignments.erase(employee_id)
	return _assign_default_station_if_available(employee_id)


func _on_station_availability_changed(
	station_id: String,
	is_unlocked: bool
) -> void:
	if not is_unlocked:
		for employee_id in get_hired_employee_ids():
			if get_assigned_station_id(employee_id) != station_id:
				continue
			unassign_employee_from_station(employee_id)
			var record: EmployeeData = get_employee_data(employee_id)
			if record == null or record.default_station_id.is_empty():
				continue
			if (
				record.default_station_id != station_id
				and _station_manager.is_station_unlocked(record.default_station_id)
			):
				_assign_default_station_if_available(employee_id)
		return

	for employee_id in get_hired_employee_ids():
		var record: EmployeeData = get_employee_data(employee_id)
		if record == null:
			continue
		if (
			get_assigned_station_id(employee_id).is_empty()
			and station_id == record.default_station_id
			and not record.default_station_id.is_empty()
		):
			_assign_default_station_if_available(employee_id)


# --------------------------------------------------
# Public employee queries
# --------------------------------------------------

func is_hired(employee_id: String = "") -> bool:
	var resolved_id: String = _resolve_employee_id(employee_id)
	return not resolved_id.is_empty() and _hired_employee_ids.has(resolved_id)


func is_employee_hired(employee_id: String) -> bool:
	return is_hired(employee_id)


func get_employee_name(employee_id: String = "") -> String:
	var record: EmployeeData = get_employee_data(_resolve_employee_id(employee_id))
	return record.display_name if record != null else "Pegawai"


func get_employee_role(employee_id: String = "") -> String:
	var record: EmployeeData = get_employee_data(_resolve_employee_id(employee_id))
	return record.role if record != null else ""


func get_employee_description(employee_id: String = "") -> String:
	var record: EmployeeData = get_employee_data(_resolve_employee_id(employee_id))
	return record.description if record != null else ""


func get_hire_cost(employee_id: String = "") -> int:
	var record: EmployeeData = get_employee_data(_resolve_employee_id(employee_id))
	return record.hire_cost if record != null else 0


func is_auto_cooking_unlocked(employee_id: String = "") -> bool:
	if not employee_id.is_empty():
		var selected_record: EmployeeData = get_employee_data(employee_id)
		return (
			selected_record != null
			and is_employee_hired(employee_id)
			and selected_record.unlocks_auto_cooking
		)

	for hired_id in get_hired_employee_ids():
		var record: EmployeeData = get_employee_data(hired_id)
		if record != null and record.unlocks_auto_cooking:
			return true
	return false


# --------------------------------------------------
# Recruitment validation and operations
# --------------------------------------------------

func can_hire(employee_id: String = "") -> bool:
	var resolved_id: String = _resolve_employee_id(employee_id)
	var record: EmployeeData = get_employee_data(resolved_id)
	if record == null or not _is_valid_employee_data(record):
		return false
	if _hired_employee_ids.has(resolved_id):
		return false
	if record.required_business_level > GameState.get_warung_level():
		return false
	if not can_recruit_more_employees():
		return false
	if not record.default_station_id.is_empty() and is_station_assignment_initialized():
		if not _station_manager.has_station(record.default_station_id):
			return false
	return GameState.can_afford(record.hire_cost)


func try_hire(employee_id: String = "") -> bool:
	var resolved_id: String = _resolve_employee_id(employee_id)
	if not can_hire(resolved_id):
		return false

	var record: EmployeeData = get_employee_data(resolved_id)
	if not GameState.spend_money(record.hire_cost):
		return false

	_hired_employee_ids[resolved_id] = true
	if is_station_assignment_initialized():
		_assign_default_station_if_available(resolved_id)
	employee_hired.emit()
	employee_member_hired.emit(resolved_id)
	employee_roster_changed.emit()
	return true


# Explicit aliases make multi-employee call sites self-documenting.
func can_hire_employee(employee_id: String) -> bool:
	return can_hire(employee_id)


func try_hire_employee(employee_id: String) -> bool:
	return try_hire(employee_id)


# --------------------------------------------------
# Persistence operations
# --------------------------------------------------

func capture_employee_progress(base_snapshot: Dictionary) -> Dictionary:
	if typeof(base_snapshot) != TYPE_DICTIONARY:
		return {}
	if typeof(base_snapshot.get("employees")) != TYPE_DICTIONARY:
		return {}

	var snapshot: Dictionary = base_snapshot.duplicate(true)
	var hired_ids: Array[String] = get_hired_employee_ids()
	var station_assignments: Dictionary = {}
	for employee_id in hired_ids:
		var assigned_station_id: String = get_assigned_station_id(employee_id)
		if assigned_station_id.is_empty():
			assigned_station_id = str(
				_restored_station_assignments.get(employee_id, "")
			)
		if not assigned_station_id.is_empty():
			station_assignments[employee_id] = assigned_station_id

	snapshot["employees"]["hired_ids"] = hired_ids
	snapshot["employees"]["station_assignments"] = station_assignments
	if not SaveData.is_valid(snapshot):
		return {}
	return snapshot


func can_restore_employee_progress(data: Variant) -> bool:
	if not SaveData.is_valid(data):
		return false
	if _get_registered_employee_records().is_empty():
		return false

	var snapshot: Dictionary = data
	var hired_ids: Array = snapshot["employees"]["hired_ids"]
	var saved_level: int = int(snapshot["business"]["level"])
	var capacity: int = _get_capacity_for_level(saved_level)
	if hired_ids.size() > capacity:
		return false

	for employee_id_variant in hired_ids:
		if typeof(employee_id_variant) != TYPE_STRING:
			return false
		var employee_id: String = str(employee_id_variant)
		var record: EmployeeData = get_employee_data(employee_id)
		if record == null or not _is_valid_employee_data(record):
			return false
		if record.required_business_level > saved_level:
			return false

	var assignment_data: Variant = snapshot["employees"].get("station_assignments", {})
	if typeof(assignment_data) != TYPE_DICTIONARY:
		return false
	var assignment_map: Dictionary = assignment_data
	for employee_id_variant in assignment_map.keys():
		if typeof(employee_id_variant) != TYPE_STRING:
			return false
		var employee_id: String = str(employee_id_variant)
		if not hired_ids.has(employee_id):
			return false
		var station_id_variant: Variant = assignment_map[employee_id_variant]
		if typeof(station_id_variant) != TYPE_STRING:
			return false
		var station_id: String = str(station_id_variant)
		if station_id.strip_edges().is_empty():
			return false
		if is_station_assignment_initialized() and not _station_manager.has_station(station_id):
			return false
	return true


func restore_employee_progress(data: Variant) -> bool:
	if not can_restore_employee_progress(data):
		return false

	var snapshot: Dictionary = data
	_hired_employee_ids.clear()
	_station_assignments.clear()
	_restored_station_assignments.clear()

	for employee_id_variant in snapshot["employees"]["hired_ids"]:
		var employee_id: String = str(employee_id_variant)
		_hired_employee_ids[employee_id] = true

	var assignment_map: Dictionary = snapshot["employees"].get(
		"station_assignments",
		{}
	)
	_restored_station_assignments = assignment_map.duplicate(true)
	if is_station_assignment_initialized():
		for employee_id in get_hired_employee_ids():
			_assign_restored_or_default_station(employee_id)

	employee_roster_changed.emit()
	return true


func _get_capacity_for_level(level_number: int) -> int:
	if _business_level_catalog == null:
		return 1
	var level_data: BusinessLevelData = _business_level_catalog.get_level_data(level_number)
	if level_data == null:
		return 1
	return level_data.max_employee_capacity
