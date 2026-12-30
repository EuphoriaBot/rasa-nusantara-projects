extends Node2D

const CATALOG_DATA = preload(
	"res://data/products/product_catalog.tres"
)

const SalesSystem = preload(
	"res://scripts/systems/sales_system.gd"
)
const OrderStatus = preload(
	"res://scripts/core/order_status.gd"
)

@onready var _queue: CustomerQueueController = (
	$CustomerQueueController
)

@onready var _customer_path: Node2D = $CustomerPath

@onready var _customer_system: CustomerSystem = (
	$CustomerSystem
)

@onready var _cooking_system: CookingSystem = (
	$CookingSystem
)

var _sale_amounts: Array[int] = []


func _ready() -> void:
	# This scene intentionally does not create SaveSession. It is isolated
	# from the player's persisted save files.
	var arrival_timer: Timer = (
		_customer_system.get_node("ArrivalTimer") as Timer
	)
	arrival_timer.stop()

	_queue.customer_move_speed = 900.0

	var original_snapshot: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)
	assert(not original_snapshot.is_empty())

	_set_test_economy(500000, 3)

	# Build the product progression and active-menu dependencies.
	var unlock_system := ProductUnlockSystem.new()
	add_child(unlock_system)
	assert(unlock_system.setup(CATALOG_DATA))

	if not unlock_system.is_unlocked("es_jeruk"):
		assert(unlock_system.unlock_product("es_jeruk"))

	var menu_system := ProductMenuSystem.new()
	add_child(menu_system)

	assert(
		menu_system.setup(
			CATALOG_DATA,
			unlock_system,
			["drink_counter"],
			3
		)
	)

	# Isolate the test to one eligible product so the expected price and
	# cooking duration are deterministic.
	assert(unlock_system.is_unlocked("es_jeruk"))
	if not menu_system.is_product_active("es_jeruk"):
		assert(menu_system.set_product_active("es_jeruk"))

	for active_id in menu_system.get_active_product_ids():
		if active_id != "es_jeruk":
			assert(menu_system.deactivate_product(active_id))

	assert(
		menu_system.get_active_product_ids()
		== ["es_jeruk"]
	)

	var order_system := CustomerOrderSystem.new()
	add_child(order_system)
	assert(order_system.setup(menu_system, 123456))

	assert(
		_customer_system.setup_order_system(order_system)
	)

	_customer_system.sale_completed.connect(
		_on_sale_completed
	)

	# Enable visual customer mode.
	assert(
		_customer_system.setup_visual_queue(
			_queue,
			_customer_path
		)
	)

	assert(_customer_system.is_visual_mode())
	var initial_queue_idle: bool = await _wait_for_queue_idle()
	assert(initial_queue_idle)
	assert(_customer_system.can_start_service())

	print("[PASS] Product cooking test initialization")

	var product: ProductData = (
		CATALOG_DATA.get_product("es_jeruk")
	)
	assert(product != null)

	var money_before_first_sale: int = GameState.get_money()
	var net_sale_value: int = product.sale_price - product.get_ingredient_cost()

	# Test 1: Starting cooking assigns the front customer a product order.
	assert(_cooking_system.try_start_cooking())

	var first_order: Dictionary = (
		_customer_system.get_active_order()
	)

	assert(not first_order.is_empty())
	assert(first_order["product_id"] == "es_jeruk")
	assert(first_order["customer_id"] == 1)
	assert(first_order["status"] == OrderStatus.PREPARING)
	assert(
		_cooking_system.get_active_product_id() == "es_jeruk"
	)

	print("[PASS] Customer receives an active product order")

	# Test 2: ProductData controls the cooking duration.
	assert(
		is_equal_approx(
			_cooking_system.get_current_cooking_duration(),
			product.base_cooking_duration
		)
	)

	print("[PASS] Product-specific cooking duration")

	# Test 3: Repeated taps accelerate the active product order.
	_cooking_system.accelerate_cooking()
	assert(_cooking_system.get_progress() > 0.0)

	print("[PASS] Product order tap acceleration")

	var tap_count: int = 0
	while _cooking_system.is_cooking() and tap_count < 100:
		_cooking_system.accelerate_cooking()
		tap_count += 1

	assert(not _cooking_system.is_cooking())
	var first_queue_idle: bool = await _wait_for_queue_idle()
	assert(first_queue_idle)

	# Test 4: The sale credits the order snapshot's net value while lifetime
	# earnings continue to record the gross product price.
	assert(
		GameState.get_money()
		== money_before_first_sale + net_sale_value
	)
	assert(_sale_amounts.size() == 1)
	assert(_sale_amounts[0] == net_sale_value)

	print("[PASS] Product-specific sales transaction")

	# Test 5: A completed order cannot be sold twice.
	var money_after_first_sale: int = GameState.get_money()
	var completed_first_order: Dictionary = first_order.duplicate(true)
	completed_first_order["status"] = OrderStatus.COMPLETED
	assert(SalesSystem.sell_product_order(completed_first_order) == 0)
	assert(not _customer_system.try_serve_customer())
	assert(GameState.get_money() == money_after_first_sale)
	assert(_sale_amounts.size() == 1)

	print("[PASS] Duplicate product sale prevention")

	# Test 6: The production speed upgrade scales the product duration.
	assert(_customer_system.try_add_customer())
	var second_queue_idle: bool = await _wait_for_queue_idle()
	assert(second_queue_idle)

	_cooking_system.set_production_speed_multiplier(2.0)
	assert(_cooking_system.try_start_cooking())

	var expected_fast_duration: float = (
		product.base_cooking_duration / 2.0
	)

	assert(
		is_equal_approx(
			_cooking_system.get_current_cooking_duration(),
			expected_fast_duration
		)
	)

	print("[PASS] Production speed multiplier with product data")

	# Test 7: Normal time progression completes product orders without taps.
	var second_cooking_idle: bool = await _wait_for_cooking_idle()
	assert(second_cooking_idle)
	var second_departure_idle: bool = await _wait_for_queue_idle()
	assert(second_departure_idle)

	assert(
		GameState.get_money()
		== money_before_first_sale + net_sale_value * 2
	)
	assert(_sale_amounts.size() == 2)
	assert(_sale_amounts[1] == net_sale_value)

	print("[PASS] Automatic product cooking and sale")

	# Test 8: A product cannot be ordered while its station is unavailable.
	assert(_customer_system.try_add_customer())
	var third_queue_idle: bool = await _wait_for_queue_idle()
	assert(third_queue_idle)

	assert(
		menu_system.set_station_available(
			"drink_counter",
			false
		)
	)

	assert(not _cooking_system.try_start_cooking())
	assert(not _customer_system.has_active_order())
	assert(not _queue.is_busy())
	assert(_customer_system.can_start_service())

	print("[PASS] Unavailable production station protection")

	# Test 9: Restoring the station allows the waiting customer to order.
	assert(
		menu_system.set_station_available(
			"drink_counter",
			true
		)
	)

	assert(_cooking_system.try_start_cooking())
	assert(
		_customer_system.get_active_order()["product_id"]
		== "es_jeruk"
	)
	var third_cooking_idle: bool = await _wait_for_cooking_idle()
	assert(third_cooking_idle)
	var third_departure_idle: bool = await _wait_for_queue_idle()
	assert(third_departure_idle)

	assert(_sale_amounts.size() == 3)
	assert(
		GameState.get_money()
		== money_before_first_sale + net_sale_value * 3
	)

	print("[PASS] Production station recovery and order retry")

	# Test 10: Empty customer queues cannot start production.
	assert(_customer_system.get_waiting_customers() == 0)
	assert(not _cooking_system.try_start_cooking())

	print("[PASS] Empty customer queue cooking prevention")

	# Restore the exact economy snapshot before ending the test.
	assert(
		GameState.restore_economy_progress(
			original_snapshot
		)
	)

	print("[PASS] Original economy restoration")
	print("[SUCCESS] All ProductCooking tests passed!")


func _set_test_economy(
	money: int,
	business_level: int
) -> void:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = 0
	snapshot["business"]["level"] = business_level

	assert(SaveData.is_valid(snapshot))
	assert(GameState.restore_economy_progress(snapshot))


func _on_sale_completed(amount: int) -> void:
	_sale_amounts.append(amount)


func _wait_for_queue_idle() -> bool:
	var deadline: int = Time.get_ticks_msec() + 10000

	while _queue.is_busy():
		if Time.get_ticks_msec() >= deadline:
			return false
		await get_tree().process_frame

	return true


func _wait_for_cooking_idle() -> bool:
	var deadline: int = Time.get_ticks_msec() + 15000

	while _cooking_system.is_cooking():
		if Time.get_ticks_msec() >= deadline:
			return false
		await get_tree().process_frame

	return true
