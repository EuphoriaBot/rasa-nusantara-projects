
extends Control

const SalesSystem = preload("res://scripts/systems/sales_system.gd")
const CurrencyFormatter = preload("res://scripts/utils/currency_formatter.gd")

@onready var _money_label: Label = $MarginContainer/VBoxContainer/MoneyLabel
@onready var _sell_button: Button = $MarginContainer/VBoxContainer/SellButton


func _ready() -> void:
	GameState.money_changed.connect(_on_money_changed)
	_sell_button.pressed.connect(_on_sell_button_pressed)

	_update_money_display(GameState.get_money())
	_update_sell_button()


func _on_sell_button_pressed() -> void:
	SalesSystem.sell_iced_tea()


func _on_money_changed(new_balance: int) -> void:
	_update_money_display(new_balance)


func _update_money_display(balance: int) -> void:
	_money_label.text = CurrencyFormatter.format_rupiah(balance)


func _update_sell_button() -> void:
	var price: String = CurrencyFormatter.format_rupiah(
		SalesSystem.ICED_TEA_PRICE
	)

	_sell_button.text = "Jual Es Teh (+%s)" % price
