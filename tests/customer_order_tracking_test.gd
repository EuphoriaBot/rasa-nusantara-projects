extends Node

const CUSTOMER_SYSTEM_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCT_CATALOG = preload(
	"res://data/products/product_catalog.tres"
)
const OrderStatus = preload(
	"res://scripts/core/order_status.gd"
)

var _registered_signal_count: int = 0
var _status_signal_count: int = 0
var _removed_signal_count: int = 0


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	# Preserve the player's economy because this test includes one real
	# CustomerSystem sale to verify that only the served customer's order
	# is removed from the tracking collection.
	var original_economy: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)
	assert(not original_economy.is_empty())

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
	assert(order_system.setup(menu_system, 24680))

	var customer_system: CustomerSystem = (
		CUSTOMER_SYSTEM_SCENE.instantiate() as CustomerSystem
	)
	add_child(customer_system)
	customer_system.get_node("ArrivalTimer").stop()

	assert(customer_system.setup_order_system(order_system))
	assert(customer_system.has_product_order_system())

	customer_system.customer_order_registered.connect(
		_on_customer_order_registered
	)
	customer_system.customer_order_status_changed.connect(
		_on_customer_order_status_changed
	)
	customer_system.customer_order_removed.connect(
		_on_customer_order_removed
	)

	print("[PASS] Multi-order tracking test initialization")

	# Create three independent customer order snapshots.
	var first_order: Dictionary = order_system.generate_order(101)
	var second_order: Dictionary = order_system.generate_order(102)
	var third_order: Dictionary = order_system.generate_order(103)

	assert(not first_order.is_empty())
	assert(not second_order.is_empty())
	assert(not third_order.is_empty())

	assert(customer_system.register_customer_order(first_order))
	assert(customer_system.register_customer_order(second_order))
	assert(customer_system.register_customer_order(third_order))

	assert(customer_system.get_tracked_order_count() == 3)
	assert(customer_system.has_order_for_customer(101))
	assert(customer_system.has_order_for_customer(102))
	assert(customer_system.has_order_for_customer(103))
	assert(_registered_signal_count == 3)

	print("[PASS] Multiple customer orders tracked independently")

	# Verify both lookup paths return the correct snapshot.
	var first_by_customer: Dictionary = (
		customer_system.get_order_for_customer(101)
	)
	assert(first_by_customer["order_id"] == first_order["order_id"])

	var first_by_identity: Dictionary = (
		customer_system.get_order_by_identity(
			str(first_order["session_id"]),
			int(first_order["order_id"])
		)
	)
	assert(first_by_identity["customer_id"] == 101)
	assert(customer_system.get_order_by_identity("", 1).is_empty())
	assert(customer_system.get_order_by_identity("missing-session", 1).is_empty())

	print("[PASS] Customer and order identity lookup")

	# Returned snapshots must not expose the internal mutable Dictionary.
	first_by_customer["sale_price"] = 1
	first_by_customer["ingredient_cost"] = 0
	first_by_customer["status"] = OrderStatus.COMPLETED

	var unchanged_first: Dictionary = (
		customer_system.get_order_for_customer(101)
	)
	assert(unchanged_first["sale_price"] == first_order["sale_price"])
	assert(unchanged_first["ingredient_cost"] == first_order["ingredient_cost"])
	assert(unchanged_first["status"] == OrderStatus.WAITING)

	var snapshot_list: Array[Dictionary] = (
		customer_system.get_tracked_orders()
	)
	assert(snapshot_list.size() == 3)
	snapshot_list[0]["product_id"] = "mutated_product"
	assert(
		customer_system.get_order_for_customer(101)["product_id"]
		== first_order["product_id"]
	)

	print("[PASS] Tracked order snapshot isolation")

	# Customer IDs and order identities must both be unique.
	var duplicate_customer_order: Dictionary = (
		order_system.generate_order(101)
	)
	assert(not customer_system.register_customer_order(duplicate_customer_order))

	var duplicate_identity: Dictionary = first_order.duplicate(true)
	duplicate_identity["customer_id"] = 104
	assert(not customer_system.register_customer_order(duplicate_identity))

	print("[PASS] Duplicate customer and order identity rejection")

	# Reject malformed or non-initial snapshots.
	var invalid_order: Dictionary = third_order.duplicate(true)
	invalid_order["customer_id"] = 0
	assert(not customer_system.register_customer_order(invalid_order))

	invalid_order = third_order.duplicate(true)
	invalid_order["sale_price"] = -5
	invalid_order["customer_id"] = 105
	assert(not customer_system.register_customer_order(invalid_order))

	invalid_order = third_order.duplicate(true)
	invalid_order["status"] = OrderStatus.COMPLETED
	invalid_order["customer_id"] = 106
	assert(not customer_system.register_customer_order(invalid_order))

	print("[PASS] Malformed order snapshot rejection")

	# Enforce the canonical forward-only status lifecycle.
	assert(
		not customer_system.update_customer_order_status(
			101,
			OrderStatus.PREPARING
		)
	)
	assert(
		customer_system.update_customer_order_status(
			101,
			OrderStatus.QUEUED
		)
	)
	assert(
		customer_system.update_customer_order_status(
			101,
			OrderStatus.PREPARING
		)
	)
	assert(
		customer_system.update_customer_order_status(
			101,
			OrderStatus.COMPLETED
		)
	)
	assert(
		not customer_system.update_customer_order_status(
			101,
			OrderStatus.PREPARING
		)
	)
	assert(_status_signal_count == 3)

	# Updating one customer must not mutate the other customers' orders.
	assert(
		customer_system.get_order_for_customer(102)["status"]
		== OrderStatus.WAITING
	)
	assert(
		customer_system.get_order_for_customer(103)["status"]
		== OrderStatus.WAITING
	)

	print("[PASS] Independent order status lifecycle")

	# Keep compatibility with the existing CookingSystem API: the currently
	# served customer is still exposed as one active order, while all other
	# tracked orders remain stored independently.
	assert(customer_system.try_begin_service())
	assert(customer_system.has_active_order())

	var active_order: Dictionary = customer_system.get_active_order()
	assert(not active_order.is_empty())
	assert(active_order["customer_id"] == 1)
	assert(active_order["status"] == OrderStatus.PREPARING)
	assert(customer_system.get_active_order_customer_id() == 1)
	assert(customer_system.get_order_for_customer(1) == active_order)
	assert(customer_system.get_tracked_order_count() == 4)

	print("[PASS] Existing active-order compatibility")

	# Cancelling the active service removes only its own tracked order.
	assert(customer_system.cancel_active_service())
	assert(not customer_system.has_active_order())
	assert(not customer_system.has_order_for_customer(1))
	assert(customer_system.get_tracked_order_count() == 3)
	assert(customer_system.has_order_for_customer(101))
	assert(customer_system.has_order_for_customer(102))
	assert(customer_system.has_order_for_customer(103))
	assert(_removed_signal_count == 1)

	print("[PASS] Active order cancellation isolation")

	# Complete one new active order through the existing transaction path.
	# The pre-existing three tracked orders must remain untouched.
	var balance_before: int = GameState.get_money()
	assert(customer_system.try_begin_service())
	var sale_order: Dictionary = customer_system.get_active_order()
	var expected_sale: int = (
		int(sale_order["sale_price"])
		- int(sale_order.get("ingredient_cost", 0))
	)
	var served: bool = customer_system.try_serve_customer()

	assert(served)
	assert(GameState.get_money() == balance_before + expected_sale)
	assert(not customer_system.has_active_order())
	assert(not customer_system.has_order_for_customer(2))
	assert(customer_system.get_tracked_order_count() == 3)
	assert(customer_system.has_order_for_customer(101))
	assert(customer_system.has_order_for_customer(102))
	assert(customer_system.has_order_for_customer(103))
	assert(_removed_signal_count == 2)

	print("[PASS] Completed sale removes only its customer order")

	# Restore the player's economy after the transaction test.
	assert(GameState.restore_economy_progress(original_economy))
	print("[PASS] Original economy state restored")

	customer_system.queue_free()
	order_system.queue_free()
	menu_system.queue_free()
	unlock_system.queue_free()

	print("[SUCCESS] All CustomerOrderTracking tests passed!")


func _on_customer_order_registered(
	_customer_id: int,
	_order: Dictionary
) -> void:
	_registered_signal_count += 1


func _on_customer_order_status_changed(
	_customer_id: int,
	_order: Dictionary
) -> void:
	_status_signal_count += 1


func _on_customer_order_removed(
	_customer_id: int,
	_session_id: String,
	_order_id: int
) -> void:
	_removed_signal_count += 1
