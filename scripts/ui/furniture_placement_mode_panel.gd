class_name FurniturePlacementModePanel
extends Control

const COLOR_WOOD: Color = Color("#493023")
const COLOR_WOOD_LIGHT: Color = Color("#65432D")
const COLOR_GOLD: Color = Color("#D6B477")
const COLOR_PAPER: Color = Color("#F1E2BF")
const COLOR_MUTED: Color = Color("#927654")
const COLOR_GREEN: Color = Color("#667B4D")
const COLOR_RED: Color = Color("#A54D3C")

var _controller: FurnitureGameplayController
var _configured: bool = false
var _feedback_text: String = ""
var _last_preview_signature: String = ""

var _panel: PanelContainer
var _mode_label: Label
var _furniture_label: Label
var _remaining_label: Label
var _status_label: Label
var _rotation_label: Label
var _rotate_left_button: Button
var _rotate_right_button: Button
var _confirm_button: Button
var _cancel_button: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_interface()
	visible = false
	set_process(false)
	get_viewport().size_changed.connect(_layout_panel)
	_layout_panel()


func configure(controller: FurnitureGameplayController) -> bool:
	if _configured:
		return false
	if controller == null or not controller.is_initialized():
		return false
	if (
		not controller.has_signal("placement_mode_changed")
		or not controller.has_signal("placement_committed")
		or not controller.has_signal("placement_failed")
		or not controller.has_method("get_interaction_state")
		or not controller.has_method("confirm_placement")
		or not controller.has_method("set_preview_tracking_enabled")
		or not controller.has_method("rotate_selected")
		or not controller.has_method("cancel_placement")
		or not controller.has_method("get_furniture_details")
	):
		return false

	_controller = controller
	_controller.placement_mode_changed.connect(_on_placement_mode_changed)
	_controller.placement_committed.connect(_on_placement_committed)
	_controller.placement_failed.connect(_on_placement_failed)
	_configured = true

	var state: Dictionary = _controller.get_interaction_state()
	_on_placement_mode_changed(
		bool(state.get("is_active", false)),
		str(state.get("furniture_id", ""))
	)
	return true


func is_configured() -> bool:
	return (
		_configured
		and is_instance_valid(_controller)
		and _controller.is_initialized()
	)


func is_placement_mode_visible() -> bool:
	return visible


func get_status_message() -> String:
	return _status_label.text if is_instance_valid(_status_label) else ""


func get_selected_title() -> String:
	return _furniture_label.text if is_instance_valid(_furniture_label) else ""


func get_rotation_display() -> String:
	return _rotation_label.text if is_instance_valid(_rotation_label) else ""


func is_confirm_enabled() -> bool:
	return (
		is_instance_valid(_confirm_button)
		and not _confirm_button.disabled
	)


func is_rotate_enabled() -> bool:
	return (
		is_instance_valid(_rotate_left_button)
		and is_instance_valid(_rotate_right_button)
		and not _rotate_left_button.disabled
		and not _rotate_right_button.disabled
	)


func refresh_state() -> void:
	if not is_configured() or not visible:
		return

	var interaction_state: Dictionary = _controller.get_interaction_state()
	var is_active: bool = bool(interaction_state.get("is_active", false))
	if not is_active:
		_set_panel_visible(false)
		return

	var furniture_id: String = str(interaction_state.get("furniture_id", ""))
	var details: Dictionary = _controller.get_furniture_details(furniture_id)
	var preview: Dictionary = interaction_state.get("preview", {})
	var input_enabled: bool = bool(interaction_state.get("input_enabled", false))

	var display_name: String = str(details.get("display_name", furniture_id))
	var available_count: int = int(details.get("available_count", 0))
	var next_rotation_degrees: int = int(interaction_state.get("rotation_degrees", 0))
	var can_rotate: bool = bool(details.get("can_rotate", false))
	var footprint: Vector2i = preview.get("footprint_cells", Vector2i.ZERO)
	var top_left_cell: Vector2i = preview.get(
		"top_left_cell",
		Vector2i(-1, -1)
	)
	var is_valid: bool = bool(preview.get("is_valid", false))
	var reason: String = str(preview.get("reason", ""))
	var preview_signature: String = "%s|%d|%d|%d|%d|%d|%s|%s" % [
		furniture_id,
		next_rotation_degrees,
		top_left_cell.x,
		top_left_cell.y,
		footprint.x,
		footprint.y,
		str(is_valid),
		str(input_enabled)
	]
	if preview_signature != _last_preview_signature:
		_feedback_text = ""
		_last_preview_signature = preview_signature

	_furniture_label.text = display_name
	_remaining_label.text = "STOK: %d" % available_count
	_rotation_label.text = "ROTASI %d°" % next_rotation_degrees

	if not input_enabled:
		_status_label.text = "Kontrol penataan dijeda karena panel lain sedang terbuka."
		_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	elif not _feedback_text.is_empty():
		_status_label.text = _feedback_text
		_status_label.add_theme_color_override("font_color", COLOR_RED)
	elif not is_valid and reason != "preview_position_not_set":
		_status_label.text = "POSISI TIDAK VALID  ·  " + _format_reason(reason)
		_status_label.add_theme_color_override("font_color", COLOR_RED)
	elif top_left_cell.x < 0 or top_left_cell.y < 0:
		_status_label.text = "Arahkan kursor atau sentuh area restoran untuk memilih posisi."
		_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	else:
		_status_label.text = (
			"POSISI VALID  ·  GRID %d, %d  ·  UKURAN %d × %d PETAK"
			% [
				top_left_cell.x + 1,
				top_left_cell.y + 1,
				footprint.x,
				footprint.y
			]
		)
		_status_label.add_theme_color_override("font_color", COLOR_GREEN)

	_rotate_left_button.disabled = not input_enabled or not can_rotate
	_rotate_right_button.disabled = not input_enabled or not can_rotate
	_confirm_button.disabled = (
		not input_enabled
		or not is_valid
		or top_left_cell.x < 0
		or top_left_cell.y < 0
	)
	_cancel_button.disabled = false


func _build_interface() -> void:
	_panel = PanelContainer.new()
	_panel.name = "PlacementToolbar"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_panel.mouse_entered.connect(_on_toolbar_mouse_entered)
	_panel.mouse_exited.connect(_on_toolbar_mouse_exited)
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	margin.add_child(content)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	content.add_child(header)

	_mode_label = _make_label("MODE PENATAAN", 12, COLOR_GOLD, true)
	_mode_label.custom_minimum_size = Vector2(132, 0)
	header.add_child(_mode_label)

	_furniture_label = _make_label("Pilih furnitur", 16, COLOR_PAPER, true)
	_furniture_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_furniture_label)

	_remaining_label = _make_label("STOK: 0", 11, COLOR_GOLD, true)
	_remaining_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_remaining_label)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	content.add_child(action_row)

	var status_column := VBoxContainer.new()
	status_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_column.add_theme_constant_override("separation", 2)
	action_row.add_child(status_column)

	_status_label = _make_label(
		"Arahkan kursor atau sentuh area restoran untuk memilih posisi.",
		11,
		COLOR_PAPER,
		true
	)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_column.add_child(_status_label)

	_rotation_label = _make_label("ROTASI 0°  ·  R/Q", 10, COLOR_GOLD)
	status_column.add_child(_rotation_label)

	_rotate_left_button = _make_button("PUTAR -90°", 104, COLOR_WOOD_LIGHT)
	_rotate_left_button.name = "RotateLeftButton"
	_rotate_left_button.pressed.connect(_on_rotate_left_pressed)
	action_row.add_child(_rotate_left_button)

	_rotate_right_button = _make_button("PUTAR +90°", 104, COLOR_WOOD_LIGHT)
	_rotate_right_button.name = "RotateRightButton"
	_rotate_right_button.pressed.connect(_on_rotate_right_pressed)
	action_row.add_child(_rotate_right_button)

	_confirm_button = _make_button("PASANG", 118, COLOR_GREEN)
	_confirm_button.name = "ConfirmPlacementButton"
	_confirm_button.pressed.connect(_on_confirm_pressed)
	action_row.add_child(_confirm_button)

	_cancel_button = _make_button("BATAL", 94, COLOR_RED)
	_cancel_button.name = "CancelPlacementButton"
	_cancel_button.pressed.connect(_on_cancel_pressed)
	action_row.add_child(_cancel_button)


func _layout_panel() -> void:
	if not is_instance_valid(_panel):
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	var panel_width: float = maxf(320.0, viewport_size.x * 0.94)
	panel_width = minf(panel_width, maxf(320.0, viewport_size.x - 20.0))
	var panel_height: float = 126.0
	_panel.size = Vector2(panel_width, panel_height)
	_panel.position = Vector2(
		(viewport_size.x - panel_width) * 0.5,
		maxf(8.0, viewport_size.y - panel_height - 18.0)
	)


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_WOOD
	style.border_color = COLOR_GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.content_margin_left = 2
	style.content_margin_top = 2
	style.content_margin_right = 2
	style.content_margin_bottom = 2
	return style


func _make_label(
	text_value: String,
	font_size: int,
	color: Color,
	bold: bool = false
) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold:
		label.add_theme_font_size_override("font_size", font_size)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(
	text_value: String,
	minimum_width: float,
	background_color: Color
) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(minimum_width, 42)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_color", COLOR_PAPER)
	button.add_theme_color_override("font_hover_color", COLOR_PAPER)
	button.add_theme_color_override("font_pressed_color", COLOR_PAPER)
	button.add_theme_stylebox_override(
		"normal",
		_make_button_style(background_color, COLOR_GOLD)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_button_style(background_color.lightened(0.12), COLOR_GOLD)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_button_style(background_color.darkened(0.12), COLOR_GOLD)
	)
	button.add_theme_stylebox_override(
		"disabled",
		_make_button_style(COLOR_WOOD_LIGHT.darkened(0.3), COLOR_MUTED)
	)
	button.mouse_entered.connect(_on_toolbar_mouse_entered)
	button.mouse_exited.connect(_on_toolbar_mouse_exited)
	return button


func _make_button_style(background_color: Color, border_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style


func _set_panel_visible(value: bool) -> void:
	visible = value
	set_process(value)
	if value:
		refresh_state()


func _on_placement_mode_changed(is_active: bool, _furniture_id: String) -> void:
	_feedback_text = ""
	_last_preview_signature = ""
	_set_panel_visible(is_active)


func _on_placement_committed(
	_placement_id: String,
	_furniture_id: String,
	_remaining_owned_count: int
) -> void:
	_feedback_text = "Furnitur berhasil dipasang."
	refresh_state()


func _on_placement_failed(_furniture_id: String, reason: String) -> void:
	_feedback_text = _format_reason(reason)
	refresh_state()


func _on_toolbar_mouse_entered() -> void:
	if is_configured():
		_controller.set_preview_tracking_enabled(false)


func _on_toolbar_mouse_exited() -> void:
	if is_configured():
		_controller.set_preview_tracking_enabled(true)


func _on_rotate_left_pressed() -> void:
	if not is_configured():
		return
	if not _controller.rotate_selected(false):
		_feedback_text = _format_reason(_controller.get_last_action_error())
	refresh_state()


func _on_rotate_right_pressed() -> void:
	if not is_configured():
		return
	if not _controller.rotate_selected(true):
		_feedback_text = _format_reason(_controller.get_last_action_error())
	refresh_state()


func _on_confirm_pressed() -> void:
	if not is_configured():
		return
	var placement_id: String = _controller.confirm_placement()
	if placement_id.is_empty():
		_feedback_text = _format_reason(_controller.get_last_action_error())
	else:
		_feedback_text = "Furnitur berhasil dipasang."
	refresh_state()


func _on_cancel_pressed() -> void:
	if not is_configured():
		return
	_controller.cancel_placement()
	_feedback_text = ""
	refresh_state()


func _format_reason(reason: String) -> String:
	match reason:
		"footprint_outside_layout":
			return "Furnitur berada di luar batas restoran."
		"footprint_not_in_buildable_area":
			return "Area ini belum bisa dibangun."
		"footprint_overlaps_reserved_area":
			return "Area ini digunakan fasilitas atau antrean."
		"footprint_overlaps_existing_furniture":
			return "Bertabrakan dengan furnitur lain."
		"no_unplaced_owned_copy":
			return "Tidak ada stok furnitur yang tersedia."
		"invalid_furniture_rotation":
			return "Furnitur ini tidak dapat diputar."
		"furniture_placement_input_blocked":
			return "Kontrol penataan sedang dinonaktifkan."
		"preview_position_not_set":
			return "Arahkan kursor atau sentuh area restoran."
		"placement_preview_invalid":
			return "Pilih area penempatan yang valid."
		"":
			return "Tindakan tidak dapat dilakukan."
		_:
			return reason.replace("_", " ").capitalize()
