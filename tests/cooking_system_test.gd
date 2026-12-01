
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

	arrival_timer.stop()

	var cooking_system: CookingSystem = CookingSystem.new()
	cooking_system.customer_system = customer_system

	add_child(cooking_system)

	# Test 1: Initial state
	assert(not cooking_system.is_cooking())
	assert(is_zero_approx(cooking_system.get_progress()))
	assert(GameState.get_money() == 0)

	print("[PASS] Initial cooking state")

	# Test 2: Start cooking
	var started: bool = cooking_system.try_start_cooking()

	assert(started)
	assert(cooking_system.is_cooking())
	assert(GameState.get_money() == 0)
	assert(customer_system.get_waiting_customers() == 1)

	print("[PASS] Start cooking")

	# Test 3: Duplicate cooking prevention
	var duplicate: bool = cooking_system.try_start_cooking()

	assert(not duplicate)

	print("[PASS] Duplicate cooking prevention")

	# Test 4: Tap acceleration
	cooking_system.accelerate_cooking()

	var expected_progress: float = (
		CookingSystem.TAP_TIME_REDUCTION /
		CookingSystem.BASE_COOKING_DURATION
	)

	assert(is_equal_approx(
		cooking_system.get_progress(),
		expected_progress
	))

	assert(GameState.get_money() == 0)

	print("[PASS] Tap acceleration")

	# Test 5: Order completion
	for i in range(5):
		cooking_system.accelerate_cooking()

	assert(not cooking_system.is_cooking())
	assert(is_zero_approx(cooking_system.get_progress()))
	assert(customer_system.get_waiting_customers() == 0)
	assert(GameState.get_money() == SalesSystem.ICED_TEA_PRICE)

	print("[PASS] Order completion")

	# Test 6: Empty queue validation
	var empty_order: bool = cooking_system.try_start_cooking()

	assert(not empty_order)
	assert(not cooking_system.is_cooking())

	print("[PASS] Empty queue validation")

	# Test 7: Automatic cooking progress
	var added: bool = customer_system.try_add_customer()

	assert(added)

	var second_order: bool = cooking_system.try_start_cooking()

	assert(second_order)

	await get_tree().create_timer(
		CookingSystem.BASE_COOKING_DURATION + 0.3
	).timeout

	assert(not cooking_system.is_cooking())
	assert(is_zero_approx(cooking_system.get_progress()))
	assert(customer_system.get_waiting_customers() == 0)
	assert(GameState.get_money() == SalesSystem.ICED_TEA_PRICE * 2)

	print("[PASS] Automatic cooking progress")

	# Test 8: Idle acceleration
	var final_balance: int = GameState.get_money()

	cooking_system.accelerate_cooking()

	assert(GameState.get_money() == final_balance)
	assert(not cooking_system.is_cooking())
	assert(is_zero_approx(cooking_system.get_progress()))

	print("[PASS] Idle acceleration validation")

	cooking_system.queue_free()
	customer_system.queue_free()

	print("[SUCCESS] All CookingSystem tests passed!")
