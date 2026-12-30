extends Node2D

const CUSTOMER_SYSTEM_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCT_CATALOG = preload(
	"res://data/products/product_catalog.tres"
)
const OrderStatus = preload(
	"res://scripts/core/order_status.gd"
)

@onready var _customer_path: Node2D = $CustomerPath
@onready var _queue: CustomerQueueController = $CustomerQueueController

var _customer_system: CustomerSystem
var _joined_customer_ids: Array[int] = []


func _ready() -> void:
	_queue.customer_move_speed = 1800.0

	var unlock_system := ProductUnlockSystem.new()
	add_child(unlock_system)
	assert(unlock_system.setup(PRODUCT_CATALOG))

	var menu_system := ProductMenuSystem.new()
	add_child(menu_system)
	assert(
		menu_system.setup(
			PRODUCT_CATALOG,
			unlock_system,
			["drink_counter"],
			3
		)
	)

	var order_system := CustomerOrderSystem.new()
	add_child(order_system)
	assert(order_system.setup(menu_system, 24681))

	_customer_system = CUSTOMER_SYSTEM_SCENE.instantiate() as CustomerSystem
	add_child(_customer_system)
	_customer_system.get_node("ArrivalTimer").stop()
	assert(_customer_system.setup_order_system(order_system))
	_customer_system.customer_queue_joined.connect(_on_customer_queue_joined)
	assert(_customer_system.setup_visual_queue(_queue, _customer_path))

	# Let the initial customer finish walking to queue slot one.
	await get_tree().create_timer(1.0).timeout
	assert(_queue.can_start_service())
	assert(_joined_customer_ids.has(1))
	print("[PASS] Multi-customer order intake test initialization")

	# First accepted order leaves the order line and remains WAITING for a station.
	var first_order: Dictionary = await _customer_system.try_accept_next_customer_order()
	assert(not first_order.is_empty())
	assert(int(first_order["customer_id"]) == 1)
	assert(str(first_order["status"]) == OrderStatus.WAITING)
	assert(_customer_system.get_tracked_order_count() == 1)
	assert(_queue.get_queue_count() == 0)
	assert(_queue.get_waiting_area_count() == 1)
	assert(_customer_system.get_waiting_customers() == 1)
	var first_waiting_customer: CustomerNPC = _queue.get_waiting_customer(1)
	assert(first_waiting_customer != null)
	var first_feedback: CustomerOrderFeedback = first_waiting_customer.get_node("OrderFeedback") as CustomerOrderFeedback
	assert(first_feedback != null)
	assert(first_feedback.get_product_icon() != null)
	assert(first_feedback.get_product_icon().get_width() == 64)
	assert((first_order.get("product_icon") as Texture2D).get_width() == first_feedback.get_product_icon().get_width())
	print("[PASS] First accepted customer displays the ordered product icon")
	print("[PASS] First accepted order is tracked and customer moves to waiting area")

	# Add a second customer while the first customer's order is still pending.
	var second_customer_added: bool = await _queue.add_customer()
	assert(second_customer_added)
	assert(_joined_customer_ids.has(2))
	var second_order: Dictionary = await _customer_system.try_accept_next_customer_order()
	assert(not second_order.is_empty())
	assert(int(second_order["customer_id"]) == 2)
	assert(str(second_order["status"]) == OrderStatus.WAITING)
	assert(int(first_order["order_id"]) != int(second_order["order_id"]))
	assert(_customer_system.get_tracked_order_count() == 2)
	assert(_queue.get_queue_count() == 0)
	assert(_queue.get_waiting_area_count() == 2)
	assert(_customer_system.get_customers_waiting_for_food() == 2)
	print("[PASS] Second customer can order while first waits for food")

	# A third order is independently accepted without deleting earlier records.
	var third_customer_added: bool = await _queue.add_customer()
	assert(third_customer_added)
	assert(_joined_customer_ids.has(3))
	var third_order: Dictionary = await _customer_system.try_accept_next_customer_order()
	assert(not third_order.is_empty())
	assert(int(third_order["customer_id"]) == 3)
	assert(_customer_system.get_tracked_order_count() == 3)
	assert(_customer_system.has_order_for_customer(1))
	assert(_customer_system.has_order_for_customer(2))
	assert(_customer_system.has_order_for_customer(3))
	assert(_queue.get_waiting_area_count() == 3)
	print("[PASS] Three independent customer orders coexist")

	# With no one at the order line, another order cannot be generated.
	var no_customer_order: Dictionary = await _customer_system.try_accept_next_customer_order()
	assert(no_customer_order.is_empty())
	assert(_customer_system.get_tracked_order_count() == 3)
	print("[PASS] Empty order line cannot generate a duplicate order")

	print("[SUCCESS] All CustomerMultiOrderIntake tests passed!")


func _on_customer_queue_joined(customer_id: int) -> void:
	_joined_customer_ids.append(customer_id)
