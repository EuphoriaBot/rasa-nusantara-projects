extends Node

const EMPLOYEE_DATA = preload("res://data/employees/mas_joko.tres")
const EMPLOYEE_PANEL_SCENE = preload("res://scenes/ui/employee_recruitment.tscn")
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	var station_manager := ProductionStationManager.new()
	add_child(station_manager)
	assert(station_manager.setup(STATION_RESOURCES))
	assert(station_manager.set_station_unlocked("grill", true))

	var employee := EmployeeSystem.new()
	employee.employee_data = EMPLOYEE_DATA.duplicate(true) as EmployeeData
	add_child(employee)

	var saved_progress: Dictionary = SaveData.create_default()
	saved_progress["employees"]["hired_ids"] = ["mas_joko"]
	saved_progress["employees"]["employee_progress"] = {"mas_joko": {"total_experience": 0}}
	saved_progress["employees"]["station_assignments"] = {
		"mas_joko": "drink_counter"
	}
	saved_progress["stations"]["unlocked_ids"] = (
		station_manager.get_unlocked_station_ids()
	)
	assert(SaveData.is_valid(saved_progress))
	assert(employee.restore_employee_progress(saved_progress))
	assert(employee.setup_station_assignments(station_manager))

	var panel: EmployeeRecruitment = EMPLOYEE_PANEL_SCENE.instantiate() as EmployeeRecruitment
	add_child(panel)
	panel.setup(employee, station_manager)
	assert(not panel.is_panel_open())
	print("[PASS] Employee panel initializes with the restored staff member")

	(panel.get_node("EmployeeButton") as Button).pressed.emit()
	assert(panel.is_panel_open())
	assert((panel.get_node("Panel/MarginContainer/Content/AssignmentSection") as Control).visible)
	assert((panel.get_node("Panel/MarginContainer/Content/AssignmentSection/CurrentAssignmentLabel") as Label).text == "Tugas saat ini: Meja Minuman")
	var development_section: Control = panel.get_node("Panel/MarginContainer/Content/DevelopmentSection") as Control
	assert(development_section.visible)
	assert((development_section.get_node("DevelopmentLevelLabel") as Label).text == "Level 1 · Pemula")
	assert((development_section.get_node("DevelopmentExperienceLabel") as Label).text == "EXP 0 / 100 menuju Level 2")
	assert(is_equal_approx((development_section.get_node("DevelopmentExperienceBar") as ProgressBar).value, 0.0))
	assert((development_section.get_node("DevelopmentSpecializationLabel") as Label).text == "Spesialisasi: Meja Minuman")
	assert((development_section.get_node("DevelopmentEfficiencyLabel") as Label).text == "Bonus efisiensi saat ini: +3%")
	print("[PASS] Employee panel displays level, EXP progress, specialization, and current efficiency")

	var completed_order: Dictionary = {
		"session_id": "employee_ui_development_session",
		"order_id": 1,
		"production_station_id": "drink_counter"
	}
	assert(employee.award_station_experience("drink_counter", completed_order))
	assert((development_section.get_node("DevelopmentExperienceLabel") as Label).text == "EXP 10 / 100 menuju Level 2")
	assert(is_equal_approx((development_section.get_node("DevelopmentExperienceBar") as ProgressBar).value, 10.0))
	print("[PASS] Employee development UI refreshes immediately when completed orders award EXP")

	var grill_button: Button = _get_station_assign_button(panel, "grill")
	assert(is_instance_valid(grill_button))
	assert(not grill_button.disabled)
	assert(grill_button.text == "TUGASKAN")
	grill_button.pressed.emit()
	assert(employee.get_assigned_station_id() == "grill")
	assert((panel.get_node("Panel/MarginContainer/Content/AssignmentSection/CurrentAssignmentLabel") as Label).text == "Tugas saat ini: Panggangan")
	print("[PASS] Player can assign Mas Joko to the unlocked Grill station")

	var fryer_button: Button = _get_station_assign_button(panel, "fryer")
	assert(is_instance_valid(fryer_button))
	assert(fryer_button.disabled)
	assert(fryer_button.text == "TERKUNCI")
	assert(station_manager.set_station_unlocked("fryer", true))
	await get_tree().process_frame
	fryer_button = _get_station_assign_button(panel, "fryer")
	assert(is_instance_valid(fryer_button))
	assert(not fryer_button.disabled)
	assert(fryer_button.text == "TUGASKAN")
	print("[PASS] Locked facilities cannot be assigned and become selectable after purchase")

	fryer_button.pressed.emit()
	assert(employee.get_assigned_station_id() == "fryer")
	saved_progress["stations"]["unlocked_ids"] = station_manager.get_unlocked_station_ids()
	var captured: Dictionary = employee.capture_employee_progress(saved_progress)
	assert(not captured.is_empty())
	assert(captured["employees"]["station_assignments"]["mas_joko"] == "fryer")
	assert(SaveData.is_valid(captured))
	print("[PASS] UI reassignment updates the persisted employee station assignment")

	assert(station_manager.set_station_unlocked("fryer", false))
	assert(employee.get_assigned_station_id() == "drink_counter")
	assert((panel.get_node("Panel/MarginContainer/Content/AssignmentSection/CurrentAssignmentLabel") as Label).text == "Tugas saat ini: Meja Minuman")
	print("[PASS] Locking an assigned facility triggers the default station fallback in the UI")

	panel.queue_free()
	station_manager.queue_free()
	employee.queue_free()
	print("[SUCCESS] All EmployeeRecruitmentAssignmentUI tests passed!")


func _get_station_assign_button(
	panel: EmployeeRecruitment,
	station_id: String
) -> Button:
	var row_path: String = (
		"Panel/MarginContainer/Content/AssignmentSection/StationScroll/StationList/Station_%s"
		% station_id
	)
	var station_row: Node = panel.get_node_or_null(row_path)
	if station_row == null:
		return null
	return station_row.find_child("AssignButton", true, false) as Button
