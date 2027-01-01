class_name UpgradePanel
extends PanelContainer

const CurrencyFormatter = preload(
	"res://scripts/utils/currency_formatter.gd"
)
const PRIMARY_STATION_ID: String = "drink_counter"

var _upgrade_system: UpgradeSystem
var _selected_station_id: String = PRIMARY_STATION_ID
var _signals_connected: bool = false

@onready var _title_label: Label = $MarginContainer/VBoxContainer/Header/TitleLabel
@onready var _close_button: Button = $MarginContainer/VBoxContainer/Header/CloseButton
@onready var _name_label: Label = $MarginContainer/VBoxContainer/NameLabel
@onready var _level_label: Label = $MarginContainer/VBoxContainer/LevelLabel
@onready var _current_duration_label: Label = $MarginContainer/VBoxContainer/CurrentDurationLabel
@onready var _next_duration_label: Label = $MarginContainer/VBoxContainer/NextDurationLabel
@onready var _balance_label: Label = $MarginContainer/VBoxContainer/BalanceLabel
@onready var _purchase_button: Button = $MarginContainer/VBoxContainer/PurchaseButton
@onready var _status_label: Label = $MarginContainer/VBoxContainer/StatusLabel


func _ready() -> void:
	hide()
	_close_button.pressed.connect(hide)
	_purchase_button.pressed.connect(_on_purchase_button_pressed)


func setup(upgrade_system: UpgradeSystem) -> bool:
	if not is_instance_valid(upgrade_system):
		return false
	_upgrade_system = upgrade_system

	if not _signals_connected:
		if not GameState.money_changed.is_connected(_on_money_changed):
			GameState.money_changed.connect(_on_money_changed)
		if not _upgrade_system.station_upgrade_purchased.is_connected(
			_on_station_upgrade_purchased
		):
			_upgrade_system.station_upgrade_purchased.connect(
				_on_station_upgrade_purchased
			)
		_signals_connected = true

	_refresh()
	return true


func show_panel() -> void:
	show_for_station(PRIMARY_STATION_ID)


func show_for_station(station_id: String) -> bool:
	if _upgrade_system == null or not _upgrade_system.has_station_upgrade(station_id):
		return false
	_selected_station_id = station_id
	_refresh()
	show()
	return true


func get_selected_station_id() -> String:
	return _selected_station_id


func _on_purchase_button_pressed() -> void:
	if _upgrade_system == null:
		return
	_upgrade_system.try_purchase_station_upgrade(_selected_station_id)
	_refresh()


func _on_money_changed(_new_balance: int) -> void:
	_refresh()


func _on_station_upgrade_purchased(
	station_id: String,
	_new_level: int
) -> void:
	if station_id == _selected_station_id:
		_refresh()


func _refresh() -> void:
	if _upgrade_system == null:
		return

	var level: int = _upgrade_system.get_station_upgrade_level(_selected_station_id)
	var station_name: String = _upgrade_system.get_station_display_name(
		_selected_station_id
	)
	var speed_multiplier: float = _upgrade_system.get_station_speed_multiplier(
		_selected_station_id
	)

	_title_label.text = "UPGRADE STASIUN"
	_name_label.text = station_name
	_balance_label.text = "Saldo: %s" % CurrencyFormatter.format_rupiah(
		GameState.get_money()
	)
	_current_duration_label.text = "Kecepatan saat ini: x%.2f" % speed_multiplier

	if _upgrade_system.is_station_max_level(_selected_station_id):
		_level_label.text = "Level %d (MAX)" % level
		_next_duration_label.text = "Kecepatan maksimum tercapai"
		_purchase_button.text = "MAX LEVEL"
		_purchase_button.disabled = true
		_status_label.text = "Upgrade stasiun selesai"
		return

	var next_level: int = level + 1
	var next_multiplier: float = _upgrade_system.production_data.get_speed_multiplier(
		next_level
	)
	_level_label.text = "Level %d → %d" % [level, next_level]
	_next_duration_label.text = "Setelah upgrade: x%.2f" % next_multiplier

	var cost: int = _upgrade_system.get_station_next_cost(_selected_station_id)
	_purchase_button.text = "Upgrade - %s" % CurrencyFormatter.format_rupiah(cost)
	var affordable: bool = _upgrade_system.can_purchase_station_upgrade(
		_selected_station_id
	)
	_purchase_button.disabled = not affordable
	if affordable:
		_status_label.text = "Upgrade hanya meningkatkan %s" % station_name
	elif _upgrade_system.is_station_max_level(_selected_station_id):
		_status_label.text = "Level maksimum tercapai"
	else:
		_status_label.text = "Saldo tidak mencukupi atau stasiun belum tersedia"
