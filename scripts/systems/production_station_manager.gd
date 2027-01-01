class_name ProductionStationManager
extends Node

# Forwarded station signals.
signal station_availability_changed(station_id: String, is_unlocked: bool)
signal station_queue_changed(station_id: String, queued_orders: int)
signal station_active_order_changed(station_id: String, order: Dictionary)
signal station_progress_changed(station_id: String, progress: float)
signal station_cooking_state_changed(station_id: String, is_cooking: bool)
signal station_order_completed(station_id: String, order: Dictionary)
signal station_order_rejected(station_id: String, reason: String)

# Routing signals.
signal order_routed(station_id: String, order: Dictionary)
signal order_routing_failed(station_id: String, reason: String)

const DEFAULT_MAX_QUEUE_SIZE_PER_STATION: int = 20

const REASON_NOT_INITIALIZED: String = "manager_not_initialized"
const REASON_EMPTY_CONFIGURATION: String = "station_configuration_empty"
const REASON_INVALID_CONFIGURATION: String = "invalid_station_configuration"
const REASON_DUPLICATE_STATION_ID: String = "duplicate_station_id"
const REASON_STATION_NOT_FOUND: String = "station_not_found"
const REASON_INVALID_ORDER: String = "invalid_order"
const REASON_STATION_REJECTED: String = "station_rejected_order"

var _stations: Dictionary = {}
var _station_ids: Array[String] = []
var _initialized: bool = false


func _ready() -> void:
	set_process(false)


# --------------------------------------------------
# Initialization
# --------------------------------------------------

func setup(
	station_resources: Array[ProductionStationData],
	max_queue_size_per_station: int = DEFAULT_MAX_QUEUE_SIZE_PER_STATION
) -> bool:
	if _initialized:
		return false

	if station_resources.is_empty():
		return false

	if max_queue_size_per_station <= 0:
		return false

	# Validate the complete configuration before creating any child nodes.
	var seen_ids: Dictionary = {}

	for station_data in station_resources:
		if station_data == null or not station_data.is_valid():
			return false

		if seen_ids.has(station_data.station_id):
			return false

		seen_ids[station_data.station_id] = true

	# Create one independent ProductionStation node per resource.
	for station_data in station_resources:
		var station: ProductionStation = ProductionStation.new()
		station.name = station_data.station_id
		station.max_queue_size = max_queue_size_per_station
		add_child(station)

		if not station.setup(station_data):
			_rollback_created_stations()
			return false

		_stations[station_data.station_id] = station
		_station_ids.append(station_data.station_id)
		_connect_station_signals(station)

	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


# --------------------------------------------------
# Station lookup and state
# --------------------------------------------------

func has_station(station_id: String) -> bool:
	return _initialized and _stations.has(station_id)


func get_station(station_id: String) -> ProductionStation:
	if not _initialized:
		return null

	return _stations.get(station_id) as ProductionStation


func get_station_ids() -> Array[String]:
	if not _initialized:
		return []

	return _station_ids.duplicate()


func get_station_data(station_id: String) -> ProductionStationData:
	var station: ProductionStation = get_station(station_id)
	if station == null:
		return null
	return station.get_station_data()


func can_restore_unlocked_station_ids(value: Variant) -> bool:
	if not _initialized or typeof(value) != TYPE_ARRAY:
		return false

	var unlocked_lookup: Dictionary = {}
	for station_id_variant in value:
		if typeof(station_id_variant) != TYPE_STRING:
			return false
		var station_id: String = str(station_id_variant)
		if not _stations.has(station_id) or unlocked_lookup.has(station_id):
			return false
		unlocked_lookup[station_id] = true

	for station_id in _station_ids:
		var station: ProductionStation = _stations[station_id] as ProductionStation
		var data: ProductionStationData = station.get_station_data()
		if data == null:
			return false
		if data.starts_unlocked and not unlocked_lookup.has(station_id):
			return false
		if not unlocked_lookup.has(station_id) and station.has_pending_orders():
			return false
	return true


func restore_unlocked_station_ids(value: Variant) -> bool:
	if not can_restore_unlocked_station_ids(value):
		return false

	var unlocked_lookup: Dictionary = {}
	for station_id_variant in value:
		unlocked_lookup[str(station_id_variant)] = true

	var previous_states: Dictionary = {}
	for station_id in _station_ids:
		previous_states[station_id] = is_station_unlocked(station_id)

	for station_id in _station_ids:
		var should_be_unlocked: bool = unlocked_lookup.has(station_id)
		if not set_station_unlocked(station_id, should_be_unlocked):
			for rollback_id in _station_ids:
				set_station_unlocked(
					rollback_id,
					bool(previous_states.get(rollback_id, false))
				)
			return false
	return true


func get_unlocked_station_ids() -> Array[String]:
	var result: Array[String] = []

	if not _initialized:
		return result

	for station_id in _station_ids:
		var station: ProductionStation = _stations[station_id]
		if station.is_unlocked():
			result.append(station_id)

	return result


func is_station_unlocked(station_id: String) -> bool:
	var station: ProductionStation = get_station(station_id)
	return station != null and station.is_unlocked()


func set_station_unlocked(station_id: String, value: bool) -> bool:
	var station: ProductionStation = get_station(station_id)
	if station == null:
		return false

	return station.set_unlocked(value)


func get_station_status(station_id: String) -> Dictionary:
	var station: ProductionStation = get_station(station_id)
	if station == null:
		return {}

	return {
		"station_id": station_id,
		"is_unlocked": station.is_unlocked(),
		"is_cooking": station.is_cooking(),
		"active_order": station.get_active_order(),
		"queue_size": station.get_queue_size(),
		"progress": station.get_progress(),
		"production_speed_multiplier": station.get_production_speed_multiplier(),
		"employee_efficiency_multiplier": station.get_employee_efficiency_multiplier()
	}


# --------------------------------------------------
# Order routing
# --------------------------------------------------

func can_route_order(order: Dictionary) -> bool:
	if not _initialized or order.is_empty():
		return false

	var station_id: Variant = order.get("production_station_id")
	if typeof(station_id) != TYPE_STRING:
		return false

	var station: ProductionStation = get_station(str(station_id))
	return station != null and station.can_accept_order(order)


func route_order(order: Dictionary) -> bool:
	if not _initialized:
		order_routing_failed.emit(REASON_NOT_INITIALIZED)
		return false

	if order.is_empty():
		order_routing_failed.emit(REASON_INVALID_ORDER)
		return false

	var station_id: Variant = order.get("production_station_id")
	if typeof(station_id) != TYPE_STRING or str(station_id).strip_edges().is_empty():
		order_routing_failed.emit(REASON_INVALID_ORDER)
		return false

	var stable_station_id: String = str(station_id)
	var station: ProductionStation = get_station(stable_station_id)

	if station == null:
		order_routing_failed.emit(REASON_STATION_NOT_FOUND)
		return false

	if not station.queue_order(order):
		order_routing_failed.emit(REASON_STATION_REJECTED)
		return false

	order_routed.emit(
		stable_station_id,
		order.duplicate(true)
	)
	return true


# --------------------------------------------------
# Station controls and aggregate queries
# --------------------------------------------------

func accelerate_station(station_id: String) -> bool:
	var station: ProductionStation = get_station(station_id)
	if station == null or not station.is_cooking():
		return false

	station.accelerate_cooking()
	return true


func set_station_production_speed_multiplier(
	station_id: String,
	multiplier: float
) -> bool:
	var station: ProductionStation = get_station(station_id)
	if station == null:
		return false

	return station.set_production_speed_multiplier(multiplier)


func set_station_employee_efficiency_multiplier(
	station_id: String,
	multiplier: float
) -> bool:
	var station: ProductionStation = get_station(station_id)
	if station == null:
		return false
	return station.set_employee_efficiency_multiplier(multiplier)


func get_station_employee_efficiency_multiplier(station_id: String) -> float:
	var station: ProductionStation = get_station(station_id)
	if station == null:
		return 1.0
	return station.get_employee_efficiency_multiplier()


func get_total_active_stations() -> int:
	var total: int = 0

	if not _initialized:
		return total

	for station_id in _station_ids:
		var station: ProductionStation = _stations[station_id]
		if station.is_cooking():
			total += 1

	return total


func get_total_queued_orders() -> int:
	var total: int = 0

	if not _initialized:
		return total

	for station_id in _station_ids:
		var station: ProductionStation = _stations[station_id]
		total += station.get_queue_size()

	return total


# --------------------------------------------------
# Internal signal forwarding
# --------------------------------------------------

func _connect_station_signals(station: ProductionStation) -> void:
	station.availability_changed.connect(_on_station_availability_changed)
	station.queue_changed.connect(_on_station_queue_changed)
	station.active_order_changed.connect(_on_station_active_order_changed)
	station.progress_changed.connect(_on_station_progress_changed)
	station.cooking_state_changed.connect(_on_station_cooking_state_changed)
	station.order_completed.connect(_on_station_order_completed)
	station.order_rejected.connect(_on_station_order_rejected)


func _on_station_availability_changed(
	station_id: String,
	is_unlocked: bool
) -> void:
	station_availability_changed.emit(station_id, is_unlocked)


func _on_station_queue_changed(
	station_id: String,
	queued_orders: int
) -> void:
	station_queue_changed.emit(station_id, queued_orders)


func _on_station_active_order_changed(
	station_id: String,
	order: Dictionary
) -> void:
	station_active_order_changed.emit(
		station_id,
		order.duplicate(true)
	)


func _on_station_progress_changed(
	station_id: String,
	progress: float
) -> void:
	station_progress_changed.emit(station_id, progress)


func _on_station_cooking_state_changed(
	station_id: String,
	is_cooking: bool
) -> void:
	station_cooking_state_changed.emit(station_id, is_cooking)


func _on_station_order_completed(
	station_id: String,
	order: Dictionary
) -> void:
	station_order_completed.emit(
		station_id,
		order.duplicate(true)
	)


func _on_station_order_rejected(
	station_id: String,
	reason: String
) -> void:
	station_order_rejected.emit(station_id, reason)


func _rollback_created_stations() -> void:
	for station_id in _station_ids:
		var station: ProductionStation = _stations.get(station_id) as ProductionStation
		if station != null and is_instance_valid(station):
			remove_child(station)
			station.queue_free()

	_stations.clear()
	_station_ids.clear()
