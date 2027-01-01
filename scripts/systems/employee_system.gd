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
signal employee_progress_changed(
	employee_id: String,
	new_level: int,
	total_experience: int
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
var _employee_experience: Dictionary = {}
var _processed_order_keys: Array[String] = []

const MAX_EMPLOYEE_EXPERIENCE: int = 1000
const XP_PER_COMPLETED_ORDER: int = 10
const EMPLOYEE_LEVEL_THRESHOLDS: Array[int] = [0, 100, 300, 600, 1000]
const EMPLOYEE_LEVEL_TITLES: Array[String] = [
	"Pemula", "Terlatih", "Terampil", "Ahli", "Master"
]
const LEVEL_EFFICIENCY_BONUS: float = 0.02
const SPECIALIZATION_EFFICIENCY_BONUS: float = 0.03
const MAX_EMPLOYEE_PROCESSED_ORDER_KEYS: int = 100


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
		and record.required_business_level <= 50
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
	_refresh_all_station_efficiency()
	return true


func is_station_assignment_initialized() -> bool:
	return is_instance_valid(_station_manager)


func get_assigned_station_id(employee_id: String = "") -> String:
	var resolved_id: String = _resolve_employee_id(employee_id)
	# Restored assignments remain staged until the station manager validates
	# station ownership and initializes the runtime assignment map.
	if resolved_id.is_empty() or not is_station_assignment_initialized():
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
	_refresh_station_efficiency(previous_station_id)
	_refresh_station_efficiency(station_id)
	return true


func unassign_employee_from_station(employee_id: String) -> bool:
	if not is_employee_hired(employee_id):
		return false
	if not _station_assignments.has(employee_id):
		return false

	var previous_station_id: String = str(_station_assignments[employee_id])
	_station_assignments.erase(employee_id)
	_restored_station_assignments.erase(employee_id)
	employee_assignment_changed.emit(employee_id, previous_station_id, "")
	_refresh_station_efficiency(previous_station_id)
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
		_refresh_station_efficiency(station_id)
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
	_refresh_station_efficiency(station_id)


# --------------------------------------------------
# Employee development and production efficiency
# --------------------------------------------------

func setup_production_progression(coordinator: ProductionOrderCoordinator) -> bool:
	if not is_instance_valid(coordinator) or not coordinator.is_initialized():
		return false
	if not coordinator.order_completed.is_connected(_on_order_completed):
		coordinator.order_completed.connect(_on_order_completed)
	return true


func get_employee_experience(employee_id: String) -> int:
	if not is_employee_hired(employee_id):
		return 0
	return clampi(int(_employee_experience.get(employee_id, 0)), 0, MAX_EMPLOYEE_EXPERIENCE)


func get_employee_level(employee_id: String) -> int:
	var experience: int = get_employee_experience(employee_id)
	var level: int = 1
	for index in range(EMPLOYEE_LEVEL_THRESHOLDS.size()):
		if experience >= EMPLOYEE_LEVEL_THRESHOLDS[index]:
			level = index + 1
	return clampi(level, 1, EMPLOYEE_LEVEL_THRESHOLDS.size())


func get_employee_level_title(employee_id: String) -> String:
	return EMPLOYEE_LEVEL_TITLES[get_employee_level(employee_id) - 1]


func get_employee_experience_summary(employee_id: String) -> Dictionary:
	var experience: int = get_employee_experience(employee_id)
	var level: int = get_employee_level(employee_id)
	var threshold: int = EMPLOYEE_LEVEL_THRESHOLDS[level - 1]
	var is_max_level: bool = level >= EMPLOYEE_LEVEL_THRESHOLDS.size()
	var next_threshold: int = (
		MAX_EMPLOYEE_EXPERIENCE
		if is_max_level
		else EMPLOYEE_LEVEL_THRESHOLDS[level]
	)
	var needed: int = maxi(0, next_threshold - threshold)
	var within_level: int = maxi(0, experience - threshold)
	return {
		"level": level,
		"title": EMPLOYEE_LEVEL_TITLES[level - 1],
		"total_experience": experience,
		"experience_in_level": within_level,
		"experience_needed": needed,
		"progress": 1.0 if is_max_level else clampf(float(within_level) / float(maxi(needed, 1)), 0.0, 1.0),
		"is_max_level": is_max_level
	}


func get_employee_efficiency_bonus(employee_id: String, station_id: String = "") -> float:
	if not is_employee_hired(employee_id):
		return 0.0
	var level_bonus: float = float(get_employee_level(employee_id) - 1) * LEVEL_EFFICIENCY_BONUS
	var record: EmployeeData = get_employee_data(employee_id)
	var assigned_station_id: String = station_id
	if assigned_station_id.is_empty():
		assigned_station_id = get_assigned_station_id(employee_id)
	if assigned_station_id.is_empty():
		return 0.0
	var specialization_bonus: float = 0.0
	if (
		record != null
		and not record.default_station_id.is_empty()
		and assigned_station_id == record.default_station_id
	):
		specialization_bonus = SPECIALIZATION_EFFICIENCY_BONUS
	return level_bonus + specialization_bonus


func get_station_employee_efficiency_multiplier(station_id: String) -> float:
	var best_bonus: float = 0.0
	for employee_id in get_employee_ids_for_station(station_id):
		best_bonus = maxf(
			best_bonus,
			get_employee_efficiency_bonus(employee_id, station_id)
		)
	return 1.0 + best_bonus


func _refresh_station_efficiency(station_id: String) -> void:
	if station_id.is_empty() or not is_station_assignment_initialized():
		return
	_station_manager.set_station_employee_efficiency_multiplier(
		station_id,
		get_station_employee_efficiency_multiplier(station_id)
	)


func _refresh_all_station_efficiency() -> void:
	if not is_station_assignment_initialized():
		return
	for station_id in _station_manager.get_station_ids():
		_refresh_station_efficiency(station_id)


func _on_order_completed(station_id: String, order: Dictionary) -> void:
	award_station_experience(station_id, order)


func award_station_experience(station_id: String, order: Dictionary) -> bool:
	if not is_station_assignment_initialized() or order.is_empty():
		return false
	if str(order.get("production_station_id", "")) != station_id:
		return false
	var session_id_value: Variant = order.get("session_id")
	var session_id: String = str(session_id_value).strip_edges()
	var order_id_value: Variant = order.get("order_id")
	if (
		typeof(session_id_value) != TYPE_STRING
		or session_id.is_empty()
		or typeof(order_id_value) != TYPE_INT
		or int(order_id_value) <= 0
	):
		return false
	var order_key: String = "%s:%s" % [session_id, str(order_id_value)]
	if order_key.length() > 320 or _processed_order_keys.has(order_key):
		return false

	var assigned_ids: Array[String] = get_employee_ids_for_station(station_id)
	if assigned_ids.is_empty():
		return false
	var xp_per_employee: int = floori(
		float(XP_PER_COMPLETED_ORDER) / float(assigned_ids.size())
	)
	var remainder: int = XP_PER_COMPLETED_ORDER % assigned_ids.size()
	var changed: Array[String] = []
	var leveled_up_stations: Dictionary = {}
	for index in range(assigned_ids.size()):
		var employee_id: String = assigned_ids[index]
		var old_level: int = get_employee_level(employee_id)
		var earned: int = xp_per_employee + (1 if index < remainder else 0)
		var new_experience: int = mini(
			MAX_EMPLOYEE_EXPERIENCE,
			get_employee_experience(employee_id) + earned
		)
		if new_experience <= get_employee_experience(employee_id):
			continue
		_employee_experience[employee_id] = new_experience
		var new_level: int = get_employee_level(employee_id)
		changed.append(employee_id)
		if new_level != old_level:
			leveled_up_stations[station_id] = true

	if changed.is_empty():
		return false
	_processed_order_keys.append(order_key)
	_trim_processed_order_keys()
	if leveled_up_stations.has(station_id):
		_refresh_station_efficiency(station_id)
	for employee_id in changed:
		employee_progress_changed.emit(
			employee_id,
			get_employee_level(employee_id),
			get_employee_experience(employee_id)
		)
	return true


func apply_offline_experience_to_snapshot(
	base_snapshot: Dictionary,
	estimate: Dictionary
) -> Dictionary:
	if not SaveData.is_valid(base_snapshot) or estimate.is_empty():
		return {}
	if str(estimate.get("accounting_mode", "")) != "offline_sales":
		return base_snapshot.duplicate(true)
	var employees_value: Variant = base_snapshot.get("employees", {})
	if typeof(employees_value) != TYPE_DICTIONARY:
		return {}
	var employees: Dictionary = employees_value.duplicate(true)
	var from_unix: int = int(estimate.get("from_unix", 0))
	var to_unix: int = int(estimate.get("to_unix", 0))
	if from_unix <= 0 or to_unix <= from_unix:
		return {}
	var batch_key: String = "offline_%d_%d" % [from_unix, to_unix]
	var processed_value: Variant = employees.get("processed_order_keys", [])
	if typeof(processed_value) != TYPE_ARRAY:
		return {}
	var processed_keys: Array = processed_value.duplicate()
	if processed_keys.has(batch_key):
		return base_snapshot.duplicate(true)

	var hired_ids: Array = employees.get("hired_ids", [])
	var assignments_value: Variant = employees.get("station_assignments", {})
	var progress_value: Variant = employees.get("employee_progress", {})
	if typeof(assignments_value) != TYPE_DICTIONARY or typeof(progress_value) != TYPE_DICTIONARY:
		return {}
	var assignments: Dictionary = assignments_value
	var progress_map: Dictionary = progress_value.duplicate(true)
	var breakdown_value: Variant = estimate.get("product_breakdown", [])
	if typeof(breakdown_value) != TYPE_ARRAY:
		return {}
	var station_order_counts: Dictionary = {}
	for item_value in breakdown_value:
		if typeof(item_value) != TYPE_DICTIONARY:
			return {}
		var item: Dictionary = item_value
		var station_id: String = str(item.get("production_station_id", ""))
		var order_count: int = int(item.get("completed_orders", 0))
		if station_id.is_empty() or order_count <= 0:
			continue
		station_order_counts[station_id] = int(station_order_counts.get(station_id, 0)) + order_count

	var granted_any: bool = false
	for station_id_variant in station_order_counts.keys():
		var station_id: String = str(station_id_variant)
		var assigned_ids: Array[String] = []
		for employee_id_variant in hired_ids:
			var employee_id: String = str(employee_id_variant)
			if str(assignments.get(employee_id, "")) == station_id:
				assigned_ids.append(employee_id)
		if assigned_ids.is_empty():
			continue
		var total_experience: int = int(station_order_counts[station_id]) * XP_PER_COMPLETED_ORDER
		var quotient: int = floori(
			float(total_experience) / float(assigned_ids.size())
		)
		var remainder: int = total_experience % assigned_ids.size()
		for index in range(assigned_ids.size()):
			var employee_id: String = assigned_ids[index]
			var current_record: Dictionary = progress_map.get(employee_id, {}).duplicate(true)
			var current_experience: int = int(current_record.get("total_experience", 0))
			var earned: int = quotient + (1 if index < remainder else 0)
			var next_experience: int = mini(MAX_EMPLOYEE_EXPERIENCE, current_experience + earned)
			if next_experience > current_experience:
				current_record["total_experience"] = next_experience
				progress_map[employee_id] = current_record
				granted_any = true

	if granted_any:
		if processed_keys.size() >= MAX_EMPLOYEE_PROCESSED_ORDER_KEYS:
			processed_keys.pop_front()
		processed_keys.append(batch_key)
		employees["employee_progress"] = progress_map
		employees["processed_order_keys"] = processed_keys
		var candidate: Dictionary = base_snapshot.duplicate(true)
		candidate["employees"] = employees
		return candidate if SaveData.is_valid(candidate) else {}
	return base_snapshot.duplicate(true)


func restore_employee_development_snapshot(snapshot: Dictionary) -> bool:
	if not SaveData.is_valid(snapshot):
		return false
	var employee_data_value: Variant = snapshot.get("employees", {})
	if typeof(employee_data_value) != TYPE_DICTIONARY:
		return false
	var employees: Dictionary = employee_data_value
	var progress_value: Variant = employees.get("employee_progress", {})
	var keys_value: Variant = employees.get("processed_order_keys", [])
	if typeof(progress_value) != TYPE_DICTIONARY or typeof(keys_value) != TYPE_ARRAY:
		return false
	_employee_experience.clear()
	for employee_id in get_hired_employee_ids():
		var record: Dictionary = progress_value.get(employee_id, {})
		_employee_experience[employee_id] = int(record.get("total_experience", 0))
	_processed_order_keys.clear()
	for key_value in keys_value:
		_processed_order_keys.append(str(key_value))
	_refresh_all_station_efficiency()
	for employee_id in get_hired_employee_ids():
		employee_progress_changed.emit(
			employee_id,
			get_employee_level(employee_id),
			get_employee_experience(employee_id)
		)
	return true


func _trim_processed_order_keys() -> void:
	while _processed_order_keys.size() > MAX_EMPLOYEE_PROCESSED_ORDER_KEYS:
		_processed_order_keys.pop_front()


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
	_employee_experience[resolved_id] = 0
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

	var employee_progress: Dictionary = {}
	for employee_id in hired_ids:
		employee_progress[employee_id] = {
			"total_experience": get_employee_experience(employee_id)
		}
	var processed_keys: Array[String] = []
	for key_value in _processed_order_keys:
		processed_keys.append(key_value)
	snapshot["employees"]["hired_ids"] = hired_ids
	snapshot["employees"]["station_assignments"] = station_assignments
	snapshot["employees"]["employee_progress"] = employee_progress
	snapshot["employees"]["processed_order_keys"] = processed_keys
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
	var employee_progress: Dictionary = snapshot["employees"].get("employee_progress", {})
	_employee_experience.clear()
	for employee_id in get_hired_employee_ids():
		var progress_record: Dictionary = employee_progress.get(employee_id, {})
		_employee_experience[employee_id] = int(progress_record.get("total_experience", 0))
	var processed_keys: Array = snapshot["employees"].get("processed_order_keys", [])
	_processed_order_keys.clear()
	for key_value in processed_keys:
		_processed_order_keys.append(str(key_value))
	if is_station_assignment_initialized():
		for employee_id in get_hired_employee_ids():
			_assign_restored_or_default_station(employee_id)
		_refresh_all_station_efficiency()

	employee_roster_changed.emit()
	return true


func _get_capacity_for_level(level_number: int) -> int:
	if _business_level_catalog == null:
		return 1
	var level_data: BusinessLevelData = _business_level_catalog.get_level_data(level_number)
	if level_data == null:
		return 1
	return level_data.max_employee_capacity
