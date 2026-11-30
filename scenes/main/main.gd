
extends Node

@onready var _food_cart: FoodCart = $World/CartSpawn/FoodCart
@onready var _cooking_system: CookingSystem = $CookingSystem


func _ready() -> void:
	get_viewport().physics_object_picking = true

	_food_cart.interaction_requested.connect(
		_on_food_cart_interaction_requested
	)

	_cooking_system.progress_changed.connect(
		_food_cart.set_cooking_progress
	)

	_cooking_system.cooking_state_changed.connect(
		_food_cart.set_cooking_active
	)


func _on_food_cart_interaction_requested() -> void:
	if _cooking_system.is_cooking():
		_cooking_system.accelerate_cooking()
	else:
		_cooking_system.try_start_cooking()
