class_name FurnitureVisualInstance
extends Node2D

const OUTLINE_COLOR: Color = Color(0.20, 0.15, 0.11, 0.96)
const SHADOW_COLOR: Color = Color(0.08, 0.07, 0.06, 0.20)
const WOOD_COLOR: Color = Color(0.48, 0.29, 0.16, 1.0)
const WOOD_HIGHLIGHT: Color = Color(0.68, 0.46, 0.27, 1.0)
const SEAT_COLOR: Color = Color(0.57, 0.36, 0.21, 1.0)
const GREEN_COLOR: Color = Color(0.25, 0.48, 0.25, 1.0)
const GREEN_HIGHLIGHT: Color = Color(0.43, 0.66, 0.32, 1.0)
const POT_COLOR: Color = Color(0.62, 0.31, 0.20, 1.0)
const LAMP_COLOR: Color = Color(0.91, 0.70, 0.34, 1.0)

var _furniture_id: String = ""
var _category: String = ""
var _display_name: String = ""
var _base_footprint: Vector2i = Vector2i.ZERO
var _cell_size: Vector2i = Vector2i.ZERO
var _visual_mode: String = "uninitialized"
var _initialized: bool = false


func setup(
	furniture: FurnitureData,
	cell_size: Vector2i
) -> bool:
	if _initialized:
		return false
	if furniture == null or not furniture.is_valid():
		return false
	if cell_size.x <= 0 or cell_size.y <= 0:
		return false

	_furniture_id = furniture.furniture_id
	_category = furniture.category
	_display_name = furniture.display_name
	_base_footprint = furniture.footprint_cells
	_cell_size = cell_size

	if furniture.visual_scene != null:
		var visual_node: Node = furniture.visual_scene.instantiate()
		if visual_node is Node2D:
			visual_node.name = "FurnitureArt"
			add_child(visual_node)
			_visual_mode = "custom_scene"
		else:
			if is_instance_valid(visual_node):
				visual_node.free()
			_visual_mode = "placeholder"
	else:
		_visual_mode = "placeholder"

	_initialized = true
	queue_redraw()
	return true


func is_initialized() -> bool:
	return _initialized


func get_furniture_id() -> String:
	return _furniture_id


func get_display_name() -> String:
	return _display_name


func get_visual_mode() -> String:
	return _visual_mode


func get_base_footprint() -> Vector2i:
	return _base_footprint


func _draw() -> void:
	if not _initialized or _visual_mode != "placeholder":
		return

	var size: Vector2 = Vector2(
		float(_base_footprint.x * _cell_size.x),
		float(_base_footprint.y * _cell_size.y)
	)
	var bounds: Rect2 = Rect2(-size * 0.5, size)
	var inset: float = maxf(2.0, minf(size.x, size.y) * 0.09)
	var inner: Rect2 = bounds.grow(-inset)

	draw_rect(bounds.grow(-1.0), SHADOW_COLOR, true)

	match _category:
		"dining_table":
			_draw_table(inner)
		"chair":
			_draw_chair(inner)
		"decoration":
			_draw_plant(inner)
		"lighting":
			_draw_lamp(inner)
		_:
			draw_rect(inner, WOOD_COLOR, true)
			draw_rect(inner, OUTLINE_COLOR, false, 2.0)


func _draw_table(bounds: Rect2) -> void:
	draw_rect(bounds, WOOD_COLOR, true)
	draw_rect(bounds, OUTLINE_COLOR, false, 2.0)
	var highlight: Rect2 = bounds.grow(-3.0)
	if highlight.size.x > 2.0 and highlight.size.y > 2.0:
		draw_rect(highlight, WOOD_HIGHLIGHT, false, 1.5)
	var grain_y: float = bounds.position.y + bounds.size.y * 0.5
	draw_line(
		Vector2(bounds.position.x + 5.0, grain_y),
		Vector2(bounds.end.x - 5.0, grain_y),
		Color(0.34, 0.21, 0.13, 0.55),
		1.0
	)


func _draw_chair(bounds: Rect2) -> void:
	var back_size: Vector2 = Vector2(bounds.size.x * 0.76, bounds.size.y * 0.22)
	var back_rect: Rect2 = Rect2(
		Vector2(-back_size.x * 0.5, bounds.position.y + 1.0),
		back_size
	)
	var seat_rect: Rect2 = Rect2(
		Vector2(bounds.position.x + bounds.size.x * 0.18, bounds.position.y + bounds.size.y * 0.34),
		Vector2(bounds.size.x * 0.64, bounds.size.y * 0.58)
	)
	draw_rect(back_rect, WOOD_COLOR, true)
	draw_rect(back_rect, OUTLINE_COLOR, false, 2.0)
	draw_rect(seat_rect, SEAT_COLOR, true)
	draw_rect(seat_rect, OUTLINE_COLOR, false, 2.0)


func _draw_plant(bounds: Rect2) -> void:
	var radius: float = maxf(3.0, minf(bounds.size.x, bounds.size.y) * 0.27)
	var center: Vector2 = Vector2.ZERO
	draw_circle(center + Vector2(1.5, 2.0), radius + 2.0, SHADOW_COLOR)
	draw_circle(center, radius, GREEN_COLOR)
	draw_circle(center + Vector2(-radius * 0.28, -radius * 0.24), radius * 0.62, GREEN_HIGHLIGHT)
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-radius * 0.22, radius * 0.22),
			Vector2(-radius * 0.42, radius * 1.05),
			Vector2(radius * 0.42, radius * 1.05),
			Vector2(radius * 0.22, radius * 0.22)
		]),
		POT_COLOR
	)
	draw_arc(center, radius, 0.0, TAU, 24, OUTLINE_COLOR, 1.5)


func _draw_lamp(bounds: Rect2) -> void:
	var radius: float = maxf(3.0, minf(bounds.size.x, bounds.size.y) * 0.28)
	draw_circle(Vector2(1.5, 2.0), radius + 2.0, SHADOW_COLOR)
	draw_circle(Vector2.ZERO, radius, LAMP_COLOR)
	draw_circle(Vector2.ZERO, radius * 0.55, Color(1.0, 0.88, 0.60, 1.0))
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, OUTLINE_COLOR, 1.5)
