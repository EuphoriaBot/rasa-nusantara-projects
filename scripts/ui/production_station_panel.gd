class_name ProductionStationPanel
extends Control

const CurrencyFormatter = preload("res://scripts/utils/currency_formatter.gd")

const COLOR_WOOD := Color("#65432D")
const COLOR_WOOD_LIGHT := Color("#95683D")
const COLOR_GOLD := Color("#D6B477")
const COLOR_PAPER := Color("#F1E2BF")
const COLOR_PAPER_DARK := Color("#E4D0A5")
const COLOR_TEXT := Color("#563D2B")
const COLOR_MUTED := Color("#927654")
const COLOR_GREEN := Color("#667B4D")
const COLOR_RED := Color("#A54D3C")

signal close_requested

var _unlock_system: ProductionStationUnlockSystem
var _station_list: VBoxContainer
var _status_label: Label
var _close_button: Button
var _row_nodes: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 90
	_build_interface()
	hide()


func configure(unlock_system: ProductionStationUnlockSystem) -> bool:
	if _unlock_system != null:
		return false
	if not is_instance_valid(unlock_system) or not unlock_system.is_initialized():
		return false

	_unlock_system = unlock_system
	if not GameState.money_changed.is_connected(_on_runtime_state_changed):
		GameState.money_changed.connect(_on_runtime_state_changed)
	if not GameState.business_level_changed.is_connected(_on_runtime_state_changed):
		GameState.business_level_changed.connect(_on_runtime_state_changed)
	if not _unlock_system.station_purchased.is_connected(_on_station_purchased):
		_unlock_system.station_purchased.connect(_on_station_purchased)
	if not _unlock_system.purchase_rejected.is_connected(_on_purchase_rejected):
		_unlock_system.purchase_rejected.connect(_on_purchase_rejected)
	_refresh()
	return true


func open_panel() -> void:
	if not is_instance_valid(_unlock_system):
		return
	_refresh()
	show()


func close_panel() -> void:
	if not visible:
		return
	hide()
	close_requested.emit()


func get_station_row_count() -> int:
	return _row_nodes.size()


func get_station_purchase_button(station_id: String) -> Button:
	if not _row_nodes.has(station_id):
		return null
	var row: Dictionary = _row_nodes[station_id]
	return row.get("button") as Button


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.035, 0.025, 0.018, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var book := PanelContainer.new()
	book.name = "StationBook"
	book.set_anchors_preset(Control.PRESET_CENTER)
	book.offset_left = -330.0
	book.offset_top = -270.0
	book.offset_right = 330.0
	book.offset_bottom = 270.0
	book.add_theme_stylebox_override("panel", _make_stylebox(COLOR_WOOD, COLOR_GOLD, 4, 8))
	add_child(book)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	book.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title_column := VBoxContainer.new()
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	title_column.add_child(_make_label("FASILITAS PRODUKSI", 18, COLOR_GOLD))
	title_column.add_child(_make_label(
		"Beli fasilitas baru untuk memperluas kemampuan dapur.",
		10,
		COLOR_PAPER
	))
	_close_button = _make_button("X", Vector2(38, 34))
	_close_button.pressed.connect(close_panel)
	header.add_child(_close_button)

	var separator := HSeparator.new()
	separator.add_theme_color_override("separator", COLOR_GOLD)
	column.add_child(separator)

	var balance_panel := PanelContainer.new()
	balance_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 1, 4)
	)
	column.add_child(balance_panel)
	var balance_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		balance_margin.add_theme_constant_override(side, 6)
	balance_panel.add_child(balance_margin)
	_status_label = _make_label("Saldo dan akses bisnis akan ditampilkan di sini.", 10, COLOR_TEXT)
	balance_margin.add_child(_status_label)

	var scroll := ScrollContainer.new()
	scroll.name = "StationScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 360)
	column.add_child(scroll)
	_station_list = VBoxContainer.new()
	_station_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_station_list.add_theme_constant_override("separation", 7)
	scroll.add_child(_station_list)

	var footer := _make_label(
		"FASILITAS YANG DIBELI AKAN TERSIMPAN PADA PROGRES BISNIS.",
		8,
		COLOR_GOLD,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	column.add_child(footer)


func _refresh() -> void:
	if not is_instance_valid(_unlock_system) or _station_list == null:
		return
	for child in _station_list.get_children():
		child.queue_free()
	_row_nodes.clear()

	_status_label.text = "LEVEL BISNIS %d  |  SALDO %s" % [
		GameState.get_warung_level(),
		CurrencyFormatter.format_rupiah(GameState.get_money())
	]

	for station_id in _unlock_system.get_station_ids():
		var preview: Dictionary = _unlock_system.get_station_preview(station_id)
		_station_list.add_child(_create_station_row(station_id, preview))


func _create_station_row(station_id: String, preview: Dictionary) -> Control:
	var row_panel := PanelContainer.new()
	row_panel.name = "Station_%s" % station_id
	row_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_GOLD, 1, 4)
	)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 8)
	row_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 2)
	row.add_child(details)
	details.add_child(_make_label(str(preview.get("display_name", station_id)), 14, COLOR_TEXT))
	var description := _make_label(str(preview.get("description", "")), 9, COLOR_MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(description)
	details.add_child(_make_label(
		"Syarat: Bisnis Level %d  ·  Harga: %s" % [
			int(preview.get("required_business_level", 1)),
			CurrencyFormatter.format_rupiah(int(preview.get("unlock_cost", 0)))
		],
		9,
		COLOR_TEXT
	))

	var action_column := VBoxContainer.new()
	action_column.custom_minimum_size = Vector2(130, 0)
	row.add_child(action_column)
	var purchase_button := _make_button("BELI", Vector2(124, 36))
	purchase_button.disabled = not bool(preview.get("can_purchase", false))
	if bool(preview.get("is_unlocked", false)):
		purchase_button.text = "DIMILIKI"
	elif str(preview.get("reason", "")) == ProductionStationUnlockSystem.REASON_BUSINESS_LEVEL:
		purchase_button.text = "BUTUH LEVEL %d" % int(preview.get("required_business_level", 1))
	elif str(preview.get("reason", "")) == ProductionStationUnlockSystem.REASON_INSUFFICIENT_FUNDS:
		purchase_button.text = "SALDO KURANG"
	elif str(preview.get("reason", "")) == ProductionStationUnlockSystem.REASON_BUSINESS_FEATURE:
		purchase_button.text = "AKSES TERKUNCI"
	purchase_button.pressed.connect(_on_purchase_pressed.bind(station_id))
	action_column.add_child(purchase_button)
	var state_label := _make_label(
		"TERSEDIA" if bool(preview.get("can_purchase", false)) else _get_reason_label(preview),
		8,
		COLOR_GREEN if bool(preview.get("can_purchase", false)) or bool(preview.get("is_unlocked", false)) else COLOR_RED,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	action_column.add_child(state_label)

	_row_nodes[station_id] = {"button": purchase_button, "panel": row_panel}
	return row_panel


func _on_purchase_pressed(station_id: String) -> void:
	if not is_instance_valid(_unlock_system):
		return
	if _unlock_system.try_purchase_station(station_id):
		_status_label.text = "Fasilitas berhasil dibeli."
	else:
		_status_label.text = _get_reason_label({"reason": _unlock_system.get_last_rejection_reason()})
	_refresh()


func _on_station_purchased(
	_station_id: String,
	_price: int,
	_remaining_balance: int
) -> void:
	if _status_label != null:
		_status_label.text = "Fasilitas terbuka. Sisa saldo %s" % CurrencyFormatter.format_rupiah(
			_remaining_balance
		)
	_refresh()


func _on_purchase_rejected(_station_id: String, reason: String) -> void:
	if _status_label != null:
		_status_label.text = _get_reason_label({"reason": reason})
	_refresh()


func _on_runtime_state_changed(_value: int) -> void:
	if visible:
		_refresh()


func _get_reason_label(preview: Dictionary) -> String:
	var reason: String = str(preview.get("reason", ""))
	match reason:
		ProductionStationUnlockSystem.REASON_ALREADY_UNLOCKED:
			return "SUDAH DIMILIKI"
		ProductionStationUnlockSystem.REASON_BUSINESS_LEVEL:
			return "BELUM CUKUP LEVEL"
		ProductionStationUnlockSystem.REASON_BUSINESS_FEATURE:
			return "AKSES BELUM TERBUKA"
		ProductionStationUnlockSystem.REASON_INSUFFICIENT_FUNDS:
			return "SALDO BELUM CUKUP"
		ProductionStationUnlockSystem.REASON_SAVE_SESSION:
			return "SAVE TIDAK AKTIF"
		_:
			return "BELUM TERSEDIA"


func _make_label(
	text_value: String,
	font_size: int,
	color: Color,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = alignment
	return label


func _make_button(text_value: String, minimum_size: Vector2) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 10)
	button.add_theme_color_override("font_color", COLOR_PAPER)
	button.add_theme_color_override("font_disabled_color", COLOR_PAPER_DARK)
	button.add_theme_stylebox_override("normal", _make_stylebox(COLOR_GREEN, COLOR_WOOD, 1, 3))
	button.add_theme_stylebox_override("hover", _make_stylebox(Color("#82945F"), COLOR_GOLD, 1, 3))
	button.add_theme_stylebox_override("pressed", _make_stylebox(Color("#53663F"), COLOR_GOLD, 1, 3))
	button.add_theme_stylebox_override("disabled", _make_stylebox(Color("#A99D80"), COLOR_WOOD_LIGHT, 1, 3))
	return button


func _make_stylebox(
	background: Color,
	border: Color,
	border_width: int,
	corner_radius: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(corner_radius)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style
