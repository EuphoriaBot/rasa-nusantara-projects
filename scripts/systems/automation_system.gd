class_name AutomationSystem
extends Node

# Existing dependencies remain available for legacy scenes and tests.
@export var employee_system: EmployeeSystem
@export var cooking_system: CookingSystem
@export var customer_system: CustomerSystem

# Assigned by Main after the station manager and customer queue are ready.
var production_order_coordinator
var _station_runtime: bool = false
var _station_intake_loop_active: bool = false
var _legacy_runtime_initialized: bool = false


func _ready() -> void:
	# Main configures the station coordinator in its _ready(). Deferring this
	# setup guarantees the new route is selected before automation starts.
	call_deferred("_initialize_runtime")


func _initialize_runtime() -> void:
	if not is_inside_tree() or _legacy_runtime_initialized:
		return

	if (
		production_order_coordinator != null
		and production_order_coordinator.is_initialized()
	):
		if employee_system == null or customer_system == null:
			push_error("Station automation dependencies are not assigned.")
			return

		_station_runtime = true
		employee_system.employee_hired.connect(_on_employee_hired)
		employee_system.employee_assignment_changed.connect(
			_on_employee_assignment_changed
		)
		customer_system.customer_count_changed.connect(_on_customer_count_changed)
		customer_system.service_ready.connect(_on_customer_service_ready)
		_legacy_runtime_initialized = true
		call_deferred("_try_start_next_order")
		return

	# Backward-compatible path for scenes that still use one CookingSystem.
	if (
		employee_system == null
		or cooking_system == null
		or customer_system == null
	):
		push_error("AutomationSystem dependencies are not assigned.")
		return

	employee_system.employee_hired.connect(_on_employee_hired)
	cooking_system.cooking_state_changed.connect(_on_cooking_state_changed)
	customer_system.customer_count_changed.connect(_on_customer_count_changed)
	customer_system.service_ready.connect(_on_customer_service_ready)
	_legacy_runtime_initialized = true
	call_deferred("_try_start_next_order")


# Signal handlers
func _on_employee_hired() -> void:
	call_deferred("_try_start_next_order")


func _on_employee_assignment_changed(
	_employee_id: String,
	_previous_station_id: String,
	_new_station_id: String
) -> void:
	call_deferred("_try_start_next_order")


func _on_cooking_state_changed(is_cooking: bool) -> void:
	if not is_cooking:
		call_deferred("_try_start_next_order")


func _on_customer_count_changed(
	_waiting: int,
	_capacity: int
) -> void:
	call_deferred("_try_start_next_order")


func _on_customer_service_ready() -> void:
	call_deferred("_try_start_next_order")


# Automatic production. The station mode continuously accepts available
# customers; the manager itself decides which station receives each order.
func _try_start_next_order() -> void:
	if not is_inside_tree() or get_tree().paused:
		return
	if not employee_system.is_auto_cooking_unlocked():
		return

	if _station_runtime:
		if _station_intake_loop_active:
			return
		_station_intake_loop_active = true
		while (
			is_inside_tree()
			and not get_tree().paused
			and employee_system.is_auto_cooking_unlocked()
			and customer_system.can_start_service()
		):
			# Automatic intake is limited to facilities with an assigned
			# employee. Player taps can still operate an unlocked station manually.
			var allowed_station_ids: Array[String] = (
				employee_system.get_assigned_station_ids()
			)
			if allowed_station_ids.is_empty():
				break

			# A worker only accepts products from their assigned station(s). If
			# the active menu has no matching product, wait for a menu or
			# assignment change instead of generating a predictable warning.
			if not customer_system.can_generate_order(allowed_station_ids):
				break

			var accepted_order: Dictionary = await production_order_coordinator.try_accept_next_customer_order(
				allowed_station_ids
			)
			if accepted_order.is_empty():
				break
		_station_intake_loop_active = false
		return

	if cooking_system.is_cooking():
		return
	if not customer_system.can_start_service():
		return
	cooking_system.try_start_cooking()


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		if not is_node_ready():
			return
		call_deferred("_try_start_next_order")
