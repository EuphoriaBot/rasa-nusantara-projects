extends Node2D

const CUSTOMER_SYSTEM_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)
const CUSTOMER_PATH_SCENE = preload(
	"res://scenes/customers/customer_path.tscn"
)
const PRODUCT_CATALOG = preload(
	"res://data/products/product_catalog.tres"
)
const EMPLOYEE_DATA = preload("res://data/employees/mas_joko.tres")
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]
const OrderStatus = preload("res://scripts/core/order_status.gd")

var _queue: CustomerQueueController
var _customer_system: CustomerSystem
var _station_manager: ProductionStationManager
var _coordinator
var _employee_system: EmployeeSystem
var _sale_amounts: Array[int] = []
var _completed_order_ids: Array[int] = []
var _prepared_order_ids: Array[int] = []
var _completion_failures: int = 0
var _original_economy: Dictionary = {}
var _money_before: int = 0


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	_original_economy = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not _original_economy.is_empty())
	_money_before = GameState.get_money()

	# Build the exact same station/menu/order dependencies used by Main.
	_station_manager = ProductionStationManager.new()
	add_child(_station_manager)
	assert(_station_manager.setup(STATION_RESOURCES))
	assert(_station_manager.get_unlocked_station_ids() == ["drink_counter"])
	print("[PASS] Main gameplay station resources initialize with correct unlocks")

	var unlock_system := ProductUnlockSystem.new()
	add_child(unlock_system)
	assert(unlock_system.setup(PRODUCT_CATALOG))

	var menu_system := ProductMenuSystem.new()
	add_child(menu_system)
	assert(
		menu_system.setup(
			PRODUCT_CATALOG,
			unlock_system,
			_station_manager.get_unlocked_station_ids(),
			3
		)
	)
	assert(menu_system.get_orderable_product_ids() == ["es_teh"])

	var order_system := CustomerOrderSystem.new()
	add_child(order_system)
	assert(order_system.setup(menu_system, 82631))

	_queue = CustomerQueueController.new()
	_queue.name = "CustomerQueueController"
	_queue.customer_move_speed = 1800.0
	add_child(_queue)

	var customer_path: Node2D = CUSTOMER_PATH_SCENE.instantiate() as Node2D
	add_child(customer_path)

	_customer_system = CUSTOMER_SYSTEM_SCENE.instantiate() as CustomerSystem
	add_child(_customer_system)
	(_customer_system.get_node("ArrivalTimer") as Timer).stop()
	assert(_customer_system.setup_order_system(order_system))
	assert(_customer_system.setup_visual_queue(_queue, customer_path))

	var coordinator_script = preload(
		"res://scripts/systems/production_order_coordinator.gd"
	)
	_coordinator = coordinator_script.new()
	add_child(_coordinator)
	assert(_coordinator.setup(_customer_system, _station_manager))

	var employee_snapshot: Dictionary = SaveData.create_default()
	employee_snapshot["employees"]["hired_ids"] = ["mas_joko"]
	employee_snapshot["employees"]["station_assignments"] = {
		"mas_joko": "drink_counter"
	}
	employee_snapshot["employees"]["employee_progress"] = {
		"mas_joko": {"total_experience": 0}
	}
	_employee_system = EmployeeSystem.new()
	_employee_system.employee_data = EMPLOYEE_DATA
	add_child(_employee_system)
	assert(_employee_system.restore_employee_progress(employee_snapshot))
	assert(_employee_system.setup_station_assignments(_station_manager))
	assert(_employee_system.setup_production_progression(_coordinator))

	_customer_system.sale_completed.connect(_on_sale_completed)
	_coordinator.order_prepared.connect(_on_order_prepared)
	_coordinator.order_completed.connect(_on_order_completed)
	_coordinator.order_completion_failed.connect(_on_order_completion_failed)

	assert(await _wait_until_queue_can_accept(180))
	print("[PASS] Production order coordinator test initialization")

	# First customer is routed to the drink counter and begins immediately.
	var first_order: Dictionary = await _coordinator.try_accept_next_customer_order()
	assert(not first_order.is_empty())
	assert(int(first_order.get("customer_id", -1)) == 1)
	assert(str(first_order.get("status", "")) == OrderStatus.PREPARING)
	assert(_station_manager.get_station("drink_counter").is_cooking())
	assert(_customer_system.get_customers_waiting_for_food() == 1)
	print("[PASS] First customer order is routed and starts production")

	# A second customer can order while the first order is still cooking.
	assert(await _queue.add_customer())
	var second_order: Dictionary = await _coordinator.try_accept_next_customer_order()
	assert(not second_order.is_empty())
	assert(int(second_order.get("customer_id", -1)) == 2)
	assert(str(second_order.get("status", "")) == OrderStatus.QUEUED)
	assert(_station_manager.get_station("drink_counter").get_queue_size() == 1)
	assert(_customer_system.get_tracked_order_count() == 2)
	assert(_customer_system.get_customers_waiting_for_food() == 2)
	print("[PASS] Second customer order queues independently while first cooks")

	# Completing the first order automatically starts the second one.
	for _tap_index in range(6):
		assert(_station_manager.accelerate_station("drink_counter"))
	assert(_station_manager.get_station("drink_counter").is_cooking())
	var second_tracked: Dictionary = _customer_system.get_order_for_customer(2)
	assert(str(second_tracked.get("status", "")) == OrderStatus.PREPARING)
	assert(await _wait_for_completed_count(1, 300))
	assert(_completed_order_ids == [int(first_order["order_id"])])
	assert(_prepared_order_ids.has(int(first_order["order_id"])))
	assert(_sale_amounts.size() == 1)
	var first_net_value: int = (
		int(first_order["sale_price"])
		- int(first_order.get("ingredient_cost", 0))
	)
	assert(_sale_amounts[0] == first_net_value)
	print("[PASS] First sale completes and next queued station order starts")

	# The second order may have progressed while the first customer's exit
	# animation and waiting-area compaction were being awaited. Accelerate only
	# while the station is still cooking; do not assume six taps are always
	# needed, because elapsed frame time is intentionally asynchronous.
	var drink_station: ProductionStation = (
		_station_manager.get_station("drink_counter")
	)
	while drink_station.is_cooking():
		assert(_station_manager.accelerate_station("drink_counter"))
	assert(await _wait_for_completed_count(2, 240))
	assert(_completion_failures == 0)
	assert(_sale_amounts.size() == 2)
	assert(_completed_order_ids.size() == 2)
	assert(_prepared_order_ids.has(int(first_order["order_id"])))
	assert(_prepared_order_ids.has(int(second_order["order_id"])))
	assert(_prepared_order_ids.size() == 2)
	assert(_customer_system.get_tracked_order_count() == 0)
	assert(_customer_system.get_customers_waiting_for_food() == 0)
	assert(_customer_system.get_waiting_customers() == 0)
	assert(_station_manager.get_total_active_stations() == 0)
	var expected_net_total: int = (
		int(first_order["sale_price"])
		- int(first_order.get("ingredient_cost", 0))
		+ int(second_order["sale_price"])
		- int(second_order.get("ingredient_cost", 0))
	)
	assert(GameState.get_money() == _money_before + expected_net_total)
	assert(_employee_system.get_employee_experience("mas_joko") == 20)
	print("[PASS] Successful served orders award employee EXP through the production coordinator")
	print("[PASS] Second sale credits net revenue with independent customer cleanup")

	# Replaying a completed station snapshot cannot sell or serve the same order again.
	var duplicate_completed: Dictionary = first_order.duplicate(true)
	duplicate_completed["status"] = OrderStatus.COMPLETED
	var duplicate_completion_succeeded: bool = await _customer_system.complete_waiting_customer_order(
		duplicate_completed
	)
	assert(not duplicate_completion_succeeded)
	assert(_sale_amounts.size() == 2)
	print("[PASS] Duplicate customer completion and sale are rejected")

	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All ProductionOrderCoordinator tests passed!")


func _wait_until_queue_can_accept(max_frames: int) -> bool:
	for _frame_index in range(max_frames):
		if _queue.can_start_service():
			return true
		await get_tree().process_frame
	return _queue.can_start_service()


func _wait_for_completed_count(
	expected_count: int,
	max_frames: int
) -> bool:
	for _frame_index in range(max_frames):
		if _completed_order_ids.size() >= expected_count:
			return true
		await get_tree().process_frame
	return _completed_order_ids.size() >= expected_count


func _on_order_prepared(
	_station_id: String,
	order: Dictionary
) -> void:
	_prepared_order_ids.append(int(order.get("order_id", -1)))


func _on_sale_completed(amount: int) -> void:
	_sale_amounts.append(amount)


func _on_order_completed(
	_station_id: String,
	order: Dictionary
) -> void:
	_completed_order_ids.append(int(order.get("order_id", -1)))


func _on_order_completion_failed(
	_station_id: String,
	_order: Dictionary,
	_reason: String
) -> void:
	_completion_failures += 1
