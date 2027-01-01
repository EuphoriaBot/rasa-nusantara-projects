extends Node2D

const CUSTOMER_SYSTEM_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)

var _passed: int = 0


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	var level_1: float = CustomerDemandSystem.calculate_base_arrival_interval(1)
	var level_10: float = CustomerDemandSystem.calculate_base_arrival_interval(10)
	var level_13: float = CustomerDemandSystem.calculate_base_arrival_interval(13)
	var level_50: float = CustomerDemandSystem.calculate_base_arrival_interval(50)
	assert(is_equal_approx(level_1, 4.5))
	assert(is_equal_approx(level_10, 3.0))
	assert(level_13 < level_10)
	assert(is_equal_approx(level_50, 2.1))
	assert(level_50 < level_13)
	_pass("Business progression increases customer demand from Level 1 through Level 50")

	var neutral_reputation: float = CustomerDemandSystem.calculate_base_arrival_interval(20, 0, 0, 0)
	var low_reputation: float = CustomerDemandSystem.calculate_base_arrival_interval(20, 20, 1, 0)
	var high_reputation: float = CustomerDemandSystem.calculate_base_arrival_interval(20, 100, 20, 0)
	assert(is_equal_approx(neutral_reputation, CustomerDemandSystem.calculate_base_arrival_interval(20)))
	assert(low_reputation > neutral_reputation)
	assert(high_reputation < neutral_reputation)
	_pass("Restaurant reputation influences demand while unrated restaurants retain a neutral baseline")

	var no_facility_bonus: float = CustomerDemandSystem.calculate_base_arrival_interval(50, 100, 20, 0)
	var full_facility_bonus: float = CustomerDemandSystem.calculate_base_arrival_interval(50, 100, 20, 8)
	assert(full_facility_bonus < no_facility_bonus)
	assert(full_facility_bonus >= CustomerDemandSystem.MIN_ARRIVAL_INTERVAL)
	_pass("Guest-experience facilities increase demand within the configured safety floor")

	var calm_snapshot: Dictionary = CustomerDemandSystem.calculate_demand_snapshot(
		30, 90, 12, 3, 0.2, 0, 3, 3, true
	)
	var busy_snapshot: Dictionary = CustomerDemandSystem.calculate_demand_snapshot(
		30, 90, 12, 3, 0.95, 5, 3, 1, true
	)
	assert(not calm_snapshot.is_empty())
	assert(not busy_snapshot.is_empty())
	assert(float(busy_snapshot["arrival_interval_seconds"]) > float(calm_snapshot["arrival_interval_seconds"]))
	assert(float(busy_snapshot["queue_pressure_factor"]) > 1.0)
	assert(float(busy_snapshot["production_backlog_factor"]) > 1.0)
	assert(float(busy_snapshot["staffing_pressure_factor"]) > 1.0)
	_pass("Queue occupancy, production backlog, and staffing coverage apply demand back-pressure")

	var unstaffed_snapshot: Dictionary = CustomerDemandSystem.calculate_demand_snapshot(
		30, 0, 0, 0, 0.0, 0, 3, 0, false
	)
	var staffed_snapshot: Dictionary = CustomerDemandSystem.calculate_demand_snapshot(
		30, 0, 0, 0, 0.0, 0, 3, 3, true
	)
	assert(not unstaffed_snapshot.is_empty())
	assert(not staffed_snapshot.is_empty())
	assert(is_equal_approx(float(unstaffed_snapshot["staffing_pressure_factor"]), 1.0))
	assert(is_equal_approx(float(staffed_snapshot["staffing_pressure_factor"]), 1.0))
	_pass("Manual service stays viable and full automation coverage avoids staffing penalties")

	assert(CustomerDemandSystem.calculate_base_arrival_interval(0) < 0.0)
	assert(CustomerDemandSystem.calculate_base_arrival_interval(51) < 0.0)
	assert(CustomerDemandSystem.calculate_base_arrival_interval(10, 10, 1, 0) < 0.0)
	assert(CustomerDemandSystem.calculate_base_arrival_interval(10, 100, 0, 99) < 0.0)
	assert(CustomerDemandSystem.calculate_demand_snapshot(10, 0, 0, 0, 1.5).is_empty())
	assert(CustomerDemandSystem.calculate_demand_snapshot(10, 0, 0, 0, 0.0, -1).is_empty())
	_pass("Invalid business, reputation, facility, queue, and production inputs are rejected")

	var customer_system: CustomerSystem = CUSTOMER_SYSTEM_SCENE.instantiate() as CustomerSystem
	assert(customer_system != null)
	add_child(customer_system)
	await get_tree().process_frame
	var base_interval: float = customer_system.get_customer_arrival_interval()
	assert(is_equal_approx(base_interval, CustomerSystem.ARRIVAL_INTERVAL))
	assert(customer_system.set_customer_arrival_interval(2.35))
	assert(is_equal_approx(customer_system.get_customer_arrival_interval(), 2.35))
	var arrival_timer: Timer = customer_system.get_node("ArrivalTimer") as Timer
	assert(is_instance_valid(arrival_timer))
	assert(is_equal_approx(arrival_timer.wait_time, 2.35))
	assert(not customer_system.set_customer_arrival_interval(0.5))
	assert(not customer_system.set_customer_arrival_interval(16.0))
	assert(not customer_system.set_customer_arrival_interval(INF))
	_pass("CustomerSystem applies dynamic arrival intervals safely to its runtime timer")

	print("[SUCCESS] All CustomerDemandScaling tests passed! (%d checks)" % _passed)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)
