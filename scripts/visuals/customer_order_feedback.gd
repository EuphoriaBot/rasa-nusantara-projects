
class_name CustomerOrderFeedback
extends Node2D

enum Feedback {
	NONE,
	WAITING,
	ORDER,
	SUCCESS
}

# Configuration
@export var success_duration: float = 0.9

# Visual colors
const BUBBLE_COLOR := Color("#FFF8E8")
const BORDER_COLOR := Color("#987B58")
const WAITING_COLOR := Color("#92775D")
const TEA_COLOR := Color("#B98544")
const STRAW_COLOR := Color("#C8553D")
const SUCCESS_COLOR := Color("#52765A")

# Runtime state
var _feedback: Feedback = Feedback.NONE
var _remaining_time: float = 0.0
var _product_icon: Texture2D


func _ready() -> void:
	z_index = 5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hide()
	set_process(false)


func _process(delta: float) -> void:
	_remaining_time -= delta

	if _remaining_time <= 0.0:
		set_feedback(Feedback.NONE)


# Public queries
func get_feedback() -> Feedback:
	return _feedback


func get_product_icon() -> Texture2D:
	return _product_icon


func set_product_icon(icon: Texture2D) -> void:
	_product_icon = icon
	queue_redraw()


# Feedback operations
func set_feedback(feedback: Feedback) -> void:
	_feedback = feedback
	_remaining_time = 0.0

	set_process(false)

	if feedback == Feedback.NONE:
		_product_icon = null
		hide()
	else:
		show()

	if feedback == Feedback.SUCCESS:
		_remaining_time = success_duration
		set_process(true)

	queue_redraw()


# Drawing
func _draw() -> void:
	if _feedback == Feedback.NONE:
		return

	_draw_bubble()

	match _feedback:
		Feedback.WAITING:
			if _product_icon != null:
				_draw_product_icon()
			else:
				_draw_waiting()

		Feedback.ORDER:
			if _product_icon != null:
				_draw_product_icon()
			else:
				_draw_iced_tea()

		Feedback.SUCCESS:
			_draw_success()


func _draw_bubble() -> void:
	var style := StyleBoxFlat.new()

	style.bg_color = BUBBLE_COLOR
	style.border_color = BORDER_COLOR

	style.set_border_width_all(2)
	style.set_corner_radius_all(6)

	# Bubble tail
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-8, 14),
			Vector2(0, 24),
			Vector2(8, 14)
		]),
		BORDER_COLOR
	)

	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-5, 13),
			Vector2(0, 20),
			Vector2(5, 13)
		]),
		BUBBLE_COLOR
	)

	# Bubble background
	draw_style_box(
		style,
		Rect2(-24, -18, 48, 34)
	)


func _draw_waiting() -> void:
	for i in range(3):
		draw_circle(
			Vector2(-10 + i * 10, -1),
			2.5,
			WAITING_COLOR
		)


func _draw_iced_tea() -> void:
	# Cup
	draw_colored_polygon(
		PackedVector2Array([
			Vector2(-9, -8),
			Vector2(9, -8),
			Vector2(6, 10),
			Vector2(-6, 10)
		]),
		TEA_COLOR
	)

	# Cup lid
	draw_rect(
		Rect2(-10, -10, 20, 3),
		Color("#EADBC0")
	)

	# Ice cubes
	draw_rect(
		Rect2(-5, -4, 4, 4),
		Color("#F1DFBB")
	)

	draw_rect(
		Rect2(1, 0, 4, 4),
		Color("#F1DFBB")
	)

	# Straw
	draw_polyline(
		PackedVector2Array([
			Vector2(2, -6),
			Vector2(6, -15),
			Vector2(11, -15)
		]),
		STRAW_COLOR,
		2.5
	)


func _draw_product_icon() -> void:
	if _product_icon == null:
		return

	draw_texture_rect(
		_product_icon,
		Rect2(-12, -13, 24, 24),
		false,
		Color.WHITE,
		false
	)


func _draw_success() -> void:
	draw_polyline(
		PackedVector2Array([
			Vector2(-11, 0),
			Vector2(-4, 7),
			Vector2(11, -8)
		]),
		SUCCESS_COLOR,
		4.0
	)
