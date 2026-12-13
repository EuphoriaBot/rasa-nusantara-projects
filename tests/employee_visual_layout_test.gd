extends Node2D

const EMPLOYEE_VISUAL_SCENE: PackedScene = preload(
	"res://scenes/employees/employee_visual.tscn"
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

	var station_label: Label = employee.get_node("StationLabel") as Label
	assert(is_instance_valid(station_label))

	assert(station_label.offset_left <= -280.0)
	assert(station_label.offset_right <= -65.0)
	assert(
		station_label.offset_right - station_label.offset_left >= 220.0
	)
	assert(station_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT)
	assert(not station_label.clip_text)
	print("[PASS] Employee duty label has a clear, wide layout outside the FoodCart overlap area")

	employee.set_employee_name("Mas Joko")
	employee.set_station_assignment("drink_counter", "Drink Counter")
	employee.set_hired(true)
	await get_tree().process_frame

	assert(employee.is_hired())
	assert(station_label.visible)
	assert(station_label.text == "Tugas: Drink Counter")
	assert(station_label.offset_right <= -65.0)
	print("[PASS] Drink Counter assignment is fully represented after recruitment")

	employee.set_working(true)
	assert(employee.is_working())
	assert(employee.get_status_label_text() == "Bekerja")
	assert(station_label.text == "Tugas: Drink Counter")
	assert(station_label.visible)
	print("[PASS] Work-state changes do not hide or overwrite the duty label")

	employee.set_working(false)
	assert(employee.get_status_label_text() == "Menunggu")
	assert(station_label.text == "Tugas: Drink Counter")
	print("[PASS] Idle-state presentation preserves the assigned station")

	employee.set_station_assignment("boiling_pot", "Boiling Pot")
	assert(employee.get_assigned_station_id() == "boiling_pot")
	assert(station_label.text == "Tugas: Boiling Pot")
	assert(station_label.visible)
	assert(not employee.is_working())
	assert(
		station_label.offset_right - station_label.offset_left >= 220.0
	)
	print("[PASS] Reassignment updates the full duty label without changing its safe layout")

	employee.set_station_assignment("fryer", "Fryer")
	assert(employee.get_assigned_station_id() == "fryer")
	assert(station_label.text == "Tugas: Fryer")
	assert(station_label.visible)
	print("[PASS] Repeated station reassignment keeps one consistent employee presentation")

	employee.set_station_assignment("", "")
	assert(not station_label.visible)
	assert(employee.get_status_label_text() == "Belum ditugaskan")
	print("[PASS] Unassigned employee does not display a stale station badge")

	employee.set_station_assignment("drink_counter", "Drink Counter")
	employee.set_hired(false)
	assert(not employee.visible)
	assert(not station_label.visible)
	assert(station_label.text == "Tugas: Drink Counter")
	print("[PASS] Unhired employee keeps assignment data but hides all employee UI")

	print("[SUCCESS] All EmployeeVisualLayout tests passed!")
