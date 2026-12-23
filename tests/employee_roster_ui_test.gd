extends Node

const EMPLOYEE_CATALOG: Array[EmployeeData] = [
	preload("res://data/employees/mas_joko.tres"),
	preload("res://data/employees/mbak_sari.tres"),
	preload("res://data/employees/bang_budi.tres"),
	preload("res://data/employees/mbak_rina.tres"),
	preload("res://data/employees/mas_wayan.tres"),
	preload("res://data/employees/mbak_dewi.tres"),
	preload("res://data/employees/mas_fajar.tres"),
	preload("res://data/employees/mbak_nia.tres")
]
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]
const EMPLOYEE_PANEL_SCENE: PackedScene = preload(
	"res://scenes/ui/employee_recruitment.tscn"
)

var _original_economy: Dictionary = {}


func _ready() -> void:
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	_run_tests()


func _run_tests() -> void:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["business"]["level"] = 2
	snapshot["economy"]["money"] = 1000000
	snapshot["economy"]["total_earnings"] = 1000000
	assert(GameState.restore_economy_progress(snapshot))

	var station_manager := ProductionStationManager.new()
	add_child(station_manager)
	assert(station_manager.setup(STATION_RESOURCES))
	assert(station_manager.restore_unlocked_station_ids(["drink_counter", "fryer", "stove"]))

	var employee := EmployeeSystem.new()
	employee.employee_data = EMPLOYEE_CATALOG[0]
	add_child(employee)
	assert(employee.configure_employee_catalog(EMPLOYEE_CATALOG, BUSINESS_CATALOG))
	assert(employee.setup_station_assignments(station_manager))

	var panel: EmployeeRecruitment = EMPLOYEE_PANEL_SCENE.instantiate() as EmployeeRecruitment
	add_child(panel)
	panel.setup(employee, station_manager)
	(panel.get_node("EmployeeButton") as Button).pressed.emit()
	assert(panel.is_panel_open())
	assert((panel.get_node("EmployeeButton") as Button).text == "Pegawai (0/2)")
	print("[PASS] Employee roster UI displays current business capacity")

	var joko_hire: Button = _get_hire_button(panel, "mas_joko")
	assert(is_instance_valid(joko_hire))
	assert(not joko_hire.disabled)
	joko_hire.pressed.emit()
	assert(employee.is_employee_hired("mas_joko"))
	assert((panel.get_node("EmployeeButton") as Button).text == "Pegawai (1/2)")
	print("[PASS] First employee can be recruited through the candidate list")

	var budi_hire: Button = _get_hire_button(panel, "bang_budi")
	assert(is_instance_valid(budi_hire))
	assert(not budi_hire.disabled)
	budi_hire.pressed.emit()
	assert(employee.is_employee_hired("bang_budi"))
	assert((panel.get_node("EmployeeButton") as Button).text == "Pegawai (2/2)")
	print("[PASS] Second employee can be recruited within Level 2 capacity")

	var employee_select: OptionButton = panel.get_node(
		"Panel/MarginContainer/Content/AssignmentSection/EmployeeSelect"
	) as OptionButton
	assert(employee_select.visible)
	assert(employee_select.item_count == 2)
	employee_select.select(1)
	employee_select.item_selected.emit(1)
	assert((panel.get_node("Panel/MarginContainer/Content/NameLabel") as Label).text == "Bang Budi")
	print("[PASS] Hired employees can be selected independently for station assignment")

	var station_row: Node = panel.get_node_or_null(
		"Panel/MarginContainer/Content/AssignmentSection/StationScroll/StationList/Station_stove"
	)
	assert(station_row != null)
	var assign_button: Button = station_row.find_child("AssignButton", true, false) as Button
	assert(is_instance_valid(assign_button))
	assert(not assign_button.disabled)
	assign_button.pressed.emit()
	assert(employee.get_assigned_station_id("bang_budi") == "stove")
	print("[PASS] Selected employee can be assigned without changing another employee's station")

	var third_hire: Button = _get_hire_button(panel, "mbak_sari")
	assert(is_instance_valid(third_hire))
	assert(third_hire.disabled)
	print("[PASS] Recruitment UI enforces the current business employee capacity")

	snapshot["stations"]["unlocked_ids"] = station_manager.get_unlocked_station_ids()
	var captured: Dictionary = employee.capture_employee_progress(snapshot)
	assert(not captured.is_empty())
	assert(captured["employees"]["hired_ids"] == ["mas_joko", "bang_budi"])
	assert(captured["employees"]["station_assignments"]["bang_budi"] == "stove")
	print("[PASS] UI recruitment and assignment are reflected in the save snapshot")

	panel.queue_free()
	station_manager.queue_free()
	employee.queue_free()
	assert(GameState.restore_economy_progress(_original_economy))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All EmployeeRosterUI tests passed!")


func _get_hire_button(panel: EmployeeRecruitment, employee_id: String) -> Button:
	var row: Node = panel.get_node_or_null(
		"Panel/MarginContainer/Content/CandidateSection/CandidateScroll/CandidateList/Candidate_%s"
		% employee_id
	)
	if row == null:
		return null
	return row.find_child("HireButton", true, false) as Button
