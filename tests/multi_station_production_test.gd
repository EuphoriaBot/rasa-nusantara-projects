extends Node2D

const CUSTOMER_SYSTEM_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const CUSTOMER_PATH_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_path.tscn"
)
const SOURCE_PRODUCT_CATALOG: ProductCatalog = preload(
	"res://data/products/product_catalog.tres"
)
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]
const OrderStatus = preload("res://scripts/core/order_status.gd")

const TEST_PRODUCT_IDS: Array[String] = [
	"es_teh",
	"pisang_goreng",
	"nasi_goreng",
	"bakso",
	"sate_lilit"
]
const TEST_STATION_IDS: Array[String] = [
	"drink_counter",
	"fryer",
	"stove",
	"boiling_pot",
	"grill"
]
const MAX_ACCELERATION_TAPS: int = 40

var _queue: CustomerQueueController
var _customer_system: CustomerSystem
var _station_manager: ProductionStationManager
var _product_unlock_system: ProductUnlockSystem
var _product_menu_system: ProductMenuSystem
var _customer_order_system: CustomerOrderSystem
var _coordinator: ProductionOrderCoordinator

var _accepted_orders: Array[Dictionary] = []
var _completed_orders: Array[Dictionary] = []
var _sale_amounts: Array[int] = []
var _completion_failures: Array[String] = []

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

	# Use copies of the real product definitions. Only the test copies are
	# treated as starting products so every production station can be tested
	# without changing the game's level-based unlock progression.
	var test_catalog: ProductCatalog = _create_test_catalog()
	assert(is_instance_valid(test_catalog))
	assert(test_catalog.is_valid())
	print("[PASS] Five-station test catalog preserves product data")

	_station_manager = ProductionStationManager.new()
	_station_manager.name = "ProductionStationManager"
	add_child(_station_manager)
	assert(_station_manager.setup(STATION_RESOURCES))

	# Unlock locked stations only inside this isolated test fixture.
	for station_id in TEST_STATION_IDS:
		assert(_station_manager.set_station_unlocked(station_id, true))
	assert(_station_manager.get_unlocked_station_ids().size() == 5)
	print("[PASS] All five stations enabled in test fixture only")

	_product_unlock_system = ProductUnlockSystem.new()
	add_child(_product_unlock_system)
	assert(_product_unlock_system.setup(test_catalog))
	assert(_product_unlock_system.get_unlocked_count() == 5)

	_product_menu_system = ProductMenuSystem.new()
	add_child(_product_menu_system)
	assert(
		_product_menu_system.setup(
			test_catalog,
			_product_unlock_system,
			_station_manager.get_unlocked_station_ids(),
			5
		)
	)
	assert(_product_menu_system.get_orderable_product_ids().size() == 5)
	print("[PASS] Each test product is orderable at its matching station")

	_customer_order_system = CustomerOrderSystem.new()
	add_child(_customer_order_system)
	assert(_customer_order_system.setup(_product_menu_system, 251203))

	_queue = CustomerQueueController.new()
	_queue.name = "CustomerQueueController"
	_queue.customer_move_speed = 6000.0
	add_child(_queue)

	var customer_path: Node2D = (
		CUSTOMER_PATH_SCENE.instantiate() as Node2D
	)
	add_child(customer_path)

	_customer_system = (
		CUSTOMER_SYSTEM_SCENE.instantiate() as CustomerSystem
	)
	add_child(_customer_system)
	(_customer_system.get_node("ArrivalTimer") as Timer).stop()
	assert(_customer_system.setup_order_system(_customer_order_system))
	assert(_customer_system.setup_visual_queue(_queue, customer_path))

	_coordinator = ProductionOrderCoordinator.new()
	_coordinator.name = "ProductionOrderCoordinator"
	add_child(_coordinator)
	assert(_coordinator.setup(_customer_system, _station_manager))

	_customer_system.sale_completed.connect(_on_sale_completed)
	_coordinator.order_completed.connect(_on_order_completed)
	_coordinator.order_completion_failed.connect(_on_order_completion_failed)

	assert(await _wait_until_queue_can_accept(240))
	print("[PASS] Multi-station customer flow initialized")

	# Select one product at a time so the expected station for each customer
	# is deterministic while still using the real ProductMenu/Order systems.
	for index in range(TEST_PRODUCT_IDS.size()):
		var product_id: String = TEST_PRODUCT_IDS[index]
		var station_id: String = TEST_STATION_IDS[index]

		if index > 0:
			assert(await _queue.add_customer())

		assert(_select_only_product(product_id))
		assert(_customer_order_system.get_available_product_ids() == [product_id])

		var accepted_order: Dictionary = (
			await _coordinator.try_accept_next_customer_order()
		)
		assert(not accepted_order.is_empty())
		assert(str(accepted_order.get("product_id", "")) == product_id)
		assert(str(accepted_order.get("production_station_id", "")) == station_id)
		assert(str(accepted_order.get("status", "")) == OrderStatus.PREPARING)

		var station: ProductionStation = _station_manager.get_station(station_id)
		assert(is_instance_valid(station))
		assert(station.is_cooking())
		assert(
			int(station.get_active_order().get("customer_id", -1))
			== int(accepted_order.get("customer_id", -2))
		)
		assert(
			is_equal_approx(
				station.get_current_cooking_duration(),
				float(accepted_order["cooking_duration"])
			)
		)

		_accepted_orders.append(accepted_order.duplicate(true))
		print(
			"[PASS] %s routed to %s and started independently"
			% [product_id, station_id]
		)

	assert(_station_manager.get_total_active_stations() == 5)
	assert(_station_manager.get_total_queued_orders() == 0)
	assert(_customer_system.get_tracked_order_count() == 5)
	assert(_customer_system.get_customers_waiting_for_food() == 5)
	print("[PASS] Five different stations produce simultaneously")

	# Completing one facility must not stop the other four.
	assert(_accelerate_station_until_idle("drink_counter"))
	assert(not _station_manager.get_station("drink_counter").is_cooking())
	assert(_station_manager.get_station("fryer").is_cooking())
	assert(_station_manager.get_station("stove").is_cooking())
	assert(_station_manager.get_station("boiling_pot").is_cooking())
	print("[PASS] Drink Counter completion leaves the other stations running")

	assert(_accelerate_station_until_idle("fryer"))
	assert(_station_manager.get_station("stove").is_cooking())
	assert(_station_manager.get_station("boiling_pot").is_cooking())
	print("[PASS] Fryer completion leaves Stove and Boiling Pot running")

	assert(_accelerate_station_until_idle("stove"))
	assert(_station_manager.get_station("boiling_pot").is_cooking())
	assert(_station_manager.get_station("grill").is_cooking())
	print("[PASS] Stove completion leaves Boiling Pot and Grill running")

	assert(_accelerate_station_until_idle("boiling_pot"))
	assert(_station_manager.get_station("grill").is_cooking())
	assert(_accelerate_station_until_idle("grill"))
	assert(await _wait_for_completed_count(5, 900))
	assert(_completion_failures.is_empty())
	print("[PASS] All five orders complete and reach customer service")

	assert(_completed_orders.size() == 5)
	assert(_sale_amounts.size() == 5)
	assert(_customer_system.get_tracked_order_count() == 0)
	assert(_customer_system.get_customers_waiting_for_food() == 0)
	assert(_customer_system.get_waiting_customers() == 0)
	assert(_station_manager.get_total_active_stations() == 0)
	assert(_station_manager.get_total_queued_orders() == 0)

	var expected_total: int = 0
	var expected_order_ids: Dictionary = {}
	for order in _accepted_orders:
		expected_total += (
			int(order["sale_price"])
			- int(order.get("ingredient_cost", 0))
		)
		expected_order_ids[int(order["order_id"])] = true

	for completed in _completed_orders:
		var order: Dictionary = completed.get("order", {})
		var order_id: int = int(order.get("order_id", -1))
		assert(expected_order_ids.has(order_id))
		assert(str(order.get("status", "")) == OrderStatus.COMPLETED)
		assert(
			str(order.get("production_station_id", ""))
			== str(completed.get("station_id", ""))
		)

	assert(GameState.get_money() == _money_before + expected_total)
	print("[PASS] Five net sale values are credited once using their order snapshots")
	print("[PASS] All customers and station queues are cleaned up independently")

	# Replaying any completion snapshot must not create another sale.
	var first_completion: Dictionary = _completed_orders[0].get("order", {}).duplicate(true)
	var duplicate_succeeded: bool = await _customer_system.complete_waiting_customer_order(
		first_completion
	)
	assert(not duplicate_succeeded)
	assert(_sale_amounts.size() == 5)
	print("[PASS] Duplicate completion cannot create another transaction")

	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All MultiStationProduction tests passed!")


func _create_test_catalog() -> ProductCatalog:
	var test_products: Array[ProductData] = []

	for product_id in TEST_PRODUCT_IDS:
		var product: ProductData = SOURCE_PRODUCT_CATALOG.get_product(product_id)
		if product == null:
			return null

		# These edits apply only to duplicated Resource instances held by this test.
		product.starts_unlocked = true
		product.unlock_cost = 0
		product.required_business_level = 1
		test_products.append(product)

	var catalog := ProductCatalog.new()
	catalog.products = test_products
	return catalog


func _select_only_product(product_id: String) -> bool:
	if not _product_menu_system.is_product_active(product_id):
		if not _product_menu_system.set_product_active(product_id):
			return false

	var active_ids: Array[String] = (
		_product_menu_system.get_active_product_ids()
	)
	for active_id in active_ids:
		if active_id == product_id:
			continue
		if not _product_menu_system.deactivate_product(active_id):
			return false

	return _product_menu_system.get_active_product_ids() == [product_id]


func _accelerate_station_until_idle(station_id: String) -> bool:
	var station: ProductionStation = _station_manager.get_station(station_id)
	if station == null or not station.is_cooking():
		return false

	var tap_count: int = 0
	while station.is_cooking() and tap_count < MAX_ACCELERATION_TAPS:
		if not _station_manager.accelerate_station(station_id):
			return false
		tap_count += 1

	return not station.is_cooking()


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
		if _completed_orders.size() >= expected_count:
			return true
		await get_tree().process_frame
	return _completed_orders.size() >= expected_count


func _on_sale_completed(amount: int) -> void:
	_sale_amounts.append(amount)


func _on_order_completed(
	station_id: String,
	order: Dictionary
) -> void:
	_completed_orders.append({
		"station_id": station_id,
		"order": order.duplicate(true)
	})


func _on_order_completion_failed(
	_station_id: String,
	_order: Dictionary,
	reason: String
) -> void:
	_completion_failures.append(reason)
