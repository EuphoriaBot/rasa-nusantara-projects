extends Node

const DRINK_COUNTER: ProductionStationData = preload(
	"res://data/stations/drink_counter.tres"
)
const FRYER: ProductionStationData = preload(
	"res://data/stations/fryer.tres"
)

var _drink_completions: Array[Dictionary] = []
var _fryer_completions: Array[Dictionary] = []


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	var drink_station: ProductionStation = _create_station(
		DRINK_COUNTER
	)
	var fryer_station: ProductionStation = _create_station(
		FRYER
	)

	assert(drink_station.is_initialized())
	assert(drink_station.is_unlocked())
	assert(not fryer_station.is_unlocked())
	print("[PASS] Station setup and initial unlock state")

	drink_station.order_completed.connect(_on_drink_order_completed)
	fryer_station.order_completed.connect(_on_fryer_order_completed)

	# Locked stations reject production until explicitly unlocked.
	var fryer_order: Dictionary = _make_order(
		"fryer",
		2,
		"pisang_goreng",
		2.0
	)
	assert(not fryer_station.queue_order(fryer_order))
	assert(not fryer_station.is_cooking())
	assert(fryer_station.set_unlocked(true))
	assert(fryer_station.is_unlocked())
	print("[PASS] Locked station prevents order intake")

	# Orders must be routed to the station that matches their product data.
	assert(not drink_station.queue_order(fryer_order))
	assert(not drink_station.can_accept_order(fryer_order))
	print("[PASS] Station rejects orders for a different station")

	# Invalid or incomplete order snapshots are rejected.
	assert(not drink_station.queue_order({}))

	var invalid_order: Dictionary = _make_order(
		"drink_counter",
		3,
		"es_teh",
		-1.0
	)
	assert(not drink_station.queue_order(invalid_order))

	invalid_order = _make_order(
		"drink_counter",
		4,
		"es_teh",
		2.0
	)
	invalid_order["status"] = "completed"
	assert(not drink_station.queue_order(invalid_order))
	print("[PASS] Invalid order snapshot rejection")

	# One station processes one active order and stores subsequent orders
	# in its own FIFO queue.
	var first_drink_order: Dictionary = _make_order(
		"drink_counter",
		10,
		"es_teh",
		2.0
	)
	var second_drink_order: Dictionary = _make_order(
		"drink_counter",
		11,
		"es_jeruk",
		2.0
	)

	assert(drink_station.queue_order(first_drink_order))
	assert(drink_station.is_cooking())
	assert(drink_station.get_active_order()["order_id"] == 10)
	assert(drink_station.get_active_order()["status"] == "preparing")
	assert(drink_station.queue_order(second_drink_order))
	assert(drink_station.get_queue_size() == 1)
	assert(not drink_station.can_accept_order(second_drink_order))
	assert(not drink_station.queue_order(second_drink_order))
	print("[PASS] Per-station FIFO queue and duplicate pending order protection")

	# The queued order is a deep snapshot and cannot be altered by its caller.
	second_drink_order["sale_price"] = 999999
	assert(
		drink_station.get_queued_orders()[0]["sale_price"] == 5000
	)
	print("[PASS] Queued order snapshot isolation")

	# Another unlocked station can cook at the same time independently.
	assert(fryer_station.queue_order(fryer_order))
	assert(drink_station.is_cooking())
	assert(fryer_station.is_cooking())
	print("[PASS] Multiple stations can produce simultaneously")

	# Tapping advances only the station receiving the interaction.
	drink_station.accelerate_cooking()
	assert(drink_station.get_progress() > 0.0)
	assert(fryer_station.get_progress() == 0.0)
	print("[PASS] Cooking acceleration is isolated per station")

	# Finish the first drink order. The next drink order starts automatically,
	# while the fryer keeps its own independent active order.
	for _tap_index in range(4):
		drink_station.accelerate_cooking()

	assert(_drink_completions.size() == 1)
	assert(_drink_completions[0]["order_id"] == 10)
	assert(_drink_completions[0]["status"] == "completed")
	assert(drink_station.is_cooking())
	assert(drink_station.get_active_order()["order_id"] == 11)
	assert(not fryer_station.get_active_order().is_empty())
	print("[PASS] Station starts its next queued order after completion")

	# Finish the second drink order without affecting the fryer.
	for _tap_index in range(4):
		drink_station.accelerate_cooking()

	assert(_drink_completions.size() == 2)
	assert(_drink_completions[1]["order_id"] == 11)
	assert(not drink_station.is_cooking())
	assert(fryer_station.is_cooking())
	print("[PASS] Completing one station does not stop another station")

	# Locking an occupied station is blocked to avoid abandoning work.
	assert(not fryer_station.set_unlocked(false))
	assert(fryer_station.is_unlocked())
	print("[PASS] Busy station cannot be locked")

	for _tap_index in range(4):
		fryer_station.accelerate_cooking()

	assert(_fryer_completions.size() == 1)
	assert(_fryer_completions[0]["order_id"] == 2)
	assert(not fryer_station.is_cooking())
	print("[PASS] Independent station completion")

	# Per-station speed multiplier applies to subsequently started orders.
	assert(drink_station.set_production_speed_multiplier(2.0))
	var fast_order: Dictionary = _make_order(
		"drink_counter",
		12,
		"kopi_tubruk",
		4.0
	)
	assert(drink_station.queue_order(fast_order))
	assert(
		is_equal_approx(
			drink_station.get_current_cooking_duration(),
			2.0
		)
	)
	assert(not drink_station.set_production_speed_multiplier(0.0))
	print("[PASS] Per-station production speed multiplier")

	# Finish final order and ensure no work remains in either station.
	for _tap_index in range(4):
		drink_station.accelerate_cooking()

	assert(not drink_station.has_pending_orders())
	assert(not fryer_station.has_pending_orders())
	assert(_drink_completions.size() == 3)
	print("[PASS] Station returns to idle after its queue is empty")

	print("[SUCCESS] All ProductionStation tests passed!")


func _create_station(data: ProductionStationData) -> ProductionStation:
	var station := ProductionStation.new()
	station.name = data.station_id.capitalize()
	add_child(station)
	assert(station.setup(data))
	return station


func _make_order(
	station_id: String,
	order_id: int,
	product_id: String,
	cooking_duration: float
) -> Dictionary:
	return {
		"session_id": "production-station-test",
		"order_id": order_id,
		"customer_id": order_id,
		"product_id": product_id,
		"product_name": product_id.capitalize(),
		"sale_price": 5000,
		"cooking_duration": cooking_duration,
		"production_station_id": station_id,
		"status": "waiting"
	}


func _on_drink_order_completed(
	_station_id: String,
	order: Dictionary
) -> void:
	_drink_completions.append(order.duplicate(true))


func _on_fryer_order_completed(
	_station_id: String,
	order: Dictionary
) -> void:
	_fryer_completions.append(order.duplicate(true))
