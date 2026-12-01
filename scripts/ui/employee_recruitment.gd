
class_name EmployeeRecruitment
extends Control

const CurrencyFormatter = preload(
	"res://scripts/utils/currency_formatter.gd"
)

var _employee_system: EmployeeSystem

@onready var _panel: PanelContainer = $Panel
@onready var _open_button: Button = $EmployeeButton
@onready var _close_button: Button = $Panel/MarginContainer/Content/Header/CloseButton

@onready var _name_label: Label = $Panel/MarginContainer/Content/NameLabel
@onready var _role_label: Label = $Panel/MarginContainer/Content/RoleLabel
@onready var _description_label: Label = $Panel/MarginContainer/Content/DescriptionLabel
@onready var _automation_label: Label = $Panel/MarginContainer/Content/AutomationLabel
@onready var _balance_label: Label = $Panel/MarginContainer/Content/BalanceLabel
@onready var _hire_button: Button = $Panel/MarginContainer/Content/HireButton
@onready var _status_label: Label = $Panel/MarginContainer/Content/StatusLabel


func _ready() -> void:
	_panel.hide()

	_open_button.pressed.connect(_toggle_panel)
	_close_button.pressed.connect(_panel.hide)
	_hire_button.pressed.connect(_on_hire_pressed)


func setup(employee_system: EmployeeSystem) -> void:
	_employee_system = employee_system

	GameState.money_changed.connect(
		_on_money_changed
	)

	_employee_system.employee_hired.connect(
		_on_employee_hired
	)

	_refresh()


# Panel interactions
func _toggle_panel() -> void:
	if _employee_system == null:
		return

	if _panel.visible:
		_panel.hide()
	else:
		_refresh()
		_panel.show()


func _on_hire_pressed() -> void:
	if _employee_system == null:
		return

	_employee_system.try_hire()

	_refresh()


# Signal handlers
func _on_money_changed(_new_balance: int) -> void:
	_refresh()


func _on_employee_hired() -> void:
	_refresh()


# UI updates
func _refresh() -> void:
	if _employee_system == null:
		return

	_name_label.text = _employee_system.get_employee_name()
	_role_label.text = _employee_system.get_employee_role()
	_description_label.text = _employee_system.get_employee_description()

	_balance_label.text = "Saldo: %s" % (
		CurrencyFormatter.format_rupiah(
			GameState.get_money()
		)
	)

	if _employee_system.is_auto_cooking_unlocked():
		_automation_label.text = "Auto Cooking: Aktif"
	else:
		_automation_label.text = "Auto Cooking: Terkunci"

	if _employee_system.is_hired():
		_open_button.text = "Pegawai (1/1)"
		_hire_button.text = "Sudah direkrut"
		_hire_button.disabled = true
		_status_label.text = "Mas Joko siap bekerja"
		return

	_open_button.text = "Pegawai (0/1)"

	_hire_button.text = "Rekrut - %s" % (
		CurrencyFormatter.format_rupiah(
			_employee_system.get_hire_cost()
		)
	)

	var affordable: bool = _employee_system.can_hire()

	_hire_button.disabled = not affordable

	if affordable:
		_status_label.text = "Siap direkrut"
	else:
		_status_label.text = "Saldo tidak mencukupi"
