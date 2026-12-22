extends Node

const DRINK_COUNTER: ProductionStationData = preload(
	"res://data/stations/drink_counter.tres"
)
const FRYER: ProductionStationData = preload(
	"res://data/stations/fryer.tres"
)
const STOVE: ProductionStationData = preload(
	"res://data/stations/stove.tres"
)
const BOILING_POT: ProductionStationData = preload(
	"res://data/stations/boiling_pot.tres"
)
const GRILL: ProductionStationData = preload(
	"res://data/stations/grill.tres"
)

var _completed_orders: Array[Dictionary] = []
var _routed_order_count: int = 0
var _routing_failure_count: int = 0
var _rejected_order_count: int = 0


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	# Configuration validation must fail before creating any station nodes.
	var empty_manager := ProductionStationManager.new()
	add_child(empty_manager)
	var empty_configuration: Array[ProductionStationData] = []
	assert(not empty_manager.setup(empty_configuration))
	assert(empty_manager.get_child_count() == 0)
	print("[PASS] Empty station configuration rejection")
	empty_manager.queue_free()
	await get_tree().process_frame

	var duplicate_manager := ProductionStationManager.new()
	add_child(duplicate_manager)
	var duplicate_configuration: Array[ProductionStationData] = [
		DRINK_COUNTER,
		DRINK_COUNTER.duplicate(true) as ProductionStationData
	]
	assert(not duplicate_manager.setup(duplicate_configuration))
	assert(duplicate_manager.get_child_count() == 0)
	print("[PASS] Duplicate station ID configuration rejection")
	duplicate_manager.queue_free()
	await get_tree().process_frame

	var invalid_manager := ProductionStationManager.new()
	add_child(invalid_manager)
	var invalid_data: ProductionStationData = (
		FRYER.duplicate(true) as ProductionStationData
	)
	invalid_data.display_name = "   "
	var invalid_configuration: Array[ProductionStationData] = [
		DRINK_COUNTER,
		invalid_data
	]
	assert(not invalid_manager.setup(invalid_configuration))
	assert(invalid_manager.get_child_count() == 0)
	print("[PASS] Invalid station resource rejection without partial setup")
	invalid_manager.queue_free()
	await get_tree().process_frame

	# Initialize all configured facilities in a single manager.
	var manager := ProductionStationManager.new()
	add_child(manager)
	manager.order_routed.connect(_on_order_routed)
	manager.order_routing_failed.connect(_on_order_routing_failed)
	manager.station_order_rejected.connect(_on_station_order_rejected)
	manager.station_order_completed.connect(_on_station_order_completed)

	var station_configuration: Array[ProductionStationData] = [
		DRINK_COUNTER,
		FRYER,
		STOVE,
		BOILING_POT,
		GRILL
	]
	assert(manager.setup(station_configuration))
	assert(manager.is_initialized())
	assert(manager.get_station_ids().size() == 5)
	assert(manager.get_child_count() == 5)
	print("[PASS] Manager initializes all unique station resources")

	# Station lookup and initial unlocked state mirror the resources.
	assert(manager.has_station("drink_counter"))
	assert(manager.get_station("drink_counter") != null)
	assert(manager.is_station_unlocked("drink_counter"))
	assert(not manager.is_station_unlocked("fryer"))
	assert(manager.has_station("grill"))
	assert(not manager.is_station_unlocked("grill"))
	assert(not manager.has_station("unknown_station"))
	assert(manager.get_station("unknown_station") == null)
	assert(manager.get_unlocked_station_ids() == ["drink_counter"])
	print("[PASS] Station lookup and initial availability")

	# Orders are routed by the station ID in their immutable snapshot.
	var drink_order: Dictionary = _make_order(
		"drink_counter",
		1,
		"es_teh",
		2.0
	)
	assert(manager.can_route_order(drink_order))
	assert(manager.route_order(drink_order))
	assert(manager.get_station("drink_counter").is_cooking())
	assert(_routed_order_count == 1)
	print("[PASS] Order routing to matching unlocked station")

	# Locked, missing, and malformed destinations are rejected safely.
	var locked_order: Dictionary = _make_order(
		"fryer",
		2,
		"pisang_goreng",
		2.0
	)
	assert(not manager.can_route_order(locked_order))
	assert(not manager.route_order(locked_order))
	assert(_routing_failure_count == 1)
	assert(_rejected_order_count == 1)

	var missing_order: Dictionary = _make_order(
		"unknown_station",
		3,
		"unknown_product",
		2.0
	)
	assert(not manager.route_order(missing_order))
	assert(_routing_failure_count == 2)

	var malformed_order: Dictionary = {"product_id": "es_teh"}
	assert(not manager.route_order(malformed_order))
	assert(_routing_failure_count == 3)
	print("[PASS] Locked, missing, and malformed order routing rejection")

	# Unlocking exposes the station and permits its orders to enter production.
	assert(manager.set_station_unlocked("fryer", true))
	assert(manager.is_station_unlocked("fryer"))
	assert(manager.set_station_production_speed_multiplier("fryer", 2.0))
	assert(manager.route_order(locked_order))
	assert(manager.get_station("fryer").is_cooking())
	assert(manager.get_unlocked_station_ids().size() == 2)
	print("[PASS] Station availability control and order intake")

	# Independent stations run simultaneously and aggregate state is accurate.
	assert(manager.get_total_active_stations() == 2)
	assert(manager.get_total_queued_orders() == 0)
	assert(manager.get_station_status("drink_counter")["is_cooking"])
	assert(manager.get_station_status("fryer")["is_cooking"])
	print("[PASS] Concurrent production and aggregate station state")

	# Speed changes and acceleration are isolated to the selected station.
	assert(
		is_equal_approx(
			manager.get_station("fryer").get_current_cooking_duration(),
			1.0
		)
	)
	assert(not manager.set_station_production_speed_multiplier("stove", 0.0))
	assert(manager.accelerate_station("drink_counter"))
	assert(not manager.accelerate_station("stove"))
	print("[PASS] Per-station speed and interaction controls")

	# Manager forwards station completion notifications without coupling stations.
	for _tap_index in range(4):
		manager.accelerate_station("drink_counter")
	assert(_completed_orders.size() == 1)
	assert(_completed_orders[0]["order_id"] == 1)
	assert(manager.get_station("fryer").is_cooking())
	assert(manager.get_total_active_stations() == 1)
	print("[PASS] Station completion signal forwarding")

	# Occupied stations cannot be locked or removed from a restored snapshot.
	assert(not manager.set_station_unlocked("fryer", false))
	assert(not manager.can_restore_unlocked_station_ids(["drink_counter"]))
	assert(not manager.restore_unlocked_station_ids(["drink_counter"]))
	assert(manager.is_station_unlocked("drink_counter"))
	assert(manager.is_station_unlocked("fryer"))
	print("[PASS] Busy stations cannot be removed by a save restoration")
	for _tap_index in range(2):
		manager.accelerate_station("fryer")
	assert(not manager.get_station("fryer").has_pending_orders())
	assert(manager.set_station_unlocked("fryer", false))
	assert(not manager.is_station_unlocked("fryer"))
	print("[PASS] Safe station locking and unlocking")

	# Station resource lookups are independent copies.
	var station_data_copy: ProductionStationData = manager.get_station_data("fryer")
	assert(station_data_copy != null)
	station_data_copy.display_name = "Changed Copy"
	assert(manager.get_station_data("fryer").display_name == "Fryer")
	print("[PASS] Station data lookup returns an isolated resource copy")

	# Persisted station ownership is validated and restored atomically.
	assert(manager.can_restore_unlocked_station_ids(["drink_counter", "fryer", "stove", "grill"]))
	assert(manager.restore_unlocked_station_ids(["drink_counter", "fryer", "stove", "grill"]))
	assert(manager.is_station_unlocked("fryer"))
	assert(manager.is_station_unlocked("stove"))
	assert(manager.is_station_unlocked("grill"))
	assert(not manager.is_station_unlocked("boiling_pot"))
	print("[PASS] Saved station ownership restores the requested unlocked facilities")

	assert(not manager.can_restore_unlocked_station_ids(["fryer"]))
	assert(not manager.can_restore_unlocked_station_ids(["drink_counter", "fryer", "fryer"]))
	assert(not manager.can_restore_unlocked_station_ids(["drink_counter", "unknown_station"]))
	assert(not manager.can_restore_unlocked_station_ids("drink_counter"))
	assert(manager.get_unlocked_station_ids() == ["drink_counter", "fryer", "stove", "grill"])
	print("[PASS] Invalid saved station ownership is rejected without partial changes")

	assert(manager.restore_unlocked_station_ids(["drink_counter"]))
	assert(manager.get_unlocked_station_ids() == ["drink_counter"])
	print("[PASS] Restoring the starter-only save safely locks previously purchased idle stations")

	# Unknown station operations fail without modifying other facilities.
	assert(not manager.set_station_unlocked("unknown_station", true))
	assert(not manager.accelerate_station("unknown_station"))
	assert(not manager.set_station_production_speed_multiplier("unknown_station", 2.0))
	assert(manager.get_total_active_stations() == 0)
	print("[PASS] Unknown station operations are safely rejected")

	print("[SUCCESS] All ProductionStationManager tests passed!")


func _make_order(
	station_id: String,
	order_id: int,
	product_id: String,
	cooking_duration: float
) -> Dictionary:
	return {
		"session_id": "production-station-manager-test",
		"order_id": order_id,
		"customer_id": order_id,
		"product_id": product_id,
		"product_name": product_id.capitalize(),
		"sale_price": 5000,
		"cooking_duration": cooking_duration,
		"production_station_id": station_id,
		"status": "waiting"
	}


func _on_order_routed(
	_station_id: String,
	_order: Dictionary
) -> void:
	_routed_order_count += 1


func _on_order_routing_failed(_reason: String) -> void:
	_routing_failure_count += 1


func _on_station_order_rejected(
	_station_id: String,
	_reason: String
) -> void:
	_rejected_order_count += 1


func _on_station_order_completed(
	_station_id: String,
	order: Dictionary
) -> void:
	_completed_orders.append(order.duplicate(true))
