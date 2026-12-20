extends Node

const FURNITURE_CATALOG: FurnitureCatalog = preload(
	"res://data/furniture/furniture_catalog.tres"
)

const EXPECTED_TEXTURE_SIZES: Dictionary = {
	"wooden_dining_table": Vector2i(64, 64),
	"small_dining_table": Vector2i(64, 32),
	"wooden_chair": Vector2i(32, 32),
	"potted_plant": Vector2i(32, 32),
	"floor_lamp": Vector2i(32, 32)
}

var _passed: int = 0


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	assert(FURNITURE_CATALOG.is_valid())
	assert(FURNITURE_CATALOG.get_furniture_count() == EXPECTED_TEXTURE_SIZES.size())
	_pass("Furniture catalog remains valid with five final visual assets")

	for furniture_id_variant in EXPECTED_TEXTURE_SIZES.keys():
		var furniture_id: String = str(furniture_id_variant)
		var furniture: FurnitureData = FURNITURE_CATALOG.get_furniture(furniture_id)
		assert(furniture != null)
		assert(furniture.visual_scene != null)

		var scene_root: Node = furniture.visual_scene.instantiate()
		assert(scene_root is Node2D)
		var art: Sprite2D = scene_root.get_node_or_null("Art") as Sprite2D
		assert(art != null)
		assert(art.texture != null)

		var expected_size: Vector2i = EXPECTED_TEXTURE_SIZES[furniture_id]
		assert(art.texture.get_width() == expected_size.x)
		assert(art.texture.get_height() == expected_size.y)
		assert(art.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST)

		var visual_instance := FurnitureVisualInstance.new()
		add_child(visual_instance)
		assert(visual_instance.setup(furniture, Vector2i(32, 32)))
		assert(visual_instance.get_visual_mode() == "custom_scene")
		assert(visual_instance.get_node_or_null("FurnitureArt/Art") is Sprite2D)
		visual_instance.queue_free()
		scene_root.free()
		_pass("Final visual loads with correct footprint-sized nearest-filtered pixel art: %s" % furniture_id)

	# Explicitly verify that a missing final scene still uses the safe placeholder path.
	var fallback_furniture: FurnitureData = FURNITURE_CATALOG.get_furniture("potted_plant")
	fallback_furniture.visual_scene = null
	var fallback_instance := FurnitureVisualInstance.new()
	add_child(fallback_instance)
	assert(fallback_instance.setup(fallback_furniture, Vector2i(32, 32)))
	assert(fallback_instance.get_visual_mode() == "placeholder")
	fallback_instance.queue_free()
	_pass("Safe category placeholder remains available when a visual scene is not assigned")

	print("[SUCCESS] All FurnitureVisualAssetLibrary tests passed! (%d checks)" % _passed)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)
