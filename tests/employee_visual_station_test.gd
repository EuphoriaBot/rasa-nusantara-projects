extends Node2D

const EMPLOYEE_VISUAL_SCENE: PackedScene = preload(
	"res://scenes/employees/employee_visual.tscn"
)
const FRYER_VISUAL_SCENE: PackedScene = preload(
	"res://scenes/warung/stations/fryer_station_visual.tscn"
)
const FRYER_DATA: ProductionStationData = preload(
	"res://data/stations/fryer.tres"
)


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	var employee: EmployeeVisual = (
		EMPLOYEE_VISUAL_SCENE.instantiate() as EmployeeVisual
	)
	assert(is_instance_valid(employee))
	add_child(employee)
	await get_tree().process_frame

	assert(not employee.visible)
	assert(not employee.is_hired())
	assert(not employee.is_working())
	print("[PASS] Employee visual starts hidden and inactive")

	employee.set_employee_name("Mas Joko")
	assert(employee.get_node("NameLabel").text == "Mas Joko")
	print("[PASS] Employee name remains configurable")

	employee.set_station_assignment("drink_counter", "Drink Counter")
	assert(employee.get_assigned_station_id() == "drink_counter")
	assert(employee.get_assigned_station_name() == "Drink Counter")
	assert(employee.get_station_label_text() == "Tugas: Drink Counter")
	assert(not employee.get_node("StationLabel").visible)
	print("[PASS] Station assignment is recorded without exposing an unhired employee")

	employee.set_hired(true)
	assert(employee.visible)
	assert(employee.is_hired())
	assert(employee.get_node("StationLabel").visible)
	assert(employee.get_status_label_text() == "Menunggu")
	print("[PASS] Hired employee displays its station duty and waiting state")

	employee.set_working(true)
	assert(employee.is_working())
	assert(employee.is_processing())
	assert(employee.get_status_label_text() == "Bekerja")
	print("[PASS] Employee work animation follows the assigned station activity")

	employee.set_working(false)
	assert(not employee.is_working())
	assert(not employee.is_processing())
	assert(employee.get_status_label_text() == "Menunggu")
	print("[PASS] Employee returns to waiting presentation when station is idle")

	# Reassignment updates the visual identity immediately.
	employee.set_station_assignment("fryer", "Fryer")
	assert(employee.get_assigned_station_id() == "fryer")
	assert(employee.get_station_label_text() == "Tugas: Fryer")
	assert(employee.get_status_label_text() == "Menunggu")
	print("[PASS] Station reassignment refreshes the employee duty label")

	# Station visuals expose an explicit stand point for future unlocked
	# facilities. The employee is moved to that anchor in world coordinates.
	var fryer_visual: ProductionStationVisual = (
		FRYER_VISUAL_SCENE.instantiate() as ProductionStationVisual
	)
	assert(is_instance_valid(fryer_visual))
	fryer_visual.position = Vector2(420.0, 180.0)
	add_child(fryer_visual)
	await get_tree().process_frame

	assert(fryer_visual.get_station_id() == FRYER_DATA.station_id)
	var stand_point: Marker2D = fryer_visual.get_employee_stand_point()
	assert(is_instance_valid(stand_point))
	var expected_position: Vector2 = stand_point.global_position
	assert(employee.set_station_anchor(stand_point))
	assert(employee.global_position.is_equal_approx(expected_position))
	var coworker: EmployeeVisual = EMPLOYEE_VISUAL_SCENE.instantiate() as EmployeeVisual
	add_child(coworker)
	await get_tree().process_frame
	assert(coworker.set_station_anchor(stand_point, Vector2(42.0, 0.0)))
	assert(coworker.global_position.is_equal_approx(expected_position + Vector2(42.0, 0.0)))
	assert(not coworker.global_position.is_equal_approx(employee.global_position))
	print("[PASS] Multiple employee visuals can share a station anchor without overlapping")

	# The current Level 1 station remains anchored by the original EmployeeSpawn.
	var drink_anchor := Marker2D.new()
	drink_anchor.position = Vector2(-75.0, -42.0)
	add_child(drink_anchor)
	await get_tree().process_frame
	assert(employee.set_station_anchor(drink_anchor))
	assert(employee.position.is_equal_approx(drink_anchor.global_position))
	print("[PASS] Existing Level 1 employee anchor remains compatible")

	employee.set_station_assignment("", "")
	assert(employee.get_assigned_station_id().is_empty())
	assert(not employee.get_node("StationLabel").visible)
	assert(employee.get_status_label_text() == "Belum ditugaskan")
	employee.set_working(true)
	assert(not employee.is_working())
	assert(not employee.is_processing())
	print("[PASS] Unassigned employee cannot appear to be working")

	employee.set_station_assignment("drink_counter", "Drink Counter")
	employee.set_working(true)
	assert(employee.is_working())
	employee.set_hired(false)
	assert(not employee.visible)
	assert(not employee.is_working())
	assert(not employee.is_processing())
	assert(not employee.get_node("StationLabel").visible)
	print("[PASS] Unhiring hides the visual and safely stops work animation")

	print("[SUCCESS] All EmployeeVisualStation tests passed!")
