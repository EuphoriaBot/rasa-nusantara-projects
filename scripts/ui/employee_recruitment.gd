class_name EmployeeRecruitment
extends Control

signal panel_opened

const CurrencyFormatter = preload(
	"res://scripts/utils/currency_formatter.gd"
)

const COLOR_PAPER: Color = Color("#F3E5C8")
const COLOR_PAPER_DARK: Color = Color("#D9C49D")
const COLOR_WOOD: Color = Color("#65432D")
const COLOR_WOOD_DARK: Color = Color("#493023")
const COLOR_GOLD: Color = Color("#D6B477")
const COLOR_GREEN: Color = Color("#667A4D")
const COLOR_GREEN_DARK: Color = Color("#52643F")
const COLOR_TEXT: Color = Color("#463224")
const COLOR_MUTED: Color = Color("#7D6B55")
const COLOR_LOCKED: Color = Color("#A2937B")

var _employee_system: EmployeeSystem
var _station_manager: ProductionStationManager
var _selected_employee_id: String = ""

@onready var _panel: PanelContainer = $Panel
@onready var _open_button: Button = $EmployeeButton
@onready var _close_button: Button = $Panel/MarginContainer/Content/Header/CloseButton
@onready var _name_label: Label = $Panel/MarginContainer/Content/NameLabel
@onready var _role_label: Label = $Panel/MarginContainer/Content/RoleLabel
@onready var _description_label: Label = $Panel/MarginContainer/Content/DescriptionLabel
@onready var _automation_label: Label = $Panel/MarginContainer/Content/AutomationLabel
@onready var _development_section: Control = $Panel/MarginContainer/Content/DevelopmentSection
@onready var _development_level_label: Label = $Panel/MarginContainer/Content/DevelopmentSection/DevelopmentLevelLabel
@onready var _development_experience_label: Label = $Panel/MarginContainer/Content/DevelopmentSection/DevelopmentExperienceLabel
@onready var _development_experience_bar: ProgressBar = $Panel/MarginContainer/Content/DevelopmentSection/DevelopmentExperienceBar
@onready var _development_specialization_label: Label = $Panel/MarginContainer/Content/DevelopmentSection/DevelopmentSpecializationLabel
@onready var _development_efficiency_label: Label = $Panel/MarginContainer/Content/DevelopmentSection/DevelopmentEfficiencyLabel
@onready var _candidate_section: Control = $Panel/MarginContainer/Content/CandidateSection
@onready var _candidate_list: VBoxContainer = $Panel/MarginContainer/Content/CandidateSection/CandidateScroll/CandidateList
@onready var _assignment_section: VBoxContainer = $Panel/MarginContainer/Content/AssignmentSection
@onready var _employee_select: OptionButton = $Panel/MarginContainer/Content/AssignmentSection/EmployeeSelect
@onready var _current_assignment_label: Label = $Panel/MarginContainer/Content/AssignmentSection/CurrentAssignmentLabel
@onready var _station_list: VBoxContainer = $Panel/MarginContainer/Content/AssignmentSection/StationScroll/StationList
@onready var _assignment_status_label: Label = $Panel/MarginContainer/Content/AssignmentSection/AssignmentStatusLabel
@onready var _balance_label: Label = $Panel/MarginContainer/Content/BalanceLabel
@onready var _hire_button: Button = $Panel/MarginContainer/Content/HireButton
@onready var _status_label: Label = $Panel/MarginContainer/Content/StatusLabel


func _ready() -> void:
	_panel.hide()
	_open_button.pressed.connect(_toggle_panel)
	_close_button.pressed.connect(_panel.hide)
	_hire_button.pressed.connect(_on_hire_pressed)
	_employee_select.item_selected.connect(_on_employee_selected)
	_configure_panel_style()


func setup(
	employee_system: EmployeeSystem,
	station_manager: ProductionStationManager = null
) -> void:
	_employee_system = employee_system
	_station_manager = station_manager

	if not GameState.money_changed.is_connected(_on_money_changed):
		GameState.money_changed.connect(_on_money_changed)
	if not GameState.business_level_changed.is_connected(_on_business_level_changed):
		GameState.business_level_changed.connect(_on_business_level_changed)
	if not _employee_system.employee_hired.is_connected(_on_employee_hired):
		_employee_system.employee_hired.connect(_on_employee_hired)
	if not _employee_system.employee_roster_changed.is_connected(_on_employee_roster_changed):
		_employee_system.employee_roster_changed.connect(_on_employee_roster_changed)
	if not _employee_system.employee_assignment_changed.is_connected(
		_on_employee_assignment_changed
	):
		_employee_system.employee_assignment_changed.connect(
			_on_employee_assignment_changed
		)

	if not _employee_system.employee_progress_changed.is_connected(
		_on_employee_progress_changed
	):
		_employee_system.employee_progress_changed.connect(
			_on_employee_progress_changed
		)
	if is_instance_valid(_station_manager):
		if not _station_manager.station_availability_changed.is_connected(
			_on_station_availability_changed
		):
			_station_manager.station_availability_changed.connect(
				_on_station_availability_changed
			)

	_refresh()


func is_panel_open() -> bool:
	return is_instance_valid(_panel) and _panel.visible


func _toggle_panel() -> void:
	if _employee_system == null:
		return
	if _panel.visible:
		_panel.hide()
	else:
		_refresh()
		_panel.show()
		panel_opened.emit()


func _on_hire_pressed() -> void:
	if _employee_system == null:
		return
	if _employee_system.try_hire():
		_status_label.text = "Pegawai berhasil direkrut. Tentukan fasilitas tugasnya."
	_refresh()


func _on_candidate_hire_pressed(employee_id: String) -> void:
	if _employee_system == null:
		return
	if _employee_system.try_hire_employee(employee_id):
		_selected_employee_id = employee_id
		_status_label.text = "%s bergabung dengan tim restoran." % _employee_system.get_employee_name(employee_id)
	else:
		_status_label.text = "Rekrutmen belum tersedia. Periksa saldo, level, dan kapasitas pegawai."
	_refresh()


func _on_assign_station_pressed(station_id: String) -> void:
	if _employee_system == null or _selected_employee_id.is_empty():
		return
	if _employee_system.assign_employee_to_station(
		_selected_employee_id,
		station_id
	):
		_assignment_status_label.text = "%s ditugaskan ke fasilitas ini." % _employee_system.get_employee_name(_selected_employee_id)
	else:
		_assignment_status_label.text = "Penugasan gagal. Pastikan pegawai dan fasilitas tersedia."
	_refresh()


func _on_employee_selected(index: int) -> void:
	if index < 0 or index >= _employee_select.item_count:
		return
	_selected_employee_id = str(_employee_select.get_item_metadata(index))
	_refresh_selected_employee()
	_refresh_station_rows()
	_refresh_station_assignment_summary()


func _on_money_changed(_new_balance: int) -> void:
	_refresh()


func _on_employee_hired() -> void:
	_refresh()


func _on_employee_roster_changed() -> void:
	_refresh()


func _on_employee_progress_changed(
	employee_id: String,
	_new_level: int,
	_total_experience: int
) -> void:
	if employee_id == _selected_employee_id:
		_refresh_selected_employee()


func _on_business_level_changed(_new_level: int) -> void:
	_refresh()


func _on_employee_assignment_changed(
	_employee_id: String,
	_previous_station_id: String,
	_new_station_id: String
) -> void:
	_refresh()


func _on_station_availability_changed(
	_station_id: String,
	_is_unlocked: bool
) -> void:
	_refresh()


func _refresh() -> void:
	if _employee_system == null:
		return

	var hired_ids: Array[String] = _employee_system.get_hired_employee_ids()
	var hired_count: int = hired_ids.size()
	var capacity: int = _employee_system.get_employee_capacity()
	_open_button.text = "Pegawai (%d/%d)" % [hired_count, capacity]
	_panel.offset_top = -380.0
	_panel.offset_bottom = 380.0
	_candidate_section.visible = true
	_assignment_section.visible = hired_count > 0
	_development_section.visible = hired_count > 0
	_balance_label.visible = true
	_balance_label.text = "Saldo: %s" % CurrencyFormatter.format_rupiah(GameState.get_money())
	_hire_button.visible = false
	_status_label.visible = true
	_description_label.visible = true

	if hired_count > 0:
		if not hired_ids.has(_selected_employee_id):
			_selected_employee_id = hired_ids[0]
		_refresh_employee_selector(hired_ids)
		_refresh_selected_employee()
	else:
		_selected_employee_id = ""
		_name_label.text = "Rekrut Pegawai"
		_role_label.text = "Bangun tim untuk memperluas operasional."
		_description_label.text = "Kandidat terbuka mengikuti Business Level. Setiap pegawai dapat ditugaskan ke satu fasilitas produksi."
		_automation_label.text = "Kapasitas: %d pegawai" % capacity
		_development_level_label.text = "Belum ada perkembangan pegawai."
		_development_experience_label.text = "Rekrut pegawai untuk mulai mengumpulkan EXP."
		_development_experience_bar.value = 0.0
		_development_specialization_label.text = "Spesialisasi: -"
		_development_efficiency_label.text = "Bonus efisiensi: -"
		_employee_select.clear()
		_current_assignment_label.text = "Belum ada pegawai yang direkrut."
		_assignment_status_label.text = "Rekrut pegawai untuk mengatur tugas fasilitas."

	_refresh_candidate_rows()
	if hired_count > 0:
		_refresh_station_rows()
		_refresh_station_assignment_summary()
	_status_label.text = "%d slot pegawai tersisa." % _employee_system.get_remaining_employee_capacity()


func _refresh_employee_selector(hired_ids: Array[String]) -> void:
	_employee_select.clear()
	var selected_index: int = 0
	for index in range(hired_ids.size()):
		var employee_id: String = hired_ids[index]
		_employee_select.add_item(
			"%s · %s" % [
				_employee_system.get_employee_name(employee_id),
				_employee_system.get_employee_role(employee_id)
			]
		)
		_employee_select.set_item_metadata(index, employee_id)
		if employee_id == _selected_employee_id:
			selected_index = index
	_employee_select.select(selected_index)
	_employee_select.visible = hired_ids.size() > 1
	if not hired_ids.is_empty():
		_selected_employee_id = hired_ids[selected_index]


func _refresh_selected_employee() -> void:
	if _selected_employee_id.is_empty():
		return
	_name_label.text = _employee_system.get_employee_name(_selected_employee_id)
	_role_label.text = _employee_system.get_employee_role(_selected_employee_id)
	_description_label.text = _employee_system.get_employee_description(_selected_employee_id)
	_automation_label.text = (
		"Auto Cooking: Aktif"
		if _employee_system.is_auto_cooking_unlocked(_selected_employee_id)
		else "Auto Cooking: Terkunci"
	)
	var progress: Dictionary = _employee_system.get_employee_experience_summary(
		_selected_employee_id
	)
	var level: int = int(progress.get("level", 1))
	var title: String = str(progress.get("title", "Pemula"))
	_development_level_label.text = "Level %d · %s" % [level, title]
	if bool(progress.get("is_max_level", false)):
		_development_experience_label.text = "EXP %d / 1.000 · Level maksimum" % int(progress.get("total_experience", 0))
	else:
		_development_experience_label.text = "EXP %d / %d menuju Level %d" % [
			int(progress.get("experience_in_level", 0)),
			int(progress.get("experience_needed", 0)),
			level + 1
		]
	_development_experience_bar.value = float(progress.get("progress", 0.0)) * 100.0
	var employee_record: EmployeeData = _employee_system.get_employee_data(_selected_employee_id)
	var assigned_station: String = _employee_system.get_assigned_station_id(_selected_employee_id)
	var specialization: String = "Umum"
	if employee_record != null and not employee_record.default_station_id.is_empty():
		specialization = _get_localized_station_name(employee_record.default_station_id)
		if assigned_station != employee_record.default_station_id:
			specialization += " · tidak aktif di tugas sekarang"
	_development_specialization_label.text = "Spesialisasi: %s" % specialization
	var efficiency_bonus: float = _employee_system.get_employee_efficiency_bonus(
		_selected_employee_id,
		assigned_station
	)
	_development_efficiency_label.text = "Bonus efisiensi saat ini: +%d%%" % roundi(efficiency_bonus * 100.0)


func _refresh_candidate_rows() -> void:
	for child in _candidate_list.get_children():
		_candidate_list.remove_child(child)
		child.queue_free()

	if _employee_system == null:
		return
	var current_level: int = GameState.get_warung_level()
	var has_candidates: bool = false
	for employee_id in _employee_system.get_employee_ids():
		if _employee_system.is_employee_hired(employee_id):
			continue
		var record: EmployeeData = _employee_system.get_employee_data(employee_id)
		if record == null:
			continue
		has_candidates = true
		_candidate_list.add_child(_create_candidate_row(record, current_level))
	if not has_candidates:
		_candidate_list.add_child(_make_label("Semua kandidat sudah direkrut.", 11, COLOR_MUTED))


func _create_candidate_row(
	record: EmployeeData,
	current_level: int
) -> Control:
	var row_panel := PanelContainer.new()
	row_panel.name = "Candidate_%s" % record.employee_id
	row_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_PAPER_DARK, 1)
	)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 5)
	row_panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	margin.add_child(row)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(_make_label("%s · %s" % [record.display_name, record.role], 12, COLOR_TEXT))
	var requirement_text: String
	if record.required_business_level > current_level:
		requirement_text = "Butuh Business Level %d" % record.required_business_level
	elif not _employee_system.can_recruit_more_employees():
		requirement_text = "Kapasitas pegawai penuh"
	else:
		requirement_text = CurrencyFormatter.format_rupiah(record.hire_cost)
	details.add_child(_make_label(requirement_text, 9, COLOR_MUTED))
	row.add_child(details)
	var can_hire: bool = _employee_system.can_hire_employee(record.employee_id)
	var button_text: String = "REKRUT"
	if not can_hire:
		if record.required_business_level > current_level:
			button_text = "TERKUNCI"
		elif not _employee_system.can_recruit_more_employees():
			button_text = "PENUH"
		else:
			button_text = "SALDO KURANG"
	var hire_button := _make_button(button_text, Vector2(100, 34))
	hire_button.name = "HireButton"
	hire_button.disabled = not can_hire
	hire_button.pressed.connect(_on_candidate_hire_pressed.bind(record.employee_id))
	row.add_child(hire_button)
	return row_panel


func _refresh_station_rows() -> void:
	for child in _station_list.get_children():
		_station_list.remove_child(child)
		child.queue_free()

	if not is_instance_valid(_station_manager) or not _station_manager.is_initialized():
		_station_list.add_child(_make_label("Data fasilitas belum tersedia.", 12, COLOR_MUTED))
		return

	for station_id in _station_manager.get_station_ids():
		var station_data: ProductionStationData = _station_manager.get_station_data(station_id)
		if station_data == null:
			continue
		_station_list.add_child(_create_station_assignment_row(station_data))


func _create_station_assignment_row(station_data: ProductionStationData) -> Control:
	var station_id: String = station_data.station_id
	var unlocked: bool = _station_manager.is_station_unlocked(station_id)
	var assigned: bool = _employee_system.get_assigned_station_id(_selected_employee_id) == station_id
	var row_panel := PanelContainer.new()
	row_panel.name = "Station_%s" % station_id
	row_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER if unlocked else Color("#E4D9C2"), COLOR_GOLD if assigned else COLOR_PAPER_DARK, 2 if assigned else 1)
	)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 7)
	row_panel.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 1)
	row.add_child(details)
	var station_name: String = _get_localized_station_name(station_id)
	details.add_child(_make_label(station_name, 14, COLOR_TEXT if unlocked else COLOR_LOCKED))
	var detail_text: String = "Fasilitas tersedia untuk tugas pegawai."
	if not unlocked:
		detail_text = "Terkunci · Butuh Business Level %d dan pembelian di FASILITAS." % station_data.required_business_level
	elif assigned:
		detail_text = "%s sedang bertugas di sini." % _employee_system.get_employee_name(_selected_employee_id)
	var detail_label := _make_label(detail_text, 9, COLOR_MUTED)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(detail_label)
	var assign_button := _make_button("AKTIF" if assigned else ("TUGASKAN" if unlocked else "TERKUNCI"), Vector2(104, 36))
	assign_button.name = "AssignButton"
	assign_button.disabled = not unlocked or assigned
	assign_button.pressed.connect(_on_assign_station_pressed.bind(station_id))
	row.add_child(assign_button)
	return row_panel


func _refresh_station_assignment_summary() -> void:
	if _employee_system == null or _selected_employee_id.is_empty():
		return
	var station_id: String = _employee_system.get_assigned_station_id(_selected_employee_id)
	if station_id.is_empty():
		_current_assignment_label.text = "Tugas saat ini: Belum ditentukan"
	else:
		_current_assignment_label.text = "Tugas saat ini: %s" % _get_localized_station_name(station_id)


func _get_localized_station_name(station_id: String) -> String:
	match station_id:
		"drink_counter":
			return "Meja Minuman"
		"fryer":
			return "Penggorengan"
		"stove":
			return "Kompor"
		"boiling_pot":
			return "Panci Rebus"
		"grill":
			return "Panggangan"
		_:
			return station_id.replace("_", " ").capitalize()


func _configure_panel_style() -> void:
	_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD, 2)
	)
	_open_button.focus_mode = Control.FOCUS_NONE
	_open_button.add_theme_color_override("font_color", COLOR_PAPER)
	_open_button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(COLOR_WOOD, COLOR_GOLD, 2)
	)
	_open_button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(Color("#795638"), COLOR_GOLD, 2)
	)
	_open_button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(COLOR_WOOD_DARK, COLOR_GOLD, 2)
	)
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(COLOR_WOOD, COLOR_GOLD, 1)
	)
	_close_button.add_theme_color_override("font_color", COLOR_PAPER)


func _make_label(
	text_value: String,
	font_size: int,
	color: Color
) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text_value: String, minimum_size: Vector2) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 9)
	button.add_theme_color_override("font_color", COLOR_PAPER)
	button.add_theme_color_override("font_disabled_color", COLOR_MUTED)
	button.add_theme_stylebox_override("normal", _make_stylebox(COLOR_GREEN, COLOR_WOOD, 1))
	button.add_theme_stylebox_override("hover", _make_stylebox(Color("#82945F"), COLOR_GOLD, 1))
	button.add_theme_stylebox_override("pressed", _make_stylebox(COLOR_GREEN_DARK, COLOR_GOLD, 1))
	button.add_theme_stylebox_override("disabled", _make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD, 1))
	return button


func _make_stylebox(
	background: Color,
	border: Color,
	border_width: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style
