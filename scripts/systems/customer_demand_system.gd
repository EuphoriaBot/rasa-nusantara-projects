class_name CustomerDemandSystem
extends Node

## Scales customer arrivals with business growth, restaurant reputation, guest
## facilities, current queue pressure, production backlog, and automation cover.
## The system is runtime-only and does not add fields to Save Schema.

signal demand_updated(snapshot: Dictionary)

const MIN_BUSINESS_LEVEL: int = 1
const MAX_BUSINESS_LEVEL: int = 50
const MIN_ARRIVAL_INTERVAL: float = 1.5
const MAX_ARRIVAL_INTERVAL: float = 8.0
const LEVEL_1_ARRIVAL_INTERVAL: float = 4.5
const LEVEL_10_ARRIVAL_INTERVAL: float = 3.0
const LEVEL_50_ARRIVAL_INTERVAL: float = 2.1
const MIN_REPUTATION_SCORE: int = 20
const MAX_REPUTATION_SCORE: int = 100
const LOW_REPUTATION_INTERVAL_FACTOR: float = 1.08
const HIGH_REPUTATION_INTERVAL_FACTOR: float = 0.92
const FACILITY_ACCELERATION_PER_SATISFACTION_POINT: float = 0.005
const QUEUE_PRESSURE_START_RATIO: float = 0.70
const MAX_QUEUE_PRESSURE_FACTOR: float = 1.50
const QUEUED_ORDERS_PER_STATION_BEFORE_PRESSURE: float = 2.0
const MAX_PRODUCTION_BACKLOG_FACTOR: float = 1.25
const MAX_STAFFING_PRESSURE_FACTOR: float = 1.12

var _customer_system: CustomerSystem
var _reputation_system: RestaurantReputationSystem
var _facility_effect_system: RestaurantFacilityEffectSystem
var _station_manager: ProductionStationManager
var _employee_system: EmployeeSystem
var _business_level: int = 1
var _initialized: bool = false
var _demand_snapshot: Dictionary = {}


func setup(
	customer_system: CustomerSystem,
	business_level: int,
	reputation_system: RestaurantReputationSystem,
	facility_effect_system: RestaurantFacilityEffectSystem,
	station_manager: ProductionStationManager,
	employee_system: EmployeeSystem
) -> bool:
	if _initialized:
		return false
	if (
		not is_instance_valid(customer_system)
		or not is_instance_valid(reputation_system)
		or not is_instance_valid(facility_effect_system)
		or not is_instance_valid(station_manager)
		or not is_instance_valid(employee_system)
	):
		return false
	if not customer_system.is_node_ready():
		return false
	if not reputation_system.is_initialized():
		return false
	if not facility_effect_system.is_initialized():
		return false
	if not station_manager.is_initialized():
		return false
	if business_level < MIN_BUSINESS_LEVEL or business_level > MAX_BUSINESS_LEVEL:
		return false

	_customer_system = customer_system
	_reputation_system = reputation_system
	_facility_effect_system = facility_effect_system
	_station_manager = station_manager
	_employee_system = employee_system
	_business_level = business_level

	_connect_runtime_signals()
	_initialized = true
	if not refresh_demand():
		_disconnect_runtime_signals()
		_initialized = false
		return false
	return true


func is_initialized() -> bool:
	return _initialized


func get_demand_snapshot() -> Dictionary:
	return _demand_snapshot.duplicate(true)


func get_current_arrival_interval() -> float:
	return float(_demand_snapshot.get("arrival_interval_seconds", CustomerSystem.ARRIVAL_INTERVAL))


func get_estimated_customers_per_minute() -> float:
	return float(_demand_snapshot.get("customers_per_minute", 0.0))


func set_business_level(value: int) -> bool:
	if not _initialized:
		return false
	if value < _business_level or value > MAX_BUSINESS_LEVEL:
		return false
	if value == _business_level:
		return refresh_demand()
	_business_level = value
	return refresh_demand()


func refresh_demand() -> bool:
	if not _initialized:
		return false
	if (
		not is_instance_valid(_customer_system)
		or not is_instance_valid(_reputation_system)
		or not is_instance_valid(_facility_effect_system)
		or not is_instance_valid(_station_manager)
		or not is_instance_valid(_employee_system)
	):
		return false

	var capacity: int = maxi(1, _customer_system.get_capacity())
	var current_customers: int = _customer_system.get_waiting_customers()
	var queue_occupancy_ratio: float = clampf(
		float(current_customers) / float(capacity),
		0.0,
		1.0
	)
	var unlocked_station_ids: Array[String] = _station_manager.get_unlocked_station_ids()
	var unlocked_station_count: int = maxi(1, unlocked_station_ids.size())
	var queued_orders: int = _station_manager.get_total_queued_orders()
	var assigned_station_count: int = _employee_system.get_assigned_station_ids().size()
	var has_automation: bool = _employee_system.is_auto_cooking_unlocked()
	var reputation_score: int = _reputation_system.get_reputation_score()
	var total_reviews: int = _reputation_system.get_total_reviews()
	var facility_bonus: int = _facility_effect_system.get_customer_satisfaction_bonus()

	var snapshot: Dictionary = calculate_demand_snapshot(
		_business_level,
		reputation_score,
		total_reviews,
		facility_bonus,
		queue_occupancy_ratio,
		queued_orders,
		unlocked_station_count,
		assigned_station_count,
		has_automation
	)
	if snapshot.is_empty():
		return false

	var arrival_interval: float = float(snapshot["arrival_interval_seconds"])
	if not _customer_system.set_customer_arrival_interval(arrival_interval):
		return false

	var previous_interval: float = float(
		_demand_snapshot.get("arrival_interval_seconds", -1.0)
	)
	_demand_snapshot = snapshot.duplicate(true)
	if previous_interval < 0.0 or not is_equal_approx(previous_interval, arrival_interval):
		demand_updated.emit(_demand_snapshot.duplicate(true))
	return true


static func calculate_base_arrival_interval(
	business_level: int,
	reputation_score: int = 0,
	total_reviews: int = 0,
	customer_satisfaction_bonus: int = 0
) -> float:
	if business_level < MIN_BUSINESS_LEVEL or business_level > MAX_BUSINESS_LEVEL:
		return -1.0
	if total_reviews < 0:
		return -1.0
	if total_reviews > 0 and (
		reputation_score < MIN_REPUTATION_SCORE
		or reputation_score > MAX_REPUTATION_SCORE
	):
		return -1.0
	if customer_satisfaction_bonus < 0 or customer_satisfaction_bonus > RestaurantFacilityEffectSystem.MAX_CUSTOMER_SATISFACTION_BONUS:
		return -1.0

	var business_interval: float
	if business_level <= 10:
		var early_progress: float = float(business_level - 1) / 9.0
		business_interval = lerpf(
			LEVEL_1_ARRIVAL_INTERVAL,
			LEVEL_10_ARRIVAL_INTERVAL,
			early_progress
		)
	else:
		var expansion_progress: float = float(business_level - 10) / 40.0
		business_interval = lerpf(
			LEVEL_10_ARRIVAL_INTERVAL,
			LEVEL_50_ARRIVAL_INTERVAL,
			expansion_progress
		)

	var reputation_factor: float = 1.0
	if total_reviews > 0:
		var reputation_progress: float = clampf(
			float(reputation_score - MIN_REPUTATION_SCORE)
			/ float(MAX_REPUTATION_SCORE - MIN_REPUTATION_SCORE),
			0.0,
			1.0
		)
		reputation_factor = lerpf(
			LOW_REPUTATION_INTERVAL_FACTOR,
			HIGH_REPUTATION_INTERVAL_FACTOR,
			reputation_progress
		)

	var facility_factor: float = 1.0 - (
		float(customer_satisfaction_bonus)
		* FACILITY_ACCELERATION_PER_SATISFACTION_POINT
	)
	return clampf(
		business_interval * reputation_factor * facility_factor,
		MIN_ARRIVAL_INTERVAL,
		MAX_ARRIVAL_INTERVAL
	)


static func calculate_demand_snapshot(
	business_level: int,
	reputation_score: int = 0,
	total_reviews: int = 0,
	customer_satisfaction_bonus: int = 0,
	queue_occupancy_ratio: float = 0.0,
	queued_orders: int = 0,
	unlocked_station_count: int = 1,
	assigned_station_count: int = 0,
	has_automation: bool = false
) -> Dictionary:
	if not is_finite(queue_occupancy_ratio):
		return {}
	if queue_occupancy_ratio < 0.0 or queue_occupancy_ratio > 1.0:
		return {}
	if queued_orders < 0 or unlocked_station_count <= 0 or assigned_station_count < 0:
		return {}
	if assigned_station_count > unlocked_station_count:
		return {}

	var base_interval: float = calculate_base_arrival_interval(
		business_level,
		reputation_score,
		total_reviews,
		customer_satisfaction_bonus
	)
	if base_interval <= 0.0:
		return {}

	var reputation_factor: float = 1.0
	if total_reviews > 0:
		var reputation_progress: float = clampf(
			float(reputation_score - MIN_REPUTATION_SCORE)
			/ float(MAX_REPUTATION_SCORE - MIN_REPUTATION_SCORE),
			0.0,
			1.0
		)
		reputation_factor = lerpf(
			LOW_REPUTATION_INTERVAL_FACTOR,
			HIGH_REPUTATION_INTERVAL_FACTOR,
			reputation_progress
		)
	var facility_factor: float = 1.0 - (
		float(customer_satisfaction_bonus)
		* FACILITY_ACCELERATION_PER_SATISFACTION_POINT
	)
	var queue_pressure_ratio: float = clampf(
		(queue_occupancy_ratio - QUEUE_PRESSURE_START_RATIO)
		/ (1.0 - QUEUE_PRESSURE_START_RATIO),
		0.0,
		1.0
	)
	var queue_pressure_factor: float = lerpf(
		1.0,
		MAX_QUEUE_PRESSURE_FACTOR,
		queue_pressure_ratio
	)
	var backlog_capacity: float = float(unlocked_station_count) * QUEUED_ORDERS_PER_STATION_BEFORE_PRESSURE
	var production_backlog_ratio: float = clampf(
		float(queued_orders) / maxf(1.0, backlog_capacity),
		0.0,
		1.0
	)
	var production_backlog_factor: float = lerpf(
		1.0,
		MAX_PRODUCTION_BACKLOG_FACTOR,
		production_backlog_ratio
	)
	var staffing_coverage: float = 1.0
	var staffing_pressure_factor: float = 1.0
	if has_automation:
		staffing_coverage = clampf(
			float(assigned_station_count) / float(unlocked_station_count),
			0.0,
			1.0
		)
		staffing_pressure_factor = lerpf(
			MAX_STAFFING_PRESSURE_FACTOR,
			1.0,
			staffing_coverage
		)

	var effective_interval: float = clampf(
		base_interval
		* queue_pressure_factor
		* production_backlog_factor
		* staffing_pressure_factor,
		MIN_ARRIVAL_INTERVAL,
		MAX_ARRIVAL_INTERVAL
	)
	return {
		"business_level": business_level,
		"base_arrival_interval_seconds": base_interval,
		"arrival_interval_seconds": effective_interval,
		"customers_per_minute": 60.0 / effective_interval,
		"reputation_factor": reputation_factor,
		"facility_factor": facility_factor,
		"queue_occupancy_ratio": queue_occupancy_ratio,
		"queue_pressure_factor": queue_pressure_factor,
		"queued_orders": queued_orders,
		"production_backlog_ratio": production_backlog_ratio,
		"production_backlog_factor": production_backlog_factor,
		"staffing_coverage": staffing_coverage,
		"staffing_pressure_factor": staffing_pressure_factor,
		"customer_satisfaction_bonus": customer_satisfaction_bonus,
		"unlocked_station_count": unlocked_station_count,
		"assigned_station_count": assigned_station_count,
		"has_automation": has_automation
	}


func _connect_runtime_signals() -> void:
	_connect_signal(_customer_system, "customer_count_changed", Callable(self, "_on_customer_count_changed"))
	_connect_signal(_station_manager, "station_queue_changed", Callable(self, "_on_station_queue_changed"))
	_connect_signal(_station_manager, "station_active_order_changed", Callable(self, "_on_station_active_order_changed"))
	_connect_signal(_station_manager, "station_availability_changed", Callable(self, "_on_station_availability_changed"))
	_connect_signal(_employee_system, "employee_roster_changed", Callable(self, "_on_employee_roster_changed"))
	_connect_signal(_employee_system, "employee_assignment_changed", Callable(self, "_on_employee_assignment_changed"))
	_connect_signal(_reputation_system, "reputation_updated", Callable(self, "_on_reputation_updated"))


func _disconnect_runtime_signals() -> void:
	_disconnect_signal(_customer_system, "customer_count_changed", Callable(self, "_on_customer_count_changed"))
	_disconnect_signal(_station_manager, "station_queue_changed", Callable(self, "_on_station_queue_changed"))
	_disconnect_signal(_station_manager, "station_active_order_changed", Callable(self, "_on_station_active_order_changed"))
	_disconnect_signal(_station_manager, "station_availability_changed", Callable(self, "_on_station_availability_changed"))
	_disconnect_signal(_employee_system, "employee_roster_changed", Callable(self, "_on_employee_roster_changed"))
	_disconnect_signal(_employee_system, "employee_assignment_changed", Callable(self, "_on_employee_assignment_changed"))
	_disconnect_signal(_reputation_system, "reputation_updated", Callable(self, "_on_reputation_updated"))


func _connect_signal(source: Object, signal_name: String, callback: Callable) -> void:
	if source != null and source.has_signal(signal_name) and not source.is_connected(signal_name, callback):
		source.connect(signal_name, callback)


func _disconnect_signal(source: Object, signal_name: String, callback: Callable) -> void:
	if source != null and source.has_signal(signal_name) and source.is_connected(signal_name, callback):
		source.disconnect(signal_name, callback)


func _on_customer_count_changed(_waiting: int, _capacity: int) -> void:
	if _initialized:
		refresh_demand()


func _on_employee_roster_changed() -> void:
	if _initialized:
		refresh_demand()


func _on_station_queue_changed(_station_id: String, _queued_orders: int) -> void:
	if _initialized:
		refresh_demand()


func _on_station_active_order_changed(_station_id: String, _order: Dictionary) -> void:
	if _initialized:
		refresh_demand()


func _on_station_availability_changed(_station_id: String, _is_unlocked: bool) -> void:
	if _initialized:
		refresh_demand()


func _on_employee_assignment_changed(
	_employee_id: String,
	_previous_station_id: String,
	_new_station_id: String
) -> void:
	if _initialized:
		refresh_demand()


func _on_reputation_updated(_snapshot: Dictionary, _latest_review: Dictionary) -> void:
	if _initialized:
		refresh_demand()


func _exit_tree() -> void:
	_disconnect_runtime_signals()
