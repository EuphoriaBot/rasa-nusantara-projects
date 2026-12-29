extends Node2D

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const PRODUCT_CATALOG: ProductCatalog = preload(
	"res://data/products/product_catalog.tres"
)
const CUSTOMER_PATH_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_path.tscn"
)

var _passed: int = 0


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	assert(BUSINESS_CATALOG.is_valid())
	assert(BUSINESS_CATALOG.get_max_customer_capacity() == 105)
	assert(BUSINESS_CATALOG.get_max_active_menu_slots() == 20)
	_pass("Business catalog exposes maximum runtime capacity")

	var customer_path: Node2D = CUSTOMER_PATH_SCENE.instantiate() as Node2D
	assert(customer_path != null)
	add_child(customer_path)
	var queue := CustomerQueueController.new()
	queue.name = "CapacityTestQueue"
	add_child(queue)
	queue.customer_move_speed = 2400.0
	assert(queue.setup(customer_path))
	assert(queue.get_capacity() == 5)
	assert(queue.get_queue_line_capacity() == 5)
	assert(customer_path.get_node_or_null("WaitingSlots/WaitingSlot25") != null)
	assert(customer_path.get_node_or_null("WaitingSlots/WaitingSlot100") != null)
	_pass("Queue path provides five physical line slots and one hundred waiting slots")

	assert(queue.set_customer_capacity(8))
	assert(queue.get_capacity() == 8)
	for index in range(5):
		var customer_added: bool = await queue.add_customer()
		assert(customer_added)
	assert(queue.get_queue_count() == 5)
	assert(queue.get_customer_count() == 5)
	assert(not queue.is_full())
	var queue_line_overflow: bool = await queue.add_customer()
	assert(not queue_line_overflow)
	_pass("Business capacity increases total occupancy without extending the physical order line")

	for index in range(3):
		assert(queue.begin_service())
		var moved_to_waiting: bool = await queue.move_front_customer_to_waiting_area()
		assert(moved_to_waiting)
		var replacement_added: bool = await queue.add_customer()
		assert(replacement_added)
	assert(queue.get_customer_count() == 8)
	assert(queue.get_queue_count() == 5)
	assert(queue.get_waiting_area_count() == 3)
	assert(queue.is_full())
	var total_capacity_overflow: bool = await queue.add_customer()
	assert(not total_capacity_overflow)
	assert(not queue.can_set_customer_capacity(7))
	assert(queue.set_customer_capacity(12))
	assert(queue.get_capacity() == 12)
	assert(queue.set_customer_capacity(18))
	assert(queue.set_customer_capacity(25))
	assert(queue.set_customer_capacity(50))
	assert(queue.set_customer_capacity(75))
	assert(queue.set_customer_capacity(105))
	assert(queue.get_capacity() == 105)
	_pass("Total customer capacity counts queue and waiting customers and can grow safely")

	assert(not queue.set_customer_capacity(0))
	assert(not queue.set_customer_capacity(106))
	_pass("Invalid customer capacity values are rejected")

	var unlock_system := ProductUnlockSystem.new()
	add_child(unlock_system)
	assert(unlock_system.setup(PRODUCT_CATALOG))
	var menu_system := ProductMenuSystem.new()
	add_child(menu_system)
	assert(menu_system.setup(
		PRODUCT_CATALOG,
		unlock_system,
		["drink_counter"],
		BUSINESS_CATALOG.get_max_active_menu_slots()
	))
	assert(menu_system.get_max_active_slots() == 20)
	assert(menu_system.can_set_max_active_slots(7))
	assert(menu_system.set_max_active_slots(7))
	assert(menu_system.get_max_active_slots() == 7)
	var active_menu_count: int = menu_system.get_active_count()
	assert(menu_system.can_set_max_active_slots(active_menu_count))
	assert(not menu_system.can_set_max_active_slots(active_menu_count - 1))
	assert(not menu_system.can_set_max_active_slots(0))
	assert(not menu_system.set_max_active_slots(0))
	_pass("Menu capacity follows business limits and rejects invalid slot counts")

	print("[SUCCESS] All BusinessCapacityIntegration tests passed! (%d checks)" % _passed)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)
