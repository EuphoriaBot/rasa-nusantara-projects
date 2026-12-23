extends Node

const EMPLOYEE_DATA = preload("res://data/employees/mas_joko.tres")
const PRODUCTION_DATA = preload("res://data/upgrades/production_equipment.tres")
const CUSTOMER_SCENE = preload("res://scenes/customers/customer_system.tscn")
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]

var _test_path: String
var _original_economy: Dictionary = {}


func _ready() -> void:
	_original_economy = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not _original_economy.is_empty())
	_test_path = "user://employee_assignment_test_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	await _run_tests()


func _run_tests() -> void:
	var manager_one := ProductionStationManager.new()
	add_child(manager_one)
	assert(manager_one.setup(STATION_RESOURCES))

	var employee_one := EmployeeSystem.new()
	employee_one.employee_data = EMPLOYEE_DATA.duplicate(true) as EmployeeData
	add_child(employee_one)

	var customer_one: CustomerSystem = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(customer_one)
	var cooking_one := CookingSystem.new()
	cooking_one.customer_system = customer_one
	add_child(cooking_one)
	var upgrade_one := UpgradeSystem.new()
	upgrade_one.cooking_system = cooking_one
	upgrade_one.production_data = PRODUCTION_DATA
	add_child(upgrade_one)

	var session_one := SaveSession.new()
	session_one.autosave_interval = 600.0
	add_child(session_one)
	assert(
		session_one.start_session(
			upgrade_one,
			employee_one,
			_test_path,
			cooking_one,
			null,
			null,
			null,
			manager_one
		) == OK
	)
	assert(employee_one.setup_station_assignments(manager_one))
	GameState.add_money(EMPLOYEE_DATA.hire_cost)
	assert(employee_one.try_hire())
	assert(employee_one.get_assigned_station_id() == "drink_counter")
	print("[PASS] SaveSession starts with the employee's default assignment")

	assert(manager_one.set_station_unlocked("grill", true))
	assert(employee_one.assign_employee_to_station("mas_joko", "grill"))
	await get_tree().process_frame
	await get_tree().process_frame

	var saved: Dictionary = SaveManager.load_game(_test_path)
	assert(saved["error"] == OK)
	assert(saved["data"]["stations"]["unlocked_ids"].has("grill"))
	assert(saved["data"]["employees"]["station_assignments"]["mas_joko"] == "grill")
	print("[PASS] Employee station reassignment is committed by SaveSession")

	# Recreate the runtime to prove that station ownership is restored before
	# the saved employee assignment is applied.
	session_one.queue_free()
	upgrade_one.queue_free()
	cooking_one.queue_free()
	customer_one.queue_free()
	employee_one.queue_free()
	manager_one.queue_free()
	await get_tree().process_frame

	var manager_two := ProductionStationManager.new()
	add_child(manager_two)
	assert(manager_two.setup(STATION_RESOURCES))
	var employee_two := EmployeeSystem.new()
	employee_two.employee_data = EMPLOYEE_DATA.duplicate(true) as EmployeeData
	add_child(employee_two)
	var customer_two: CustomerSystem = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(customer_two)
	var cooking_two := CookingSystem.new()
	cooking_two.customer_system = customer_two
	add_child(cooking_two)
	var upgrade_two := UpgradeSystem.new()
	upgrade_two.cooking_system = cooking_two
	upgrade_two.production_data = PRODUCTION_DATA
	add_child(upgrade_two)
	var session_two := SaveSession.new()
	session_two.autosave_interval = 600.0
	add_child(session_two)
	assert(
		session_two.start_session(
			upgrade_two,
			employee_two,
			_test_path,
			null,
			null,
			null,
			null,
			manager_two
		) == OK
	)
	assert(manager_two.is_station_unlocked("grill"))
	assert(employee_two.get_assigned_station_id().is_empty())
	assert(employee_two.setup_station_assignments(manager_two))
	assert(employee_two.get_assigned_station_id() == "grill")
	print("[PASS] Saved Grill assignment restores after station ownership")

	assert(session_two.save_now() == OK)
	session_two.queue_free()
	upgrade_two.queue_free()
	cooking_two.queue_free()
	customer_two.queue_free()
	employee_two.queue_free()
	manager_two.queue_free()
	await get_tree().process_frame
	_cleanup_test_files()
	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All EmployeeStationAssignmentPersistence tests passed!")


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)
			assert(error == OK)
