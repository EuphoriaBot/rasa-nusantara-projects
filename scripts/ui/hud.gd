
extends Control

const SalesSystem = preload("res://scripts/systems/sales_system.gd")
const CurrencyFormatter = preload("res://scripts/utils/currency_formatter.gd")

@export var customer_system: CustomerSystem

@onready var _money_label: Label = $MarginContainer/VBoxContainer/TopBar/MoneyLabel
@onready var _customer_label: Label = $MarginContainer/VBoxContainer/TopBar/CustomerLabel
@onready var _sell_button: Button = $MarginContainer/VBoxContainer/SellButton

func _ready() -> void:
	GameState.money_changed.connect(_on_money_changed)
	_sell_button.pressed.connect(_on_sell_button_pressed)

	_update_money_display(GameState.get_money())
	_update_sell_button()

	if customer_system == null:
		push_error("CustomerSystem is not assigned to HUD.")
		_sell_button.disabled = true
		return

	customer_system.customer_count_changed.connect(
		_on_customer_count_changed
	)

	_on_customer_count_changed(
		customer_system.get_waiting_customers(),
		customer_system.get_capacity()
	)


func _on_sell_button_pressed() -> void:
	customer_system.try_serve_customer()


func _on_money_changed(new_balance: int) -> void:
	_update_money_display(new_balance)


func _on_customer_count_changed(waiting: int, capacity: int) -> void:
	_customer_label.text = "Pelanggan: %d / %d" % [
		waiting,
		capacity
	]

	_sell_button.disabled = waiting == 0


func _update_money_display(balance: int) -> void:
	_money_label.text = CurrencyFormatter.format_rupiah(balance)


func _update_sell_button() -> void:
	var price: String = CurrencyFormatter.format_rupiah(
		SalesSystem.ICED_TEA_PRICE
	)

	_sell_button.text = "Jual Es Teh (+%s)" % price
