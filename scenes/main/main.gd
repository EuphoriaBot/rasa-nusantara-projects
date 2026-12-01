
extends Node

# Gameplay dependencies
@onready var _food_cart: FoodCart = $World/CartSpawn/FoodCart
@onready var _cooking_system: CookingSystem = $CookingSystem
@onready var _upgrade_system: UpgradeSystem = $UpgradeSystem

# UI dependencies
@onready var _upgrade_panel: UpgradePanel = $UI/UpgradePanel


func _ready() -> void:
	get_viewport().physics_object_picking = true

	# Initialize upgrade panel
	_upgrade_panel.setup(_upgrade_system)

	# Food cart interactions
	_food_cart.interaction_requested.connect(
		_on_food_cart_interaction_requested
	)

	_food_cart.upgrade_requested.connect(
		_on_upgrade_requested
	)

	# Cooking signals
	_cooking_system.progress_changed.connect(
		_food_cart.set_cooking_progress
	)

	_cooking_system.cooking_state_changed.connect(
		_food_cart.set_cooking_active
	)

	# Upgrade signals
	_upgrade_system.upgrade_purchased.connect(
		_food_cart.set_production_level
	)

	# Initialize production level
	_food_cart.set_production_level(
		_upgrade_system.get_production_level()
	)


func _on_food_cart_interaction_requested() -> void:
	if _cooking_system.is_cooking():
		_cooking_system.accelerate_cooking()
	else:
		_cooking_system.try_start_cooking()


func _on_upgrade_requested() -> void:
	if _upgrade_panel.visible:
		_upgrade_panel.hide()
	else:
		_upgrade_panel.show_panel()
