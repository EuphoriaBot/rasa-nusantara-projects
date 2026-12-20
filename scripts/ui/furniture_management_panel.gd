class_name FurnitureManagementPanel
extends Control

signal action_succeeded(action: String, placement_id: String)
signal action_failed(action: String, placement_id: String, reason: String)
signal move_mode_changed(is_active: bool)

const CurrencyFormatter = preload(
	"res://scripts/utils/currency_formatter.gd"
)

const COLOR_WOOD: Color = Color("#493023")
const COLOR_WOOD_LIGHT: Color = Color("#65432D")
const COLOR_GOLD: Color = Color("#D6B477")
const COLOR_PAPER: Color = Color("#F1E2BF")
const COLOR_PAPER_DARK: Color = Color("#E4D0A5")
const COLOR_MUTED: Color = Color("#927654")
const COLOR_GREEN: Color = Color("#667B4D")
const COLOR_RED: Color = Color("#A54D3C")

var _controller: FurnitureGameplayController
var _move_interaction: FurnitureMoveInteraction
var _configured: bool = false
var _move_mode_active: bool = false
var _selected_placement_id: String = ""
var _pending_action: String = ""
var _pending_placement_id: String = ""
var _rows: Array[Dictionary] = []

var _window: PanelContainer
var _header_title: Label
var _header_count: Label
var _rows_container: VBoxContainer
var _empty_label: Label
var _detail_icon: TextureRect
var _detail_placeholder: Label
var _detail_title: Label
var _detail_category: Label
var _detail_position: Label
var _detail_rotation: Label
var _detail_footprint: Label
var _detail_status: Label
var _detail_owned: Label
var _detail_resale: Label
var _feedback_label: Label
var _move_button: Button
var _remove_button: Button
var _sell_button: Button

var _confirmation_backdrop: ColorRect
var _confirmation_panel: PanelContainer
var _confirmation_title: Label
var _confirmation_message: Label
var _confirmation_feedback: Label
var _confirmation_cancel_button: Button
var _confirmation_accept_button: Button

var _move_toolbar: Panel
var _move_toolbar_title: Label
var _move_toolbar_status: Label
var _move_toolbar_rotate_ccw: Button
var _move_toolbar_rotate_cw: Button
var _move_toolbar_confirm: Button
var _move_toolbar_cancel: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_interface()
	_window.visible = false
	_move_toolbar.visible = false
	_confirmation_backdrop.visible = false
	visible = false
	set_process(false)
	get_viewport().size_changed.connect(_layout_interface)
	_layout_interface()
	# The first CanvasLayer layout pass can happen after _ready. Apply the
	# calculated bounds again once the Control tree has completed that pass.
	call_deferred("_layout_interface")


func configure(
	controller: FurnitureGameplayController,
	move_interaction: FurnitureMoveInteraction
) -> bool:
	if _configured:
		return false
	if controller == null or move_interaction == null:
		return false
	if not controller.is_initialized() or not move_interaction.is_initialized():
		return false
	if (
		not controller.has_method("get_placed_furniture_rows")
		or not controller.has_method("get_placement_details")
		or not controller.has_method("get_sale_preview")
		or not controller.has_method("remove_placement")
		or not controller.has_method("sell_placement")
	):
		return false

	_controller = controller
	_move_interaction = move_interaction
	if not _move_interaction.set_tracking_exclusion_control(_move_toolbar):
		_controller = null
		_move_interaction = null
		return false
	_controller.furniture_moved.connect(_on_furniture_moved)
	_controller.furniture_removed.connect(_on_furniture_removed)
	_controller.sale_completed.connect(_on_sale_completed)
	_controller.sale_rejected.connect(_on_sale_rejected)
	_move_interaction.preview_changed.connect(_on_move_preview_changed)
	_move_interaction.move_completed.connect(_on_move_completed)
	_move_interaction.move_cancelled.connect(_on_move_cancelled)
	_move_interaction.move_failed.connect(_on_move_failed)
	_configured = true
	_refresh_list()
	_refresh_detail()
	return true


func is_configured() -> bool:
	return (
		_configured
		and is_instance_valid(_controller)
		and _controller.is_initialized()
		and is_instance_valid(_move_interaction)
		and _move_interaction.is_initialized()
	)


func is_move_mode_active() -> bool:
	return _move_mode_active


func blocks_placement_input() -> bool:
	return visible and not _move_mode_active


func get_selected_placement_id() -> String:
	return _selected_placement_id


func get_row_count() -> int:
	return _rows.size()


func get_move_status_message() -> String:
	return _move_toolbar_status.text if is_instance_valid(_move_toolbar_status) else ""


func open_panel() -> void:
	if not is_configured():
		return
	if _move_interaction.is_active():
		_move_interaction.cancel_move()
	_move_mode_active = false
	set_process(false)
	_move_toolbar.visible = false
	_confirmation_backdrop.visible = false
	_window.visible = true
	visible = true
	_refresh_list()
	_refresh_detail()
	_layout_interface()
	call_deferred("_layout_interface")


func close_panel() -> void:
	if _move_mode_active and is_instance_valid(_move_interaction):
		_move_interaction.cancel_move()
	_move_mode_active = false
	_pending_action = ""
	_pending_placement_id = ""
	set_process(false)
	_confirmation_backdrop.visible = false
	_move_toolbar.visible = false
	_window.visible = false
	visible = false


func refresh() -> void:
	if not is_configured() or not visible or _move_mode_active:
		return
	_refresh_list()
	_refresh_detail()


func select_placement(placement_id: String) -> bool:
	if not is_configured():
		return false
	if _controller.get_placement_details(placement_id).is_empty():
		return false
	_selected_placement_id = placement_id
	_refresh_list()
	_refresh_detail()
	return true


func begin_move_selected() -> bool:
	if not is_configured() or _selected_placement_id.is_empty():
		return false
	if not _move_interaction.begin_move(_selected_placement_id):
		_set_feedback(_format_reason("furniture_move_rejected"), COLOR_RED)
		return false

	_move_mode_active = true
	set_process(true)
	move_mode_changed.emit(true)
	_confirmation_backdrop.visible = false
	_window.visible = false
	_move_toolbar.visible = true
	_move_toolbar_title.text = "PINDAHKAN PERABOT"
	_move_toolbar_status.text = "Arahkan kursor atau sentuh area restoran."
	_move_interaction.set_tracking_enabled(true)
	_on_move_preview_changed(_move_interaction.get_state())
	_layout_interface()
	# Re-apply after the first visible layout pass. This prevents the toolbar
	# from inheriting a transient full-window minimum size on first activation.
	call_deferred("_layout_interface")
	return true


func cancel_move_mode() -> void:
	if _move_interaction != null and _move_interaction.is_active():
		_move_interaction.cancel_move()


func _build_interface() -> void:
	_window = PanelContainer.new()
	_window.name = "FurnitureManagementWindow"
	_window.mouse_filter = Control.MOUSE_FILTER_STOP
	_window.clip_contents = true
	_window.custom_minimum_size = Vector2.ZERO
	_window.add_theme_stylebox_override("panel", _make_panel_style(COLOR_WOOD, COLOR_GOLD, 2))
	add_child(_window)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	_window.add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_theme_constant_override("separation", 8)
	margin.add_child(root_box)

	var header := HBoxContainer.new()
	root_box.add_child(header)

	_header_title = _make_label("ATUR PERABOT RESTORAN", 17, COLOR_GOLD, true)
	_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_header_title)

	_header_count = _make_label("0 TERPASANG", 10, COLOR_PAPER, true)
	header.add_child(_header_count)

	var separator := HSeparator.new()
	separator.add_theme_color_override("separator", COLOR_GOLD)
	root_box.add_child(separator)

	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_child(content)

	var list_panel := PanelContainer.new()
	list_panel.custom_minimum_size = Vector2(0, 0)
	list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 1))
	content.add_child(list_panel)

	var list_margin := MarginContainer.new()
	list_margin.add_theme_constant_override("margin_left", 8)
	list_margin.add_theme_constant_override("margin_top", 8)
	list_margin.add_theme_constant_override("margin_right", 8)
	list_margin.add_theme_constant_override("margin_bottom", 8)
	list_panel.add_child(list_margin)

	var list_box := VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 6)
	list_margin.add_child(list_box)

	list_box.add_child(_make_label("DAFTAR FURNITUR TERPASANG", 10, COLOR_WOOD, true))

	var scroll := ScrollContainer.new()
	scroll.name = "FurniturePlacementScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_box.add_child(scroll)

	_rows_container = VBoxContainer.new()
	_rows_container.name = "FurniturePlacementRows"
	_rows_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_container.add_theme_constant_override("separation", 5)
	scroll.add_child(_rows_container)

	_empty_label = _make_label(
		"Belum ada furnitur yang dipasang. Beli dan pasang perabot dari toko furnitur.",
		11,
		COLOR_MUTED
	)
	_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list_box.add_child(_empty_label)

	var detail_panel := PanelContainer.new()
	detail_panel.name = "FurnitureDetailPanel"
	detail_panel.custom_minimum_size = Vector2(220, 0)
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", _make_panel_style(Color("#F6E9C9"), COLOR_WOOD_LIGHT, 1))
	content.add_child(detail_panel)

	var detail_margin := MarginContainer.new()
	detail_margin.add_theme_constant_override("margin_left", 12)
	detail_margin.add_theme_constant_override("margin_top", 10)
	detail_margin.add_theme_constant_override("margin_right", 12)
	detail_margin.add_theme_constant_override("margin_bottom", 10)
	detail_panel.add_child(detail_margin)

	var detail_scroll := ScrollContainer.new()
	detail_scroll.name = "FurnitureDetailScroll"
	detail_scroll.custom_minimum_size = Vector2.ZERO
	detail_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	detail_margin.add_child(detail_scroll)

	var detail_box := VBoxContainer.new()
	detail_box.name = "FurnitureDetailContent"
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.size_flags_vertical = Control.SIZE_FILL
	detail_box.add_theme_constant_override("separation", 6)
	detail_scroll.add_child(detail_box)

	_detail_icon = TextureRect.new()
	_detail_icon.name = "SelectedFurnitureIcon"
	_detail_icon.custom_minimum_size = Vector2(104, 104)
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_detail_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	detail_box.add_child(_detail_icon)

	_detail_placeholder = _make_label("PILIH PERABOT", 13, COLOR_WOOD, true)
	_detail_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_placeholder.custom_minimum_size = Vector2(0, 90)
	detail_box.add_child(_detail_placeholder)

	_detail_title = _make_label("Pilih furnitur", 15, COLOR_WOOD, true)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_box.add_child(_detail_title)
	_detail_category = _make_label("-", 9, COLOR_MUTED)
	detail_box.add_child(_detail_category)
	_detail_position = _make_label("Petak: -", 10, COLOR_WOOD)
	detail_box.add_child(_detail_position)
	_detail_rotation = _make_label("Rotasi: -", 10, COLOR_WOOD)
	detail_box.add_child(_detail_rotation)
	_detail_footprint = _make_label("Ukuran: -", 10, COLOR_WOOD)
	detail_box.add_child(_detail_footprint)
	_detail_status = _make_label("Status: -", 10, COLOR_MUTED)
	_detail_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_box.add_child(_detail_status)
	_detail_owned = _make_label("Dimiliki: -", 9, COLOR_MUTED)
	detail_box.add_child(_detail_owned)
	_detail_resale = _make_label("Nilai jual kembali: -", 10, COLOR_GREEN)
	detail_box.add_child(_detail_resale)

	var action_separator := HSeparator.new()
	detail_box.add_child(action_separator)

	_move_button = _make_button("PINDAHKAN", COLOR_GREEN)
	_move_button.pressed.connect(begin_move_selected)
	detail_box.add_child(_move_button)

	_remove_button = _make_button("BONGKAR", COLOR_WOOD_LIGHT)
	_remove_button.pressed.connect(_on_remove_pressed)
	detail_box.add_child(_remove_button)

	_sell_button = _make_button("JUAL KEMBALI", COLOR_RED)
	_sell_button.pressed.connect(_on_sell_pressed)
	detail_box.add_child(_sell_button)

	_feedback_label = _make_label("", 9, COLOR_RED)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_box.add_child(_feedback_label)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	root_box.add_child(footer)
	var close_button := _make_button("TUTUP", COLOR_WOOD_LIGHT)
	close_button.custom_minimum_size = Vector2(110, 34)
	close_button.pressed.connect(close_panel)
	footer.add_child(close_button)

	_build_confirmation_overlay()
	_build_move_toolbar()


func _build_confirmation_overlay() -> void:
	_confirmation_backdrop = ColorRect.new()
	_confirmation_backdrop.name = "ConfirmationBackdrop"
	_confirmation_backdrop.color = Color(0.10, 0.07, 0.04, 0.72)
	_confirmation_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirmation_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirmation_backdrop.visible = false
	add_child(_confirmation_backdrop)

	_confirmation_panel = PanelContainer.new()
	_confirmation_panel.name = "FurnitureActionConfirmation"
	_confirmation_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_confirmation_panel.custom_minimum_size = Vector2(260, 160)
	_confirmation_panel.add_theme_stylebox_override("panel", _make_panel_style(COLOR_WOOD, COLOR_GOLD, 2))
	_confirmation_backdrop.add_child(_confirmation_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	_confirmation_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	margin.add_child(box)

	_confirmation_title = _make_label("KONFIRMASI", 15, COLOR_GOLD, true)
	box.add_child(_confirmation_title)
	_confirmation_message = _make_label("", 11, COLOR_PAPER)
	_confirmation_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_confirmation_message)
	_confirmation_feedback = _make_label("", 9, Color("#E9B6A6"))
	_confirmation_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_confirmation_feedback)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)

	_confirmation_cancel_button = _make_button("BATAL", COLOR_WOOD_LIGHT)
	_confirmation_cancel_button.pressed.connect(cancel_confirmation)
	buttons.add_child(_confirmation_cancel_button)

	_confirmation_accept_button = _make_button("KONFIRMASI", COLOR_RED)
	_confirmation_accept_button.pressed.connect(_confirm_pending_action)
	buttons.add_child(_confirmation_accept_button)


func _build_move_toolbar() -> void:
	_move_toolbar = Panel.new()
	_move_toolbar.name = "FurnitureMoveToolbar"
	_move_toolbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_move_toolbar.custom_minimum_size = Vector2(0.0, 100.0)
	_move_toolbar.mouse_filter = Control.MOUSE_FILTER_STOP
	_move_toolbar.add_theme_stylebox_override("panel", _make_panel_style(COLOR_WOOD, COLOR_GOLD, 2))
	_move_toolbar.visible = false
	add_child(_move_toolbar)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 9)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_right", 9)
	margin.add_theme_constant_override("margin_bottom", 6)
	_move_toolbar.add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_box.add_theme_constant_override("separation", 5)
	margin.add_child(root_box)

	_move_toolbar_title = _make_label("PINDAHKAN PERABOT", 11, COLOR_GOLD, true)
	root_box.add_child(_move_toolbar_title)

	_move_toolbar_status = _make_label("Arahkan kursor atau sentuh area restoran.", 9, COLOR_PAPER)
	_move_toolbar_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_box.add_child(_move_toolbar_status)

	var controls := HBoxContainer.new()
	controls.alignment = BoxContainer.ALIGNMENT_END
	controls.add_theme_constant_override("separation", 5)
	root_box.add_child(controls)

	_move_toolbar_rotate_ccw = _make_button("PUTAR -90°", COLOR_WOOD_LIGHT)
	_move_toolbar_rotate_ccw.name = "MoveRotateCounterClockwiseButton"
	_move_toolbar_rotate_ccw.custom_minimum_size = Vector2(72, 34)
	_move_toolbar_rotate_ccw.pressed.connect(_on_move_rotate_pressed.bind(false))
	controls.add_child(_move_toolbar_rotate_ccw)

	_move_toolbar_rotate_cw = _make_button("PUTAR +90°", COLOR_WOOD_LIGHT)
	_move_toolbar_rotate_cw.name = "MoveRotateClockwiseButton"
	_move_toolbar_rotate_cw.custom_minimum_size = Vector2(72, 34)
	_move_toolbar_rotate_cw.pressed.connect(_on_move_rotate_pressed.bind(true))
	controls.add_child(_move_toolbar_rotate_cw)

	_move_toolbar_confirm = _make_button("SIMPAN POSISI", COLOR_GREEN)
	_move_toolbar_confirm.name = "MoveConfirmButton"
	_move_toolbar_confirm.custom_minimum_size = Vector2(126, 34)
	_move_toolbar_confirm.pressed.connect(_on_move_confirm_pressed)
	controls.add_child(_move_toolbar_confirm)

	_move_toolbar_cancel = _make_button("BATAL", COLOR_RED)
	_move_toolbar_cancel.name = "MoveCancelButton"
	_move_toolbar_cancel.custom_minimum_size = Vector2(74, 34)
	_move_toolbar_cancel.pressed.connect(cancel_move_mode)
	controls.add_child(_move_toolbar_cancel)


func _on_move_rotate_pressed(clockwise: bool) -> void:
	if not _move_mode_active:
		return
	if not _move_interaction.rotate_moving(clockwise):
		_move_toolbar_status.text = "ROTASI DITOLAK · " + _format_reason(
			str(_move_interaction.get_state().get("reason", "furniture_rotation_rejected"))
		)
		_move_toolbar_status.add_theme_color_override("font_color", COLOR_RED)
		return
	_on_move_preview_changed(_move_interaction.get_state())


func _layout_interface() -> void:
	if not is_instance_valid(_window):
		return

	var viewport_size: Vector2 = get_viewport_rect().size
	var window_width: float = minf(980.0, maxf(240.0, viewport_size.x - 32.0))
	var window_height: float = minf(610.0, maxf(220.0, viewport_size.y - 32.0))

	_window.custom_minimum_size = Vector2.ZERO
	_window.size = Vector2(window_width, window_height)
	_window.position = Vector2(
		maxf(8.0, (viewport_size.x - window_width) * 0.5),
		maxf(8.0, (viewport_size.y - window_height) * 0.5)
	)

	# Keep the list as the dominant column and constrain details to a scrollable panel.
	var detail_width: float = clampf(window_width * 0.34, 210.0, 330.0)
	var detail_panel: Control = find_child("FurnitureDetailPanel", true, false) as Control
	if is_instance_valid(detail_panel):
		detail_panel.custom_minimum_size = Vector2(detail_width, 0.0)

	_apply_move_toolbar_bounds(viewport_size)

	if is_instance_valid(_confirmation_panel):
		var confirmation_width: float = minf(430.0, maxf(240.0, viewport_size.x - 48.0))
		var confirmation_height: float = minf(210.0, maxf(150.0, viewport_size.y - 48.0))
		_confirmation_panel.size = Vector2(confirmation_width, confirmation_height)
		_confirmation_panel.position = Vector2(
			(viewport_size.x - confirmation_width) * 0.5,
			(viewport_size.y - confirmation_height) * 0.5
		)


func _process(_delta: float) -> void:
	if _move_mode_active and is_instance_valid(_move_toolbar) and _move_toolbar.visible:
		# Cheap guard during move mode: the toolbar is a fixed-height HUD, not a
		# window. Keep it inside the viewport even if a first-frame container
		# minimum-size pass tries to expand it.
		_apply_move_toolbar_bounds(get_viewport_rect().size)


func _apply_move_toolbar_bounds(viewport_size: Vector2) -> void:
	if not is_instance_valid(_move_toolbar):
		return

	const TOOLBAR_HEIGHT: float = 100.0
	var toolbar_width: float = minf(900.0, maxf(220.0, viewport_size.x - 24.0))
	var expected_size := Vector2(toolbar_width, TOOLBAR_HEIGHT)
	_move_toolbar.clip_contents = true
	if not _move_toolbar.custom_minimum_size.is_equal_approx(expected_size):
		_move_toolbar.custom_minimum_size = expected_size
	if not _move_toolbar.size.is_equal_approx(expected_size):
		_move_toolbar.size = expected_size
	_move_toolbar.position = Vector2(
		maxf(8.0, (viewport_size.x - toolbar_width) * 0.5),
		maxf(8.0, viewport_size.y - TOOLBAR_HEIGHT - 14.0)
	)


func _refresh_list() -> void:
	if not is_configured():
		return
	_rows = _controller.get_placed_furniture_rows()
	_header_count.text = "%d TERPASANG" % _rows.size()
	_clear_container(_rows_container)

	if _rows.is_empty():
		_empty_label.visible = true
		_move_button.disabled = true
		_remove_button.disabled = true
		_sell_button.disabled = true
		_selected_placement_id = ""
		_refresh_detail()
		return

	_empty_label.visible = false
	var selected_found: bool = false
	for row in _rows:
		var placement_id: String = str(row.get("placement_id", ""))
		if placement_id == _selected_placement_id:
			selected_found = true
		_rows_container.add_child(_create_placement_row(row))
	if not selected_found:
		_selected_placement_id = str(_rows[0].get("placement_id", ""))
	_refresh_detail()


func _create_placement_row(row: Dictionary) -> Button:
	var placement_id: String = str(row.get("placement_id", ""))
	var selected: bool = placement_id == _selected_placement_id
	var button := Button.new()
	button.name = "PlacementRow_" + placement_id
	button.custom_minimum_size = Vector2(0, 62)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.add_theme_font_size_override("font_size", 10)
	button.add_theme_color_override("font_color", COLOR_WOOD)
	button.add_theme_stylebox_override(
		"normal",
		_make_panel_style(Color("#FFF2D7") if selected else Color("#F3E3C0"), COLOR_GREEN if selected else COLOR_WOOD_LIGHT, 2 if selected else 1)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_panel_style(Color("#FFF7E6"), COLOR_GOLD, 2)
	)

	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(46, 46)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = row.get("icon") as Texture2D
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon)

	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(copy)

	var title := _make_label(
		str(row.get("display_name", placement_id)),
		10,
		COLOR_WOOD,
		true
	)
	copy.add_child(title)

	var cell: Vector2i = row.get("top_left_cell", Vector2i(-1, -1))
	var status: String = (
		"LAYAK"
		if bool(row.get("is_valid", false))
		else "PERLU DITATA ULANG"
	)
	var subline := _make_label(
		"PETAK %d,%d  ·  %d°  ·  %s" % [
			cell.x + 1,
			cell.y + 1,
			int(row.get("rotation_degrees", 0)),
			status
		],
		8,
		COLOR_GREEN if bool(row.get("is_valid", false)) else COLOR_RED
	)
	copy.add_child(subline)

	button.pressed.connect(select_placement.bind(placement_id))
	return button


func _refresh_detail() -> void:
	if not is_configured():
		return
	var details: Dictionary = _controller.get_placement_details(_selected_placement_id)
	var has_selection: bool = not details.is_empty()
	_move_button.disabled = not has_selection
	_remove_button.disabled = not has_selection
	_sell_button.disabled = true

	if not has_selection:
		_detail_icon.visible = false
		_detail_placeholder.visible = true
		_detail_title.text = "Pilih furnitur"
		_detail_category.text = "Pilih satu item dari daftar."
		_detail_position.text = "Petak: -"
		_detail_rotation.text = "Rotasi: -"
		_detail_footprint.text = "Ukuran: -"
		_detail_status.text = "Status: -"
		_detail_owned.text = "Dimiliki: -"
		_detail_resale.text = "Nilai jual kembali: -"
		return

	var item_icon: Texture2D = details.get("icon") as Texture2D
	_detail_icon.texture = item_icon
	_detail_icon.visible = item_icon != null
	_detail_placeholder.visible = item_icon == null
	_detail_placeholder.text = str(details.get("category", "PERABOT")).to_upper()

	_detail_title.text = str(details.get("display_name", _selected_placement_id))
	_detail_category.text = str(details.get("category", "perabot")).replace("_", " ").to_upper()
	var cell: Vector2i = details.get("top_left_cell", Vector2i(-1, -1))
	var footprint: Vector2i = details.get("footprint_cells", Vector2i.ZERO)
	_detail_position.text = "Petak: %d, %d" % [cell.x + 1, cell.y + 1]
	_detail_rotation.text = "Rotasi: %d°" % int(details.get("rotation_degrees", 0))
	_detail_footprint.text = "Ukuran: %d × %d petak" % [footprint.x, footprint.y]
	_detail_status.text = (
		"Status: LAYAK DITEMPATKAN"
		if bool(details.get("is_valid", false))
		else "Status: PERLU DITATA ULANG · " + _format_reason(str(details.get("invalid_reason", "")))
	)
	_detail_status.add_theme_color_override(
		"font_color",
		COLOR_GREEN if bool(details.get("is_valid", false)) else COLOR_RED
	)
	_detail_owned.text = "Dimiliki: %d  ·  Terpasang: %d" % [
		int(details.get("owned_count", 0)),
		int(details.get("placed_count", 0))
	]
	_detail_resale.text = "Nilai jual kembali: " + CurrencyFormatter.format_rupiah(
		int(details.get("resale_value", 0))
	)
	var sale_preview: Dictionary = _controller.get_sale_preview(_selected_placement_id)
	_sell_button.disabled = not bool(sale_preview.get("can_sell", false))


func _on_remove_pressed() -> void:
	if not is_configured() or _selected_placement_id.is_empty():
		return
	var details: Dictionary = _controller.get_placement_details(_selected_placement_id)
	if details.is_empty():
		return
	_show_confirmation(
		"remove",
		"MONGKAR PERABOT",
		"Furnitur %s akan dilepas dari restoran dan dikembalikan ke stok tersedia. Kepemilikan tidak berkurang." % str(details.get("display_name", "perabot"))
	)


func _on_sell_pressed() -> void:
	if not is_configured() or _selected_placement_id.is_empty():
		return
	var sale_preview: Dictionary = _controller.get_sale_preview(_selected_placement_id)
	if not bool(sale_preview.get("can_sell", false)):
		_set_feedback(_format_reason(str(sale_preview.get("reason", ""))), COLOR_RED)
		return
	_show_confirmation(
		"sell",
		"JUAL KEMBALI PERABOT",
		"Jual %s dan terima %s? Barang akan dihapus dari restoran dan kepemilikan." % [
			str(sale_preview.get("display_name", "perabot")),
			CurrencyFormatter.format_rupiah(int(sale_preview.get("resale_value", 0)))
		]
	)


func _show_confirmation(action: String, title: String, message: String) -> void:
	_pending_action = action
	_pending_placement_id = _selected_placement_id
	_confirmation_title.text = title
	_confirmation_message.text = message
	_confirmation_feedback.text = ""
	_confirmation_accept_button.text = "KONFIRMASI JUAL" if action == "sell" else "KONFIRMASI BONGKAR"
	_confirmation_backdrop.visible = true


func cancel_confirmation() -> void:
	_pending_action = ""
	_pending_placement_id = ""
	_confirmation_backdrop.visible = false


func _confirm_pending_action() -> void:
	if not is_configured() or _pending_action.is_empty():
		return
	var action: String = _pending_action
	var placement_id: String = _pending_placement_id
	if action == "remove":
		if _controller.remove_placement(placement_id):
			_confirmation_feedback.text = ""
			cancel_confirmation()
			_set_feedback("Furnitur dibongkar dan dikembalikan ke stok.", COLOR_GREEN)
			action_succeeded.emit(action, placement_id)
			_refresh_list()
		else:
			_confirmation_feedback.text = _format_reason(_controller.get_last_action_error())
			action_failed.emit(action, placement_id, _controller.get_last_action_error())
	elif action == "sell":
		var sale_preview: Dictionary = _controller.get_sale_preview(placement_id)
		if not bool(sale_preview.get("can_sell", false)):
			_confirmation_feedback.text = _format_reason(str(sale_preview.get("reason", "")))
			return
		if _controller.sell_placement(placement_id):
			_confirmation_feedback.text = ""
			cancel_confirmation()
			_set_feedback(
				"Terjual. Saldo sekarang %s." % CurrencyFormatter.format_rupiah(GameState.get_money()),
				COLOR_GREEN
			)
			action_succeeded.emit(action, placement_id)
			_refresh_list()
		else:
			_confirmation_feedback.text = _format_reason(_controller.get_last_action_error())
			action_failed.emit(action, placement_id, _controller.get_last_action_error())


func _on_move_confirm_pressed() -> void:
	if not _move_mode_active:
		return
	if not _move_interaction.confirm_move():
		_move_toolbar_status.text = "POSISI TIDAK VALID · " + _format_reason(
			str(_move_interaction.get_state().get("reason", "furniture_move_rejected"))
		)


func _on_move_preview_changed(preview: Dictionary) -> void:
	if not _move_mode_active:
		return
	if not bool(preview.get("is_valid", false)):
		_move_toolbar_status.text = "POSISI TIDAK VALID · " + _format_reason(
			str(preview.get("reason", ""))
		)
		_move_toolbar_status.add_theme_color_override("font_color", COLOR_RED)
	else:
		var cell: Vector2i = preview.get("target_cell", Vector2i(-1, -1))
		var target_locked: bool = bool(preview.get("target_locked", false))
		if target_locked:
			_move_toolbar_status.text = "POSISI DIPILIH · PETAK %d, %d" % [cell.x + 1, cell.y + 1]
		else:
			_move_toolbar_status.text = "POSISI VALID · PETAK %d, %d · KLIK KIRI UNTUK MEMILIH" % [cell.x + 1, cell.y + 1]
		_move_toolbar_status.add_theme_color_override("font_color", COLOR_GREEN)
	var input_enabled: bool = bool(preview.get("input_enabled", true))
	var can_rotate: bool = bool(preview.get("can_rotate", false))
	_move_toolbar_confirm.disabled = (
		not bool(preview.get("is_valid", false))
		or not input_enabled
	)
	_move_toolbar_rotate_ccw.disabled = not can_rotate or not input_enabled
	_move_toolbar_rotate_cw.disabled = not can_rotate or not input_enabled


func _on_move_completed(placement_id: String, _furniture_id: String, _new_cell: Vector2i) -> void:
	_finish_move_mode("Posisi furnitur berhasil diperbarui.")
	action_succeeded.emit("move", placement_id)


func _on_move_cancelled(_placement_id: String) -> void:
	_finish_move_mode("Pemindahan dibatalkan.")


func _on_move_failed(_placement_id: String, reason: String) -> void:
	_move_toolbar_status.text = _format_reason(reason)
	_move_toolbar_status.add_theme_color_override("font_color", COLOR_RED)


func _finish_move_mode(feedback: String) -> void:
	var was_active: bool = _move_mode_active
	_move_mode_active = false
	set_process(false)
	if was_active:
		move_mode_changed.emit(false)
	_move_toolbar.visible = false
	_window.visible = true
	_set_feedback(feedback, COLOR_GREEN)
	_refresh_list()
	_refresh_detail()


func _on_furniture_moved(placement_id: String, _furniture_id: String, _old_cell: Vector2i, _new_cell: Vector2i) -> void:
	if visible and not _move_mode_active and placement_id == _selected_placement_id:
		_refresh_list()


func _on_furniture_removed(_placement_id: String, _furniture_id: String) -> void:
	if visible and not _move_mode_active:
		_refresh_list()


func _on_sale_completed(
	_placement_id: String,
	_furniture_id: String,
	_resale_value: int,
	_remaining_balance: int,
	_new_owned_count: int
) -> void:
	if visible and not _move_mode_active:
		_refresh_list()


func _on_sale_rejected(placement_id: String, reason: String) -> void:
	_confirmation_feedback.text = _format_reason(reason)
	action_failed.emit("sell", placement_id, reason)


func _set_feedback(message: String, color: Color) -> void:
	if is_instance_valid(_feedback_label):
		_feedback_label.text = message
		_feedback_label.add_theme_color_override("font_color", color)


func _format_reason(reason: String) -> String:
	match reason:
		"footprint_outside_layout":
			return "Furnitur berada di luar batas restoran."
		"footprint_not_in_buildable_area":
			return "Area ini tidak dapat digunakan."
		"footprint_overlaps_reserved_area":
			return "Area ini disediakan untuk fasilitas restoran."
		"footprint_overlaps_existing_furniture":
			return "Posisi bertabrakan dengan furnitur lain."
		"furniture_placement_disabled":
			return "Penataan furnitur tidak tersedia pada level ini."
		"furniture_locked_at_current_business_level":
			return "Furnitur belum tersedia pada level bisnis ini."
		"furniture_has_no_resale_value":
			return "Furnitur ini tidak memiliki nilai jual kembali."
		"furniture_rotation_not_supported":
			return "Furnitur ini tidak dapat diputar."
		"furniture_ownership_missing":
			return "Data kepemilikan furnitur tidak valid."
		"unknown_placement_id":
			return "Furnitur ini sudah tidak ditemukan."
		"currency_limit_would_be_exceeded":
			return "Batas saldo maksimum akan terlampaui."
		_:
			return reason.replace("_", " ").to_upper() if not reason.is_empty() else "Aksi tidak dapat dilakukan."


func _make_label(
	value: String,
	font_size: int,
	color: Color,
	_bold: bool = false
) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(value: String, background: Color) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(0, 38)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 10)
	button.add_theme_color_override("font_color", COLOR_PAPER)
	button.add_theme_stylebox_override("normal", _make_panel_style(background, COLOR_GOLD, 1))
	button.add_theme_stylebox_override("hover", _make_panel_style(background.lightened(0.12), COLOR_GOLD, 2))
	button.add_theme_stylebox_override("pressed", _make_panel_style(background.darkened(0.12), COLOR_GOLD, 1))
	button.add_theme_stylebox_override("disabled", _make_panel_style(COLOR_MUTED, COLOR_WOOD_LIGHT, 1))
	return button


func _make_panel_style(background: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(3)
	style.content_margin_left = 6
	style.content_margin_top = 5
	style.content_margin_right = 6
	style.content_margin_bottom = 5
	return style


func _clear_container(container: Node) -> void:
	if not is_instance_valid(container):
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
