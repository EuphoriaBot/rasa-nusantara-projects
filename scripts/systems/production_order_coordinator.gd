class_name ProductionOrderCoordinator
extends Node

signal order_routed(station_id: String, order: Dictionary)
signal order_routing_failed(station_id: String, order: Dictionary, reason: String)
signal order_prepared(station_id: String, order: Dictionary)
signal order_completed(station_id: String, order: Dictionary)
signal order_completion_failed(station_id: String, order: Dictionary, reason: String)

const OrderStatus = preload("res://scripts/core/order_status.gd")

var _customer_system: CustomerSystem
var _station_manager: ProductionStationManager
var _initialized: bool = false
var _intake_in_progress: bool = false
var _pending_completions: Array[Dictionary] = []
var _completion_worker_active: bool = false


func setup(
	customer_system: CustomerSystem,
	station_manager: ProductionStationManager
) -> bool:
	if _initialized:
		return false

	if not is_instance_valid(customer_system):
		return false
	if not is_instance_valid(station_manager):
		return false
	if not customer_system.has_product_order_system():
		return false
	if not customer_system.is_visual_mode():
		return false
	if not station_manager.is_initialized():
		return false

	_customer_system = customer_system
	_station_manager = station_manager

	_station_manager.station_active_order_changed.connect(
		_on_station_active_order_changed
	)
	_station_manager.station_order_completed.connect(
		_on_station_order_completed
	)
	_station_manager.order_routing_failed.connect(
		_on_manager_order_routing_failed
	)
	_station_manager.station_order_rejected.connect(
		_on_station_order_rejected
	)

	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func is_intake_in_progress() -> bool:
	return _intake_in_progress


func get_pending_completion_count() -> int:
	return _pending_completions.size()


# Accepts one customer from the order line and routes its immutable snapshot
# to the facility selected by production_station_id.
func try_accept_next_customer_order(
	allowed_station_ids: Array[String] = []
) -> Dictionary:
	if not _initialized or _intake_in_progress:
		return {}

	_intake_in_progress = true
	var accepted_order: Dictionary = await _customer_system.try_accept_next_customer_order(
		allowed_station_ids
	)
	if accepted_order.is_empty():
		_intake_in_progress = false
		return {}

	var customer_id: int = int(accepted_order.get("customer_id", -1))
	if customer_id <= 0 or not _station_manager.can_route_order(accepted_order):
		_intake_in_progress = false
		order_routing_failed.emit(
			str(accepted_order.get("production_station_id", "")),
			accepted_order.duplicate(true),
			"station_cannot_accept_order"
		)
		push_error("Accepted customer order has no available production station.")
		return {}

	if not _station_manager.route_order(accepted_order):
		_intake_in_progress = false
		order_routing_failed.emit(
			str(accepted_order.get("production_station_id", "")),
			accepted_order.duplicate(true),
			"station_rejected_order"
		)
		push_error("ProductionStationManager rejected an accepted customer order.")
		return {}

	# A station that was idle starts synchronously during route_order and may
	# already have advanced the tracked order to PREPARING. Orders entering a
	# busy station remain WAITING in CustomerSystem until this point.
	var tracked_order: Dictionary = _customer_system.get_order_for_customer(
		customer_id
	)
	if str(tracked_order.get("status", "")) == OrderStatus.WAITING:
		if not _customer_system.update_customer_order_status(
			customer_id,
			OrderStatus.QUEUED
		):
			_intake_in_progress = false
			push_error("Routed customer order could not enter QUEUED state.")
			return {}
		tracked_order = _customer_system.get_order_for_customer(customer_id)

	if str(tracked_order.get("status", "")) not in [
		OrderStatus.QUEUED,
		OrderStatus.PREPARING
	]:
		_intake_in_progress = false
		push_error("Routed customer order has an unexpected lifecycle state.")
		return {}

	_intake_in_progress = false
	order_routed.emit(
		str(accepted_order.get("production_station_id", "")),
		tracked_order.duplicate(true)
	)
	return tracked_order


func _on_station_active_order_changed(
	station_id: String,
	station_order: Dictionary
) -> void:
	if not _initialized or station_order.is_empty():
		return

	var customer_id_value: Variant = station_order.get("customer_id")
	if typeof(customer_id_value) != TYPE_INT:
		return

	var customer_id: int = int(customer_id_value)
	var tracked_order: Dictionary = _customer_system.get_order_for_customer(
		customer_id
	)
	if tracked_order.is_empty():
		return

	if not _same_order_identity(tracked_order, station_order):
		push_error("Production station active order does not match its customer record.")
		return

	if str(station_order.get("production_station_id", "")) != station_id:
		push_error("Production station emitted an order for the wrong station ID.")
		return

	var current_status: String = str(tracked_order.get("status", ""))
	if current_status == OrderStatus.WAITING:
		if not _customer_system.update_customer_order_status(
			customer_id,
			OrderStatus.QUEUED
		):
			push_error("Customer order could not enter QUEUED before production.")
			return
		current_status = OrderStatus.QUEUED

	if current_status == OrderStatus.QUEUED:
		if not _customer_system.update_customer_order_status(
			customer_id,
			OrderStatus.PREPARING
		):
			push_error("Customer order could not enter PREPARING state.")
	elif current_status != OrderStatus.PREPARING:
		push_error("Station activated a customer order in an invalid state.")


func _on_station_order_completed(
	station_id: String,
	completed_order: Dictionary
) -> void:
	if not _initialized or completed_order.is_empty():
		return

	var customer_id_value: Variant = completed_order.get("customer_id")
	if typeof(customer_id_value) != TYPE_INT:
		order_completion_failed.emit(
			station_id,
			completed_order.duplicate(true),
			"invalid_customer_id"
		)
		return

	var customer_id: int = int(customer_id_value)
	if str(completed_order.get("production_station_id", "")) != station_id:
		order_completion_failed.emit(
			station_id,
			completed_order.duplicate(true),
			"completed_station_id_mismatch"
		)
		return

	var tracked_order: Dictionary = _customer_system.get_order_for_customer(
		customer_id
	)
	if tracked_order.is_empty():
		order_completion_failed.emit(
			station_id,
			completed_order.duplicate(true),
			"customer_order_not_found"
		)
		return

	if not _same_order_identity(tracked_order, completed_order):
		order_completion_failed.emit(
			station_id,
			completed_order.duplicate(true),
			"completed_order_identity_mismatch"
		)
		return

	if str(tracked_order.get("status", "")) != OrderStatus.PREPARING:
		order_completion_failed.emit(
			station_id,
			completed_order.duplicate(true),
			"customer_order_not_preparing"
		)
		return

	_pending_completions.append({
		"station_id": station_id,
		"order": completed_order.duplicate(true)
	})

	# This event represents the food becoming ready. It intentionally precedes
	# customer departure animation and final sale bookkeeping.
	order_prepared.emit(
		station_id,
		completed_order.duplicate(true)
	)

	if not _completion_worker_active:
		_completion_worker_active = true
		call_deferred("_process_completion_queue")


func _process_completion_queue() -> void:
	while not _pending_completions.is_empty():
		var completion: Dictionary = _pending_completions.pop_front()
		var station_id: String = str(completion.get("station_id", ""))
		var completed_order: Dictionary = completion.get("order", {}).duplicate(true)
		var succeeded: bool = await _customer_system.complete_waiting_customer_order(
			completed_order
		)

		if succeeded:
			order_completed.emit(
				station_id,
				completed_order.duplicate(true)
			)
		else:
			order_completion_failed.emit(
				station_id,
				completed_order.duplicate(true),
				"customer_service_or_sale_failed"
			)
			push_error("Completed station order could not finish customer service.")

	_completion_worker_active = false


func _on_manager_order_routing_failed(reason: String) -> void:
	push_warning("Production order routing failed: %s" % reason)


func _on_station_order_rejected(
	station_id: String,
	reason: String
) -> void:
	push_warning(
		"Production station %s rejected an order: %s" % [station_id, reason]
	)


func _same_order_identity(
	left_order: Dictionary,
	right_order: Dictionary
) -> bool:
	var identity_fields: Array[String] = [
		"session_id",
		"order_id",
		"customer_id",
		"product_id",
		"product_name",
		"sale_price",
		"cooking_duration",
		"production_station_id"
	]

	for field_name in identity_fields:
		if not left_order.has(field_name) or not right_order.has(field_name):
			return false
		if left_order[field_name] != right_order[field_name]:
			return false

	return true
