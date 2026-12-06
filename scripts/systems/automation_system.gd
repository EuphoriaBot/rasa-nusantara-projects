
class_name AutomationSystem
extends Node

# Dependencies
@export var employee_system: EmployeeSystem
@export var cooking_system: CookingSystem
@export var customer_system: CustomerSystem


func _ready() -> void:
	if (
		employee_system == null
		or cooking_system == null
		or customer_system == null
	):
		push_error(
			"AutomationSystem dependencies are not assigned."
		)
		return

	employee_system.employee_hired.connect(
		_on_employee_hired
	)

	cooking_system.cooking_state_changed.connect(
		_on_cooking_state_changed
	)

	customer_system.customer_count_changed.connect(
		_on_customer_count_changed
	)

	customer_system.service_ready.connect(
		_on_customer_service_ready
	)

	call_deferred("_try_start_next_order")


# Signal handlers
func _on_employee_hired() -> void:
	call_deferred("_try_start_next_order")


func _on_cooking_state_changed(
	is_cooking: bool
) -> void:
	if not is_cooking:
		call_deferred("_try_start_next_order")


func _on_customer_count_changed(
	_waiting: int,
	_capacity: int
) -> void:
	call_deferred("_try_start_next_order")


func _on_customer_service_ready() -> void:
	call_deferred("_try_start_next_order")


# Automatic production
func _try_start_next_order() -> void:
	if not is_inside_tree():
		return

	if get_tree().paused:
		return

	if not employee_system.is_auto_cooking_unlocked():
		return

	if cooking_system.is_cooking():
		return

	if not customer_system.can_start_service():
		return

	cooking_system.try_start_cooking()


# Resume automatic production when gameplay
# becomes active again.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		if not is_node_ready():
			return

		call_deferred("_try_start_next_order")

