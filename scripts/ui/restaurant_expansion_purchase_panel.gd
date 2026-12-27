class_name RestaurantExpansionPurchasePanel
extends PanelContainer

signal closed

const CurrencyFormatter = preload(
	"res://scripts/utils/currency_formatter.gd"
)

const COLOR_WOOD: Color = Color("#65432F")
const COLOR_WOOD_DARK: Color = Color("#493023")
const COLOR_PAPER: Color = Color("#F0DFB8")
const COLOR_PAPER_DARK: Color = Color("#E4CCA0")
const COLOR_GOLD: Color = Color("#D6B477")
const COLOR_TEXT: Color = Color("#513725")
const COLOR_MUTED: Color = Color("#82664A")
const COLOR_GREEN: Color = Color("#527A45")
const COLOR_RED: Color = Color("#A34D3D")

var _purchase_system: RestaurantExpansionPurchaseSystem
var _selected_coordinate: Vector2i = Vector2i.ZERO
var _selected_chunk_type: String = "dining_area"
var _type_option: OptionButton
var _coordinate_label: Label
var _description_label: Label
var _price_label: Label
var _requirement_label: Label
var _balance_label: Label
var _status_label: Label
var _purchase_button: Button
var _built: bool = false


func _ready() -> void:
	_build_interface()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60


func setup(purchase_system: RestaurantExpansionPurchaseSystem) -> bool:
	if is_instance_valid(_purchase_system):
		return false
	if not is_instance_valid(purchase_system) or not purchase_system.is_initialized():
		return false
	_purchase_system = purchase_system
	if not _purchase_system.purchase_succeeded.is_connected(_on_purchase_succeeded):
		_purchase_system.purchase_succeeded.connect(_on_purchase_succeeded)
	if not _purchase_system.purchase_rejected.is_connected(_on_purchase_rejected):
		_purchase_system.purchase_rejected.connect(_on_purchase_rejected)
	if not GameState.money_changed.is_connected(_on_money_changed):
		GameState.money_changed.connect(_on_money_changed)
	_populate_chunk_types()
	return true


func open_for_chunk(chunk_coordinate: Vector2i) -> void:
	if not is_instance_valid(_purchase_system):
		return
	_selected_coordinate = chunk_coordinate
	visible = true
	_refresh_quote()


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func get_selected_coordinate() -> Vector2i:
	return _selected_coordinate


func get_selected_chunk_type() -> String:
	return _selected_chunk_type


func get_current_quote() -> Dictionary:
	if not is_instance_valid(_purchase_system):
		return {}
	return _purchase_system.get_purchase_quote(
		_selected_coordinate,
		_selected_chunk_type
	)


func _build_interface() -> void:
	if _built:
		return
	_built = true
	custom_minimum_size = Vector2(440.0, 360.0)
	add_theme_stylebox_override("panel", _make_stylebox(COLOR_WOOD, COLOR_GOLD, 3, 8))
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title := _make_label("PEMBELIAN LAHAN", 17, COLOR_PAPER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_button := _make_button("×", Vector2(36, 30), false)
	close_button.pressed.connect(close_panel)
	header.add_child(close_button)

	_coordinate_label = _make_label("Chunk (0, 0)", 12, COLOR_GOLD)
	column.add_child(_coordinate_label)
	column.add_child(HSeparator.new())
	column.add_child(_make_label("JENIS AREA", 10, COLOR_PAPER_DARK))
	_type_option = OptionButton.new()
	_type_option.custom_minimum_size = Vector2(0, 36)
	_type_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_type_option.add_theme_font_size_override("font_size", 12)
	_type_option.item_selected.connect(_on_chunk_type_selected)
	column.add_child(_type_option)

	_description_label = _make_label("Pilih jenis area untuk melihat detail.", 10, COLOR_PAPER_DARK)
	_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_description_label)

	var detail_panel := PanelContainer.new()
	detail_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_GOLD, 1, 4)
	)
	column.add_child(detail_panel)
	var detail_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		detail_margin.add_theme_constant_override(side, 8)
	detail_panel.add_child(detail_margin)
	var detail_column := VBoxContainer.new()
	detail_column.add_theme_constant_override("separation", 4)
	detail_margin.add_child(detail_column)
	_price_label = _make_label("Harga: -", 15, COLOR_TEXT)
	detail_column.add_child(_price_label)
	_requirement_label = _make_label("Syarat: -", 10, COLOR_MUTED)
	detail_column.add_child(_requirement_label)
	_balance_label = _make_label("Saldo: -", 10, COLOR_MUTED)
	detail_column.add_child(_balance_label)

	_status_label = _make_label("Pilih chunk yang ingin dibeli.", 10, COLOR_PAPER_DARK)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status_label)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	var cancel_button := _make_button("BATAL", Vector2(110, 36), false)
	cancel_button.pressed.connect(close_panel)
	actions.add_child(cancel_button)
	_purchase_button = _make_button("BELI LAHAN", Vector2(140, 36), true)
	_purchase_button.pressed.connect(_on_purchase_pressed)
	actions.add_child(_purchase_button)


func _populate_chunk_types() -> void:
	if _type_option == null or not is_instance_valid(_purchase_system):
		return
	_type_option.clear()
	var selected_index: int = 0
	for chunk_type in _purchase_system.get_available_chunk_types():
		var data: Dictionary = _purchase_system.get_chunk_type_data(chunk_type)
		var index: int = _type_option.item_count
		_type_option.add_item(str(data.get("display_name", chunk_type)))
		_type_option.set_item_metadata(index, chunk_type)
		if chunk_type == _selected_chunk_type:
			selected_index = index
	if _type_option.item_count > 0:
		_type_option.select(selected_index)
		_selected_chunk_type = str(_type_option.get_item_metadata(selected_index))


func _on_chunk_type_selected(index: int) -> void:
	if _type_option == null or index < 0 or index >= _type_option.item_count:
		return
	_selected_chunk_type = str(_type_option.get_item_metadata(index))
	_refresh_quote()


func _refresh_quote(update_status: bool = true) -> void:
	if not is_instance_valid(_purchase_system):
		return
	var quote: Dictionary = get_current_quote()
	_coordinate_label.text = "KOORDINAT CHUNK  (%d, %d)" % [
		_selected_coordinate.x,
		_selected_coordinate.y
	]
	_description_label.text = str(quote.get("description", ""))
	_price_label.text = "Harga: %s" % CurrencyFormatter.format_rupiah(int(quote.get("cost", 0)))
	_requirement_label.text = "Syarat Level %d  ·  Jarak dari inti: %d chunk" % [
		int(quote.get("required_business_level", 1)),
		int(quote.get("distance_from_core", -1))
	]
	_balance_label.text = "Saldo tersedia: %s" % CurrencyFormatter.format_rupiah(
		int(quote.get("current_balance", GameState.get_money()))
	)
	var can_purchase: bool = bool(quote.get("can_purchase", false))
	_purchase_button.disabled = not can_purchase
	if update_status:
		_status_label.text = (
			"SIAP DIBELI"
			if can_purchase
			else _reason_text(str(quote.get("reason", "")))
		)
		_status_label.add_theme_color_override(
			"font_color",
			COLOR_GREEN if can_purchase else COLOR_PAPER_DARK
		)


func _on_purchase_pressed() -> void:
	if not is_instance_valid(_purchase_system):
		return
	# The purchase system always emits purchase_rejected on a failed attempt.
	# Preserve transaction failures rather than replacing them with a fresh quote.
	_purchase_system.try_purchase_chunk(_selected_coordinate, _selected_chunk_type)


func _on_purchase_succeeded(
	chunk_coordinate: Vector2i,
	_chunk_id: String,
	_chunk_type: String,
	purchase_cost: int,
	_remaining_balance: int
) -> void:
	if chunk_coordinate != _selected_coordinate:
		return
	_status_label.text = "Lahan berhasil dibeli seharga %s." % CurrencyFormatter.format_rupiah(purchase_cost)
	close_panel()


func _on_purchase_rejected(
	chunk_coordinate: Vector2i,
	_chunk_type: String,
	reason: String
) -> void:
	if chunk_coordinate != _selected_coordinate:
		return
	_refresh_quote(false)
	_status_label.text = _reason_text(reason)
	_status_label.add_theme_color_override("font_color", COLOR_RED)


func _on_money_changed(_new_balance: int) -> void:
	if visible:
		_refresh_quote()


func _reason_text(reason: String) -> String:
	match reason:
		RestaurantExpansionPurchaseSystem.REASON_BUSINESS_LEVEL:
			return "Level bisnis belum memenuhi persyaratan."
		RestaurantExpansionPurchaseSystem.REASON_INSUFFICIENT_FUNDS:
			return "Saldo belum mencukupi untuk membeli lahan ini."
		RestaurantExpansionPurchaseSystem.REASON_ALREADY_OWNED:
			return "Chunk ini sudah dimiliki."
		RestaurantExpansionPurchaseSystem.REASON_DISCONNECTED:
			return "Pilih area yang terhubung dengan properti."
		RestaurantExpansionPurchaseSystem.REASON_CORE_PROPERTY:
			return "Area inti restoran tidak dapat dibeli ulang."
		RestaurantExpansionPurchaseSystem.REASON_MAXIMUM_REACHED:
			return "Batas maksimum ekspansi sudah tercapai."
		RestaurantExpansionPurchaseSystem.REASON_SAVE_UNAVAILABLE:
			return "Sistem penyimpanan belum tersedia."
		RestaurantExpansionPurchaseSystem.REASON_TRANSACTION_FAILED:
			return "Penyimpanan pembelian gagal. Saldo dan kepemilikan dipulihkan."
		RestaurantExpansionPurchaseSystem.REASON_INVALID_TYPE:
			return "Jenis area tidak valid."
		RestaurantExpansionPurchaseSystem.REASON_INVALID_POSITION:
			return "Posisi area tidak valid."
		"transaction_busy":
			return "Transaksi lain sedang diproses."
		"purchase_state_changed":
			return "Status lahan atau saldo berubah. Periksa kembali penawaran."
		_:
			return "Pembelian lahan tidak dapat dilakukan."


func _make_label(text_value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(text_value: String, minimum_size: Vector2, primary: bool) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 10)
	var style := _make_stylebox(COLOR_GREEN if primary else COLOR_WOOD_DARK, COLOR_GOLD, 1, 3)
	button.add_theme_stylebox_override("normal", style)
	button.add_theme_stylebox_override("hover", _make_stylebox(
		Color("#658650") if primary else Color("#5A3A2A"), COLOR_GOLD, 2, 3
	))
	button.add_theme_stylebox_override("pressed", _make_stylebox(COLOR_WOOD_DARK, COLOR_GOLD, 2, 3))
	button.add_theme_color_override("font_color", COLOR_PAPER)
	return button


func _make_stylebox(background: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style
