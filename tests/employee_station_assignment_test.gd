extends Node2D

const EMPLOYEE_DATA = preload(
	"res://data/employees/mas_joko.tres"
)
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]
const PRODUCT_CATALOG = preload(
	"res://data/products/product_catalog.tres"
)
const CUSTOMER_SYSTEM_SCENE = preload(
	"res://scenes/customers/customer_system.tscn"
)
const CUSTOMER_PATH_SCENE = preload(
	"res://scenes/customers/customer_path.tscn"
)
const OrderStatus = preload("res://scripts/core/order_status.gd")

var _assignment_signal_count: int = 0
var _original_economy: Dictionary = {}


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	_original_economy = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not _original_economy.is_empty())

	var station_manager := ProductionStationManager.new()
	add_child(station_manager)
	assert(station_manager.setup(STATION_RESOURCES))
	print("[PASS] Employee assignment manager initializes with original station progression")

	# Restore a previously hired employee before configuring the manager,
	# matching Main's real SaveSession -> station assignment initialization order.
	var employee := EmployeeSystem.new()
	employee.employee_data = EMPLOYEE_DATA.duplicate(true) as EmployeeData
	add_child(employee)

	var hired_snapshot: Dictionary = SaveData.create_default()
	hired_snapshot["employees"]["hired_ids"] = ["mas_joko"]
	hired_snapshot["employees"]["employee_progress"] = {"mas_joko": {"total_experience": 0}}
	assert(employee.restore_employee_progress(hired_snapshot))
	assert(employee.setup_station_assignments(station_manager))
	employee.employee_assignment_changed.connect(
		_on_employee_assignment_changed
	)

	assert(employee.is_station_assignment_initialized())
	assert(employee.get_assigned_station_id() == "drink_counter")
	assert(employee.get_assigned_station_ids() == ["drink_counter"])
	assert(employee.get_employee_ids_for_station("drink_counter") == ["mas_joko"])
	assert(employee.has_employee_assigned_to_station("drink_counter"))
	print("[PASS] Restored employee receives its unlocked default station")

	# Unknown, malformed, locked, and non-owned employee assignments are rejected.
	assert(not employee.can_assign_employee_to_station("missing_employee", "drink_counter"))
	assert(not employee.assign_employee_to_station("mas_joko", "missing_station"))
	assert(not employee.assign_employee_to_station("mas_joko", "fryer"))
	assert(not employee.assign_employee_to_station("mas_joko", ""))
	print("[PASS] Unknown, empty, and locked station assignments are rejected")

	# Unlock a facility in the test runtime, then move the employee there.
	assert(station_manager.set_station_unlocked("fryer", true))
	assert(employee.can_assign_employee_to_station("mas_joko", "fryer"))
	assert(employee.assign_employee_to_station("mas_joko", "fryer"))
	assert(employee.get_assigned_station_id() == "fryer")
	assert(employee.get_employee_ids_for_station("drink_counter").is_empty())
	assert(employee.get_employee_ids_for_station("fryer") == ["mas_joko"])
	assert(employee.get_assigned_station_ids() == ["fryer"])
	print("[PASS] Employee can be assigned to an unlocked station")

	# Reassigning replaces the previous assignment instead of creating a second one.
	assert(station_manager.set_station_unlocked("stove", true))
	assert(employee.assign_employee_to_station("mas_joko", "stove"))
	assert(employee.get_assigned_station_id() == "stove")
	assert(employee.get_employee_ids_for_station("fryer").is_empty())
	assert(employee.get_assigned_station_ids().size() == 1)
	assert(employee.assign_employee_to_station("mas_joko", "stove"))
	assert(_assignment_signal_count == 2)
	print("[PASS] One employee can hold only one station assignment at a time")

	# If the current station is locked, assignment falls back to the employee's
	# default station when that default remains unlocked.
	assert(station_manager.set_station_unlocked("stove", false))
	assert(employee.get_assigned_station_id() == "drink_counter")
	assert(employee.get_employee_ids_for_station("stove").is_empty())
	print("[PASS] Locked assigned station triggers safe default-station fallback")

	# Grill can receive staff only after the facility itself is purchased.
	assert(station_manager.set_station_unlocked("grill", true))
	assert(employee.can_assign_employee_to_station("mas_joko", "grill"))
	assert(employee.assign_employee_to_station("mas_joko", "grill"))
	assert(employee.get_assigned_station_id() == "grill")
	assert(employee.get_employee_ids_for_station("grill") == ["mas_joko"])

	# Assignment is stored in schema v6 and restored after station ownership.
	var assigned_snapshot: Dictionary = hired_snapshot.duplicate(true)
	assigned_snapshot["stations"]["unlocked_ids"] = station_manager.get_unlocked_station_ids()
	var captured_employee: Dictionary = employee.capture_employee_progress(assigned_snapshot)
	assert(not captured_employee.is_empty())
	assert(captured_employee["employees"]["station_assignments"]["mas_joko"] == "grill")

	var restored_employee := EmployeeSystem.new()
	restored_employee.employee_data = EMPLOYEE_DATA.duplicate(true) as EmployeeData
	add_child(restored_employee)
	assert(restored_employee.restore_employee_progress(captured_employee))
	assert(restored_employee.get_assigned_station_id().is_empty())
	assert(restored_employee.setup_station_assignments(station_manager))
	assert(restored_employee.get_assigned_station_id() == "grill")
	print("[PASS] Employee station assignment persists and restores after facility ownership")

	assert(station_manager.set_station_unlocked("grill", false))
	assert(employee.get_assigned_station_id() == "drink_counter")
	print("[PASS] Grill employee assignment follows station unlock and lock state")

	# Locking the default station removes the assignment; unlocking it restores it.
	assert(station_manager.set_station_unlocked("drink_counter", false))
	assert(employee.get_assigned_station_id().is_empty())
	assert(employee.get_assigned_station_ids().is_empty())
	assert(station_manager.set_station_unlocked("drink_counter", true))
	assert(employee.get_assigned_station_id() == "drink_counter")
	print("[PASS] Default assignment follows station availability changes")

	# Explicit unassignment is supported and does not silently reassign the employee.
	assert(employee.unassign_employee_from_station("mas_joko"))
	assert(employee.get_assigned_station_id().is_empty())
	assert(not employee.unassign_employee_from_station("mas_joko"))
	assert(employee.assign_employee_to_station("mas_joko", "drink_counter"))
	var assigned_station_ids: Array[String] = employee.get_assigned_station_ids()
	assert(assigned_station_ids == ["drink_counter"])
	print("[PASS] Explicit employee unassignment and reassignment are isolated")

	# An employee who has not been hired cannot receive a station assignment.
	var not_hired_employee := EmployeeSystem.new()
	not_hired_employee.employee_data = EMPLOYEE_DATA.duplicate(true) as EmployeeData
	add_child(not_hired_employee)
	assert(not not_hired_employee.is_hired())
	assert(not_hired_employee.setup_station_assignments(station_manager))
	assert(not not_hired_employee.assign_employee_to_station("mas_joko", "drink_counter"))
	assert(not not_hired_employee.is_employee_assigned("mas_joko"))
	print("[PASS] Unhired employees cannot receive station assignments")

	# Hiring with a configured manager applies the default assignment before
	# emitting employee_hired. Restore the original economy afterward.
	var hire_candidate := EmployeeSystem.new()
	hire_candidate.employee_data = EMPLOYEE_DATA.duplicate(true) as EmployeeData
	add_child(hire_candidate)
	assert(hire_candidate.setup_station_assignments(station_manager))
	GameState.add_money(EMPLOYEE_DATA.hire_cost)
	assert(hire_candidate.can_hire())
	assert(hire_candidate.try_hire())
	assert(hire_candidate.is_hired())
	assert(hire_candidate.get_assigned_station_id() == "drink_counter")
	assert(hire_candidate.is_auto_cooking_unlocked())
	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] New recruitment applies the default station assignment")

	# Verify that order generation can be constrained to staffed stations.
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
	assert(order_system.setup(menu_system, 15213))
	assert(not order_system.can_generate_order(["fryer"]))
	assert(order_system.get_available_product_ids(["fryer"]).is_empty())
	assert(order_system.generate_order(701, ["fryer"]).is_empty())
	assert(order_system.get_next_order_id() == 1)
	print("[PASS] Product generation rejects stations outside the employee assignment filter")

	assert(order_system.can_generate_order(assigned_station_ids))
	var allowed_order: Dictionary = order_system.generate_order(
		702,
		assigned_station_ids
	)
	assert(not allowed_order.is_empty())
	assert(str(allowed_order.get("production_station_id", "")) == "drink_counter")
	print("[PASS] Order generation only selects products for assigned stations")

	# Verify CustomerSystem forwards the same station filter and leaves the
	# customer in the order line when no assigned station offers an active menu.
	var queue := CustomerQueueController.new()
	queue.customer_move_speed = 1800.0
	add_child(queue)

	var customer_path: Node2D = CUSTOMER_PATH_SCENE.instantiate() as Node2D
	add_child(customer_path)

	var customer_system: CustomerSystem = (
		CUSTOMER_SYSTEM_SCENE.instantiate() as CustomerSystem
	)
	add_child(customer_system)
	(customer_system.get_node("ArrivalTimer") as Timer).stop()
	assert(customer_system.setup_order_system(order_system))
	assert(customer_system.setup_visual_queue(queue, customer_path))
	assert(customer_system.can_generate_order(assigned_station_ids))
	assert(not customer_system.can_generate_order(["grill"]))
	print("[PASS] CustomerSystem checks order availability using the employee station filter")
	await get_tree().create_timer(1.0).timeout
	assert(queue.can_start_service())

	var coordinator_script = preload(
		"res://scripts/systems/production_order_coordinator.gd"
	)
	var coordinator = coordinator_script.new()
	add_child(coordinator)
	assert(coordinator.setup(customer_system, station_manager))

	var filtered_out_order: Dictionary = await coordinator.try_accept_next_customer_order(
		["fryer"]
	)
	assert(filtered_out_order.is_empty())
	assert(queue.get_queue_count() == 1)
	assert(queue.get_waiting_area_count() == 0)
	assert(customer_system.get_tracked_order_count() == 0)

	var accepted_order: Dictionary = await coordinator.try_accept_next_customer_order(
		assigned_station_ids
	)
	assert(not accepted_order.is_empty())
	assert(str(accepted_order.get("production_station_id", "")) == "drink_counter")
	assert(str(accepted_order.get("status", "")) == OrderStatus.PREPARING)
	assert(queue.get_queue_count() == 0)
	assert(queue.get_waiting_area_count() == 1)
	assert(station_manager.get_station("drink_counter").is_cooking())
	print("[PASS] Coordinator and customer intake respect employee-assigned station filters")

	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All EmployeeStationAssignment tests passed!")


func _on_employee_assignment_changed(
	_employee_id: String,
	_previous_station_id: String,
	_new_station_id: String
) -> void:
	_assignment_signal_count += 1
