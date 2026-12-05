
extends Node2D

const CUSTOMER_NPC_SCENE = preload(
	"res://scenes/customers/customer_npc.tscn"
)


func _ready() -> void:
	var used_colors: Array[Color] = []

	for i in range(5):
		var customer: CustomerNPC = (
			CUSTOMER_NPC_SCENE.instantiate()
			as CustomerNPC
		)

		assert(customer != null)

		customer.position = Vector2(
			320.0 + i * 160.0,
			390.0
		)

		customer.initialize(i + 1)

		add_child(customer)

		assert(customer.get_customer_id() == i + 1)

		assert(
			customer.get_state()
			== CustomerNPC.State.SPAWNING
		)

		var shirt: Polygon2D = (
			customer.get_node("Visual/Shirt")
			as Polygon2D
		)

		assert(not used_colors.has(shirt.color))

		used_colors.append(shirt.color)

		print("[PASS] Customer NPC %d initialized" % (i + 1))

	assert(get_child_count() == 5)

	print("[PASS] Multiple customer instances")
	print("[PASS] Unique shirt color variations")
	print("[SUCCESS] All CustomerNPC tests passed!")
