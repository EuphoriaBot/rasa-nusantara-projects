
class_name UpgradePanel
extends PanelContainer

const CurrencyFormatter = preload(
	"res://scripts/utils/currency_formatter.gd"
)

var _upgrade_system: UpgradeSystem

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
	_purchase_button.pressed.connect(
		_on_purchase_button_pressed
	)


func setup(upgrade_system: UpgradeSystem) -> void:
	_upgrade_system = upgrade_system

	GameState.money_changed.connect(
		_on_money_changed
	)

	_upgrade_system.upgrade_purchased.connect(
		_on_upgrade_purchased
	)

	_refresh()


func show_panel() -> void:
	if _upgrade_system == null:
		return

	_refresh()
	show()


func _on_purchase_button_pressed() -> void:
	if _upgrade_system == null:
		return

	_upgrade_system.try_purchase_production_upgrade()

	_refresh()


func _on_money_changed(_new_balance: int) -> void:
	_refresh()


func _on_upgrade_purchased(_new_level: int) -> void:
	_refresh()


func _refresh() -> void:
	if _upgrade_system == null:
		return

	var level: int = _upgrade_system.get_production_level()

	_name_label.text = _upgrade_system.get_upgrade_name()

	_balance_label.text = "Saldo: %s" % (
		CurrencyFormatter.format_rupiah(
			GameState.get_money()
		)
	)

	_current_duration_label.text = "Durasi saat ini: %.2f detik" % (
		_upgrade_system.get_current_duration()
	)

	if _upgrade_system.is_max_level():
		_level_label.text = "Level %d (MAX)" % level
		_next_duration_label.text = "Level maksimum tercapai"
		_purchase_button.text = "MAX LEVEL"
		_purchase_button.disabled = true
		_status_label.text = "Upgrade selesai"
		return

	_level_label.text = "Level %d → %d" % [
		level,
		level + 1
	]

	_next_duration_label.text = "Durasi berikutnya: %.2f detik" % (
		_upgrade_system.get_next_duration()
	)

	var cost: int = _upgrade_system.get_next_cost()

	_purchase_button.text = "Upgrade - %s" % (
		CurrencyFormatter.format_rupiah(cost)
	)

	var affordable: bool = _upgrade_system.can_purchase()

	_purchase_button.disabled = not affordable

	if affordable:
		_status_label.text = "Upgrade tersedia"
	else:
		_status_label.text = "Saldo tidak mencukupi"
