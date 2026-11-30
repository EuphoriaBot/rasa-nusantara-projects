
extends Node

const CUSTOMER_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)

const SalesSystem = preload(
	"res://scripts/systems/sales_system.gd"
)


func _ready() -> void:
	var customer_system: CustomerSystem = (
		CUSTOMER_SCENE.instantiate() as CustomerSystem
	)

	add_child(customer_system)

	var arrival_timer: Timer = customer_system.get_node(
		"ArrivalTimer"
	) as Timer

	# Test 1: Initial state
	assert(customer_system.get_waiting_customers() == 1)
	assert(customer_system.get_capacity() == 5)
	assert(customer_system.has_customers())
	assert(GameState.get_money() == 0)

	print("[PASS] Initial customer state")

	# Test 2: Automatic arrival
	await arrival_timer.timeout
	await get_tree().process_frame

	assert(customer_system.get_waiting_customers() == 2)

	arrival_timer.stop()

	print("[PASS] Automatic customer arrival")

	# Test 3: Queue capacity
	while customer_system.get_waiting_customers() < 5:
		var added: bool = customer_system.try_add_customer()
		assert(added)

	assert(customer_system.get_waiting_customers() == 5)

	print("[PASS] Queue capacity")

	# Test 4: Queue overflow
	var overflow: bool = customer_system.try_add_customer()

	assert(not overflow)
	assert(customer_system.get_waiting_customers() == 5)

	print("[PASS] Queue overflow prevention")

	# Test 5: Customer transaction
	var balance_before: int = GameState.get_money()
	var served: bool = customer_system.try_serve_customer()

	assert(served)
	assert(customer_system.get_waiting_customers() == 4)

	assert(
		GameState.get_money() ==
		balance_before + SalesSystem.ICED_TEA_PRICE
	)

	print("[PASS] Customer transaction")

	# Test 6: Empty queue
	while customer_system.has_customers():
		var success: bool = customer_system.try_serve_customer()
		assert(success)

	var final_balance: int = GameState.get_money()
	var empty_transaction: bool = (
		customer_system.try_serve_customer()
	)

	assert(not empty_transaction)
	assert(customer_system.get_waiting_customers() == 0)
	assert(GameState.get_money() == final_balance)

	print("[PASS] Empty queue validation")

	# Test 7: Queue recovery
	var recovered: bool = customer_system.try_add_customer()

	assert(recovered)
	assert(customer_system.get_waiting_customers() == 1)
	assert(customer_system.has_customers())

	print("[PASS] Queue recovery")

	customer_system.queue_free()

	print("[SUCCESS] All CustomerSystem tests passed!")
