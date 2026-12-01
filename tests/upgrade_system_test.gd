
extends Node

const CUSTOMER_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)

const PRODUCTION_DATA = preload(
	"res://data/upgrades/production_equipment.tres"
)

const SalesSystem = preload(
	"res://scripts/systems/sales_system.gd"
)


func _ready() -> void:
	# Setup CustomerSystem
	var customer_system: CustomerSystem = (
		CUSTOMER_SCENE.instantiate() as CustomerSystem
	)

	add_child(customer_system)

	var arrival_timer: Timer = (
		customer_system.get_node("ArrivalTimer") as Timer
	)

	arrival_timer.stop()

	# Setup CookingSystem
	var cooking_system: CookingSystem = CookingSystem.new()

	cooking_system.customer_system = customer_system

	add_child(cooking_system)

	# Setup isolated upgrade configuration
	var original_data: ProductionUpgradeData = PRODUCTION_DATA

	var test_data: ProductionUpgradeData = (
		original_data.duplicate() as ProductionUpgradeData
	)

	assert(original_data.max_level == 100)

	test_data.max_level = 3

	# Setup UpgradeSystem
	var upgrade_system: UpgradeSystem = UpgradeSystem.new()

	upgrade_system.cooking_system = cooking_system
	upgrade_system.production_data = test_data

	add_child(upgrade_system)

	# Test 1: Initial state
	assert(GameState.get_money() == 0)
	assert(upgrade_system.get_production_level() == 1)
	assert(upgrade_system.get_next_cost() == 25000)
	assert(is_equal_approx(
		cooking_system.get_configured_duration(), 3.0
	))

	print("[PASS] Initial upgrade state")

	# Test 2: Insufficient balance
	var rejected: bool = (
		upgrade_system.try_purchase_production_upgrade()
	)

	assert(not rejected)
	assert(GameState.get_money() == 0)
	assert(upgrade_system.get_production_level() == 1)

	print("[PASS] Insufficient balance validation")

	# Prepare balance and active order
	GameState.add_money(65000)

	var started: bool = cooking_system.try_start_cooking()

	assert(started)

	cooking_system.accelerate_cooking()

	var previous_progress: float = cooking_system.get_progress()

	# Test 3: First upgrade purchase
	var purchased: bool = (
		upgrade_system.try_purchase_production_upgrade()
	)

	assert(purchased)
	assert(upgrade_system.get_production_level() == 2)

	print("[PASS] First upgrade purchase")

	# Test 4: Balance deduction
	assert(GameState.get_money() == 40000)

	print("[PASS] Correct balance deduction")

	# Test 5: Production speed improvement
	assert(is_equal_approx(
		upgrade_system.get_speed_multiplier(), 1.1
	))

	assert(is_equal_approx(
		cooking_system.get_configured_duration(), 3.0 / 1.1
	))

	print("[PASS] Production speed improvement")

	# Test 6: Upgrade cost scaling
	assert(upgrade_system.get_next_cost() == 28750)

	print("[PASS] Upgrade cost scaling")

	# Test 7: Active order protection
	assert(cooking_system.is_cooking())

	assert(is_equal_approx(
		cooking_system.get_progress(), previous_progress
	))

	cooking_system.accelerate_cooking()

	assert(is_equal_approx(
		cooking_system.get_progress(), 1.0 / 3.0
	))

	for _i in range(4):
		cooking_system.accelerate_cooking()

	assert(not cooking_system.is_cooking())
	assert(GameState.get_money() == 40000 + SalesSystem.ICED_TEA_PRICE)

	print("[PASS] Active order protection")

	# Test 8: Second upgrade purchase
	var second_purchase: bool = (
		upgrade_system.try_purchase_production_upgrade()
	)

	assert(second_purchase)
	assert(upgrade_system.get_production_level() == 3)
	assert(GameState.get_money() == 16250)

	assert(is_equal_approx(
		cooking_system.get_configured_duration(), 2.5
	))

	var customer_added: bool = customer_system.try_add_customer()
	assert(customer_added)

	var next_order: bool = cooking_system.try_start_cooking()
	assert(next_order)

	cooking_system.accelerate_cooking()

	assert(is_equal_approx(
		cooking_system.get_progress(), 0.5 / 2.5
	))

	print("[PASS] Second upgrade and new order duration")

	# Test 9: Maximum level validation
	GameState.add_money(100000)

	var final_balance: int = GameState.get_money()

	assert(upgrade_system.is_max_level())
	assert(not upgrade_system.can_purchase())

	var max_purchase: bool = (
		upgrade_system.try_purchase_production_upgrade()
	)

	assert(not max_purchase)
	assert(upgrade_system.get_production_level() == 3)
	assert(GameState.get_money() == final_balance)
	assert(original_data.max_level == 100)

	print("[PASS] Maximum level validation")

	# Cleanup
	upgrade_system.queue_free()
	cooking_system.queue_free()
	customer_system.queue_free()

	print("[SUCCESS] All UpgradeSystem tests passed!")
