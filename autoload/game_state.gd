extends Node

signal money_changed(new_balance: int)

const STARTING_MONEY: int = 0
const STARTING_LEVEL: int = 1

var _money: int = STARTING_MONEY
var _total_earnings: int = 0
var _warung_level: int = STARTING_LEVEL


func get_money() -> int: return _money


func get_total_earnings() -> int:return _total_earnings


func get_warung_level() -> int:return _warung_level

func add_money(amount: int) -> void:
	if amount <= 0:
		return

	_money += amount
	_total_earnings += amount

	money_changed.emit(_money)


func can_afford(amount: int) -> bool:
	return amount > 0 and _money >= amount


func spend_money(amount: int) -> bool:
	if not can_afford(amount):
		return false

	_money -= amount

	money_changed.emit(_money)

	return true
