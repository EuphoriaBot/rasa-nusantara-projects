
class_name FloatingIncomeText
extends Node2D

# Animation configuration
const DURATION: float = 1.2
const FLOAT_DISTANCE: float = 60.0
const FADE_DELAY: float = 0.25
const FONT_SIZE: int = 36

# Visual configuration
const TEXT_COLOR := Color("#D8F3AD")
const OUTLINE_COLOR := Color("#344B2E")

# Runtime state
var _played: bool = false
var _label: Label


func play(amount: int) -> bool:
	if _played or amount <= 0:
		return false

	if not is_inside_tree():
		return false

	_played = true
	z_index = 10

	_create_label(amount)
	_start_animation()

	return true


func get_display_text() -> String:
	if not is_instance_valid(_label):
		return ""

	return _label.text


# Label configuration
func _create_label(amount: int) -> void:
	_label = Label.new()
	_label.name = "IncomeLabel"

	_label.text = "+Rp" + _format_amount(amount)

	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_label.add_theme_font_size_override(
		"font_size",
		FONT_SIZE
	)

	_label.add_theme_color_override(
		"font_color",
		TEXT_COLOR
	)

	_label.add_theme_color_override(
		"font_outline_color",
		OUTLINE_COLOR
	)

	_label.add_theme_constant_override(
		"outline_size",
		6
	)

	add_child(_label)

	_label.reset_size()
	_label.position = -_label.size * 0.5


# Animation
func _start_animation() -> void:
	var tween: Tween = create_tween()

	tween.set_parallel(true)

	tween.tween_property(
		self,
		"position",
		position + Vector2(0.0, -FLOAT_DISTANCE),
		DURATION
	).set_trans(Tween.TRANS_QUAD).set_ease(
		Tween.EASE_OUT
	)

	tween.tween_property(
		self,
		"modulate:a",
		0.0,
		DURATION - FADE_DELAY
	).set_delay(FADE_DELAY)

	tween.finished.connect(queue_free)


# Indonesian number formatting
func _format_amount(amount: int) -> String:
	var digits: String = str(amount)
	var result: String = ""

	for i in range(digits.length()):
		if i > 0 and (digits.length() - i) % 3 == 0:
			result += "."

		result += digits.substr(i, 1)

	return result
