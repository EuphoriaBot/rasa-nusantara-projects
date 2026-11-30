
extends Node

@onready var _food_cart: FoodCart = $World/CartSpawn/FoodCart
@onready var _customer_system: CustomerSystem = $CustomerSystem


func _ready() -> void:
	get_viewport().physics_object_picking = true

	_food_cart.interaction_requested.connect(
		_on_food_cart_interaction_requested
	)


func _on_food_cart_interaction_requested() -> void:
	_customer_system.try_serve_customer()
