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

@onready var _panel: PanelContainer = $Panel
@onready var _open_button: Button = $EmployeeButton
@onready var _close_button: Button = $Panel/MarginContainer/Content/Header/CloseButton
@onready var _name_label: Label = $Panel/MarginContainer/Content/NameLabel
@onready var _role_label: Label = $Panel/MarginContainer/Content/RoleLabel
@onready var _description_label: Label = $Panel/MarginContainer/Content/DescriptionLabel
@onready var _automation_label: Label = $Panel/MarginContainer/Content/AutomationLabel
@onready var _assignment_section: VBoxContainer = $Panel/MarginContainer/Content/AssignmentSection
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
	_configure_panel_style()


func setup(
	employee_system: EmployeeSystem,
	station_manager: ProductionStationManager = null
) -> void:
	_employee_system = employee_system
	_station_manager = station_manager

	if not GameState.money_changed.is_connected(_on_money_changed):
		GameState.money_changed.connect(_on_money_changed)
	if not _employee_system.employee_hired.is_connected(_on_employee_hired):
		_employee_system.employee_hired.connect(_on_employee_hired)
	if not _employee_system.employee_assignment_changed.is_connected(
		_on_employee_assignment_changed
	):
		_employee_system.employee_assignment_changed.connect(
			_on_employee_assignment_changed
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
		_status_label.text = "Mas Joko siap bekerja. Tentukan fasilitas tugasnya."
	_refresh()


func _on_assign_station_pressed(station_id: String) -> void:
	if _employee_system == null:
		return
	if _employee_system.assign_employee_to_station(
		str(_employee_system.employee_data.employee_id),
		station_id
	):
		_assignment_status_label.text = "Penugasan diperbarui. Auto Cooking mengikuti fasilitas ini."
	else:
		_assignment_status_label.text = "Penugasan gagal. Pastikan fasilitas sudah dimiliki."
	_refresh_station_assignment_summary()


func _on_money_changed(_new_balance: int) -> void:
	_refresh()


func _on_employee_hired() -> void:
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

	_name_label.text = _employee_system.get_employee_name()
	_role_label.text = _employee_system.get_employee_role()
	_description_label.text = _employee_system.get_employee_description()
	_balance_label.text = "Saldo: %s" % CurrencyFormatter.format_rupiah(
		GameState.get_money()
	)
	_automation_label.text = (
		"Auto Cooking: Aktif"
		if _employee_system.is_auto_cooking_unlocked()
		else "Auto Cooking: Terkunci"
	)

	var is_hired: bool = _employee_system.is_hired()
	_panel.offset_top = -310.0 if is_hired else -235.0
	_panel.offset_bottom = 310.0 if is_hired else 235.0
	_open_button.text = "Pegawai (1/1)" if is_hired else "Pegawai (0/1)"
	_description_label.visible = not is_hired
	_balance_label.visible = not is_hired
	_hire_button.visible = not is_hired
	_status_label.visible = not is_hired
	_assignment_section.visible = is_hired

	if not is_hired:
		_hire_button.text = "Rekrut - %s" % CurrencyFormatter.format_rupiah(
			_employee_system.get_hire_cost()
		)
		_hire_button.disabled = not _employee_system.can_hire()
		_status_label.text = (
			"Siap direkrut"
			if _employee_system.can_hire()
			else "Saldo tidak mencukupi atau fasilitas awal belum tersedia"
		)
		return

	_refresh_station_rows()
	_refresh_station_assignment_summary()


func _refresh_station_rows() -> void:
	for child in _station_list.get_children():
		_station_list.remove_child(child)
		child.queue_free()

	if not is_instance_valid(_station_manager) or not _station_manager.is_initialized():
		var unavailable_label := _make_label(
			"Data fasilitas belum tersedia.",
			12,
			COLOR_MUTED
		)
		_station_list.add_child(unavailable_label)
		return

	for station_id in _station_manager.get_station_ids():
		var station_data: ProductionStationData = (
			_station_manager.get_station_data(station_id)
		)
		if station_data == null:
			continue
		_station_list.add_child(_create_station_assignment_row(station_data))


func _create_station_assignment_row(
	station_data: ProductionStationData
) -> Control:
	var station_id: String = station_data.station_id
	var unlocked: bool = _station_manager.is_station_unlocked(station_id)
	var assigned: bool = (
		_employee_system.get_assigned_station_id() == station_id
	)

	var row_panel := PanelContainer.new()
	row_panel.name = "Station_%s" % station_id
	row_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(
			COLOR_PAPER if unlocked else Color("#E4D9C2"),
			COLOR_GOLD if assigned else COLOR_PAPER_DARK,
			2 if assigned else 1
		)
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
	var name_color: Color = COLOR_TEXT if unlocked else COLOR_LOCKED
	details.add_child(_make_label(station_name, 14, name_color))
	var detail_text: String = "Fasilitas tersedia untuk tugas pegawai."
	if not unlocked:
		detail_text = "Terkunci · Butuh Business Level %d dan pembelian di FASILITAS." % station_data.required_business_level
	elif assigned:
		detail_text = "Mas Joko sedang bertugas di sini."
	var detail_label := _make_label(detail_text, 9, COLOR_MUTED)
	detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(detail_label)

	var assign_button := _make_button(
		"AKTIF" if assigned else ("TUGASKAN" if unlocked else "TERKUNCI"),
		Vector2(104, 36)
	)
	assign_button.name = "AssignButton"
	assign_button.disabled = not unlocked or assigned
	assign_button.pressed.connect(_on_assign_station_pressed.bind(station_id))
	row.add_child(assign_button)
	return row_panel


func _refresh_station_assignment_summary() -> void:
	if _employee_system == null or not _employee_system.is_hired():
		return

	var station_id: String = _employee_system.get_assigned_station_id()
	if station_id.is_empty():
		_current_assignment_label.text = "Tugas saat ini: Belum ditentukan"
	else:
		_current_assignment_label.text = "Tugas saat ini: %s" % _get_localized_station_name(
			station_id
		)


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
