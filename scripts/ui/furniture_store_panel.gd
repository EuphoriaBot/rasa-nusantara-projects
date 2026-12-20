class_name FurnitureStorePanel
extends Control

signal close_requested
signal placement_requested(furniture_id: String)
signal purchase_succeeded(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	remaining_balance: int
)
signal action_failed(reason: String)
signal purchase_confirmation_opened(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	balance_after: int
)
signal purchase_confirmation_cancelled(furniture_id: String)

const CurrencyFormatter = preload(
	"res://scripts/utils/currency_formatter.gd"
)

const COLOR_INK: Color = Color("#493023")
const COLOR_WOOD: Color = Color("#65432D")
const COLOR_WOOD_LIGHT: Color = Color("#95683D")
const COLOR_GOLD: Color = Color("#D6B477")
const COLOR_PAPER: Color = Color("#F1E2BF")
const COLOR_PAPER_DARK: Color = Color("#E4D0A5")
const COLOR_TEXT: Color = Color("#563D2B")
const COLOR_MUTED: Color = Color("#927654")
const COLOR_GREEN: Color = Color("#667B4D")
const COLOR_GREEN_LIGHT: Color = Color("#82945F")
const COLOR_RED: Color = Color("#A54D3C")

const CATEGORY_LABELS: Dictionary = {
	"all": "SEMUA",
	"dining_table": "MEJA",
	"chair": "KURSI",
	"decoration": "DEKORASI",
	"lighting": "LAMPU"
}

var _controller: FurnitureGameplayController
var _selected_furniture_id: String = ""
var _category_filter: String = "all"
var _search_query: String = ""
var _purchase_quantity: int = 1
var _feedback_text: String = ""
var _confirmation_feedback: String = ""
var _pending_confirmation: Dictionary = {}

var _grid: GridContainer
var _search_input: LineEdit
var _count_label: Label
var _balance_label: Label
var _detail_title: Label
var _detail_category: Label
var _detail_description: Label
var _detail_status: Label
var _detail_tags: HFlowContainer
var _detail_footprint: Label
var _detail_seating: Label
var _detail_level: Label
var _detail_owned: Label
var _detail_placed: Label
var _detail_available: Label
var _detail_price: Label
var _detail_resale: Label
var _detail_max_owned: Label
var _quantity_label: Label
var _purchase_total_label: Label
var _feedback_label: Label
var _purchase_button: Button
var _placement_button: Button
var _category_buttons: Dictionary = {}
var _preview_texture: TextureRect
var _preview_placeholder: Label
var _confirmation_layer: Control
var _confirmation_title: Label
var _confirmation_description: Label
var _confirmation_icon: TextureRect
var _confirmation_quantity: Label
var _confirmation_unit_price: Label
var _confirmation_total: Label
var _confirmation_balance_before: Label
var _confirmation_balance_after: Label
var _confirmation_feedback_label: Label
var _confirmation_button: Button


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_interface()
	hide()


func is_configured() -> bool:
	return is_instance_valid(_controller) and _controller.is_initialized()


func configure(controller: FurnitureGameplayController) -> bool:
	if is_configured() or controller == null:
		return false
	if not controller.is_initialized():
		return false

	_controller = controller

	if not _controller.inventory_changed.is_connected(_on_inventory_changed):
		_controller.inventory_changed.connect(_on_inventory_changed)
	if not _controller.purchase_completed.is_connected(_on_purchase_completed):
		_controller.purchase_completed.connect(_on_purchase_completed)
	if not _controller.purchase_rejected.is_connected(_on_purchase_rejected):
		_controller.purchase_rejected.connect(_on_purchase_rejected)
	if not GameState.money_changed.is_connected(_on_money_changed):
		GameState.money_changed.connect(_on_money_changed)

	_refresh_all()
	return true


func open_panel() -> void:
	if not is_configured():
		return
	_feedback_text = ""
	_refresh_all()
	show()
	move_to_front()


func close_panel() -> void:
	if not visible:
		return
	if is_purchase_confirmation_open():
		cancel_purchase_confirmation()
	hide()
	close_requested.emit()


func refresh_store() -> void:
	if is_configured():
		_refresh_all()


func set_category_filter(category: String) -> bool:
	if category != "all" and category not in FurnitureData.VALID_CATEGORIES:
		return false
	_category_filter = category
	_refresh_catalog()
	_refresh_details()
	return true


func set_search_query(query: String) -> void:
	_search_query = query.strip_edges()
	if is_instance_valid(_search_input) and _search_input.text != _search_query:
		_search_input.text = _search_query
	_refresh_catalog()
	_refresh_details()


func select_furniture(furniture_id: String) -> bool:
	if not is_configured():
		return false
	if _controller.get_furniture_details(furniture_id).is_empty():
		return false
	_selected_furniture_id = furniture_id
	_feedback_text = ""
	_refresh_catalog()
	_refresh_details()
	return true


func set_purchase_quantity(quantity: int) -> void:
	if not is_configured():
		return
	var details: Dictionary = get_selected_details()
	if details.is_empty():
		_purchase_quantity = 1
		return

	var maximum_quantity: int = FurnitureData.MAX_OWNED_COUNT
	var item_limit: int = int(details.get("max_owned_count", 0))
	var owned_count: int = int(details.get("owned_count", 0))
	if item_limit > 0:
		maximum_quantity = mini(maximum_quantity, maxi(1, item_limit - owned_count))

	_purchase_quantity = clampi(quantity, 1, maximum_quantity)
	_refresh_details()


func get_selected_furniture_id() -> String:
	return _selected_furniture_id


func get_selected_quantity() -> int:
	return _purchase_quantity


func get_visible_item_count() -> int:
	return _get_filtered_rows().size()


func get_visible_card_artwork_count() -> int:
	if not is_instance_valid(_grid):
		return 0
	var artwork_count: int = 0
	for card in _grid.get_children():
		var artwork: TextureRect = card.get_node_or_null(
			"CardContent/ArtworkPanel/ArtworkRow/Artwork"
		) as TextureRect
		if artwork != null and artwork.texture != null:
			artwork_count += 1
	return artwork_count


func get_visible_card_style_tag_count() -> int:
	if not is_instance_valid(_grid):
		return 0
	var tag_count: int = 0
	for card in _grid.get_children():
		var tag_row: HFlowContainer = card.get_node_or_null(
			"CardContent/StyleTags"
		) as HFlowContainer
		if tag_row != null:
			tag_count += tag_row.get_child_count()
	return tag_count


func get_selected_details() -> Dictionary:
	if not is_configured() or _selected_furniture_id.is_empty():
		return {}
	return _controller.get_furniture_details(_selected_furniture_id)


func get_selected_purchase_preview() -> Dictionary:
	if not is_configured() or _selected_furniture_id.is_empty():
		return {"can_purchase": false, "reason": "no_furniture_selected"}
	return _controller.get_purchase_preview(
		_selected_furniture_id,
		_purchase_quantity
	)


func get_action_feedback() -> String:
	return _feedback_text


func is_purchase_confirmation_open() -> bool:
	return (
		is_instance_valid(_confirmation_layer)
		and _confirmation_layer.visible
	)


func get_purchase_confirmation_details() -> Dictionary:
	return _pending_confirmation.duplicate(true)


func get_purchase_confirmation_feedback() -> String:
	return _confirmation_feedback


func request_purchase_confirmation() -> bool:
	if not is_configured() or _selected_furniture_id.is_empty():
		return _fail_action("Pilih furnitur terlebih dahulu.")
	if is_purchase_confirmation_open():
		return false

	var details: Dictionary = get_selected_details()
	var preview: Dictionary = get_selected_purchase_preview()
	if details.is_empty():
		return _fail_action("Data furnitur tidak ditemukan.")
	if not bool(preview.get("can_purchase", false)):
		var reason: String = str(preview.get("reason", "purchase_rejected"))
		_feedback_text = _format_reason(reason)
		_refresh_details()
		action_failed.emit(reason)
		return false

	_pending_confirmation = _build_confirmation_snapshot(
		_selected_furniture_id,
		_purchase_quantity,
		details,
		preview
	)
	_confirmation_feedback = ""
	_refresh_confirmation_dialog()
	_confirmation_layer.show()
	_confirmation_layer.move_to_front()
	purchase_confirmation_opened.emit(
		str(_pending_confirmation.get("furniture_id", "")),
		int(_pending_confirmation.get("quantity", 0)),
		int(_pending_confirmation.get("total_cost", 0)),
		int(_pending_confirmation.get("balance_after", 0))
	)
	return true


func cancel_purchase_confirmation() -> bool:
	if not is_purchase_confirmation_open():
		return false
	var furniture_id: String = str(_pending_confirmation.get("furniture_id", ""))
	_confirmation_layer.hide()
	_pending_confirmation.clear()
	_confirmation_feedback = ""
	purchase_confirmation_cancelled.emit(furniture_id)
	return true


func confirm_purchase() -> bool:
	if not is_purchase_confirmation_open() or not is_configured():
		return false

	var furniture_id: String = str(_pending_confirmation.get("furniture_id", ""))
	var quantity: int = int(_pending_confirmation.get("quantity", 0))
	if furniture_id.is_empty() or quantity <= 0:
		_confirmation_feedback = "Data konfirmasi tidak valid. Tutup dan coba lagi."
		_refresh_confirmation_dialog()
		return false

	# Revalidate against live money, business level, and ownership immediately
	# before charging. The confirmation snapshot is never trusted as authority.
	var live_preview: Dictionary = _controller.get_purchase_preview(
		furniture_id,
		quantity
	)
	if not bool(live_preview.get("can_purchase", false)):
		_confirmation_feedback = _format_reason(
			str(live_preview.get("reason", "purchase_rejected"))
		)
		_refresh_confirmation_dialog(live_preview)
		return false

	var live_details: Dictionary = _controller.get_furniture_details(furniture_id)
	var live_balance: int = GameState.get_money()
	var live_total: int = int(live_preview.get("total_cost", 0))
	var snapshot_changed: bool = (
		live_total != int(_pending_confirmation.get("total_cost", -1))
		or live_balance != int(_pending_confirmation.get("balance_before", -1))
	)
	if snapshot_changed:
		_pending_confirmation = _build_confirmation_snapshot(
			furniture_id,
			quantity,
			live_details,
			live_preview
		)
		_confirmation_feedback = (
			"Saldo atau total berubah. Periksa kembali sebelum mengonfirmasi."
		)
		_refresh_confirmation_dialog()
		return false

	var succeeded: bool = _controller.purchase_furniture(furniture_id, quantity)
	if not succeeded:
		var reason: String = _controller.get_last_action_error()
		_confirmation_feedback = _format_reason(reason)
		_refresh_confirmation_dialog()
		action_failed.emit(reason)
		return false

	_purchase_quantity = 1
	_confirmation_layer.hide()
	_pending_confirmation.clear()
	_confirmation_feedback = ""
	_refresh_all()
	return true


func purchase_selected() -> bool:
	# Public purchase entry point always asks for explicit confirmation.
	return request_purchase_confirmation()


func request_placement_selected() -> bool:
	if not is_configured() or _selected_furniture_id.is_empty():
		return _fail_action("Pilih furnitur terlebih dahulu.")

	var details: Dictionary = get_selected_details()
	if details.is_empty():
		return _fail_action("Data furnitur tidak ditemukan.")
	if not bool(details.get("is_unlocked", false)):
		return _fail_action("Furnitur ini belum tersedia pada level bisnis sekarang.")
	if int(details.get("available_count", 0)) <= 0:
		return _fail_action("Belum ada stok furnitur yang siap dipasang.")

	var furniture_id: String = _selected_furniture_id
	placement_requested.emit(furniture_id)
	close_panel()
	return true


func _build_confirmation_snapshot(
	furniture_id: String,
	quantity: int,
	details: Dictionary,
	preview: Dictionary
) -> Dictionary:
	var total_cost: int = int(preview.get("total_cost", 0))
	var balance_before: int = GameState.get_money()
	return {
		"furniture_id": furniture_id,
		"display_name": str(details.get("display_name", furniture_id)),
		"description": str(details.get("description", "")),
		"icon": details.get("icon") as Texture2D,
		"quantity": quantity,
		"unit_cost": int(details.get("purchase_cost", 0)),
		"total_cost": total_cost,
		"balance_before": balance_before,
		"balance_after": maxi(0, balance_before - total_cost)
	}


func _refresh_confirmation_dialog(preview_override: Dictionary = {}) -> void:
	if not is_instance_valid(_confirmation_layer) or _pending_confirmation.is_empty():
		return

	_confirmation_title.text = str(
		_pending_confirmation.get("display_name", "Nama Perabot")
	)
	_confirmation_description.text = str(
		_pending_confirmation.get("description", "")
	)
	_confirmation_icon.texture = (
		_pending_confirmation.get("icon") as Texture2D
	)
	_confirmation_icon.visible = _confirmation_icon.texture != null
	_confirmation_quantity.text = str(
		_pending_confirmation.get("quantity", 0)
	) + " unit"
	_confirmation_unit_price.text = CurrencyFormatter.format_rupiah(
		int(_pending_confirmation.get("unit_cost", 0))
	)
	_confirmation_total.text = CurrencyFormatter.format_rupiah(
		int(_pending_confirmation.get("total_cost", 0))
	)
	_confirmation_balance_before.text = CurrencyFormatter.format_rupiah(
		int(_pending_confirmation.get("balance_before", 0))
	)
	_confirmation_balance_after.text = CurrencyFormatter.format_rupiah(
		int(_pending_confirmation.get("balance_after", 0))
	)
	_confirmation_feedback_label.text = _confirmation_feedback
	_confirmation_feedback_label.visible = not _confirmation_feedback.is_empty()

	var purchase_allowed: bool = true
	if not preview_override.is_empty():
		purchase_allowed = bool(preview_override.get("can_purchase", false))
	_confirmation_button.disabled = not purchase_allowed
	if purchase_allowed:
		_confirmation_button.text = "KONFIRMASI BELI"
	else:
		_confirmation_button.text = "TIDAK DAPAT DIBELI"


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.035, 0.022, 0.014, 0.82)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(_on_backdrop_input)
	add_child(backdrop)

	var frame := PanelContainer.new()
	frame.name = "FurnitureStoreFrame"
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.offset_left = -530.0
	frame.offset_top = -300.0
	frame.offset_right = 530.0
	frame.offset_bottom = 300.0
	frame.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_WOOD, COLOR_GOLD, 4, 3, 10)
	)
	add_child(frame)

	var outer_margin := MarginContainer.new()
	outer_margin.add_theme_constant_override("margin_left", 8)
	outer_margin.add_theme_constant_override("margin_right", 8)
	outer_margin.add_theme_constant_override("margin_top", 8)
	outer_margin.add_theme_constant_override("margin_bottom", 8)
	frame.add_child(outer_margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	outer_margin.add_child(column)

	_build_header(column)
	_build_body(column)
	_build_footer(column)
	_build_purchase_confirmation()


func _build_purchase_confirmation() -> void:
	_confirmation_layer = Control.new()
	_confirmation_layer.name = "PurchaseConfirmationLayer"
	_confirmation_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirmation_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirmation_layer.z_index = 20
	_confirmation_layer.hide()
	add_child(_confirmation_layer)

	var shade := ColorRect.new()
	shade.name = "ConfirmationBackdrop"
	shade.color = Color(0.035, 0.022, 0.014, 0.74)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(_on_confirmation_backdrop_input)
	_confirmation_layer.add_child(shade)

	var center := CenterContainer.new()
	center.name = "ConfirmationCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_confirmation_layer.add_child(center)

	var frame := PanelContainer.new()
	frame.name = "PurchaseConfirmationFrame"
	frame.custom_minimum_size = Vector2(430, 0)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_INK, COLOR_GOLD, 3, 4, 10)
	)
	center.add_child(frame)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	frame.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	column.add_child(_make_label(
		"KONFIRMASI PEMBELIAN",
		16,
		COLOR_GOLD,
		HORIZONTAL_ALIGNMENT_CENTER
	))
	column.add_child(_make_label(
		"Pastikan jumlah dan total pembayaran sudah benar.",
		9,
		COLOR_PAPER_DARK,
		HORIZONTAL_ALIGNMENT_CENTER
	))

	var item_panel := PanelContainer.new()
	item_panel.name = "ConfirmationItemPanel"
	item_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD_LIGHT, 1, 3, 6)
	)
	column.add_child(item_panel)

	var item_row := HBoxContainer.new()
	item_row.name = "ItemRow"
	item_row.add_theme_constant_override("separation", 10)
	item_panel.add_child(item_row)

	_confirmation_icon = TextureRect.new()
	_confirmation_icon.name = "ItemIcon"
	_confirmation_icon.custom_minimum_size = Vector2(76, 76)
	_confirmation_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_confirmation_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_confirmation_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_confirmation_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_confirmation_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_row.add_child(_confirmation_icon)

	var item_copy := VBoxContainer.new()
	item_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item_copy.alignment = BoxContainer.ALIGNMENT_CENTER
	item_copy.add_theme_constant_override("separation", 3)
	item_row.add_child(item_copy)

	_confirmation_title = _make_label("Nama Perabot", 13, COLOR_INK)
	_confirmation_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item_copy.add_child(_confirmation_title)
	_confirmation_description = _make_label("Detail perabot", 9, COLOR_MUTED)
	_confirmation_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item_copy.add_child(_confirmation_description)

	var divider := HSeparator.new()
	column.add_child(divider)

	_confirmation_quantity = _add_info_row(column, "Jumlah")
	_confirmation_unit_price = _add_info_row(column, "Harga satuan")
	_confirmation_total = _add_info_row(column, "Total pembayaran")
	_confirmation_balance_before = _add_info_row(column, "Saldo sebelum")
	_confirmation_balance_after = _add_info_row(column, "Saldo setelah")
	_confirmation_total.add_theme_color_override("font_color", COLOR_GREEN)

	_confirmation_feedback_label = _make_label("", 9, COLOR_RED)
	_confirmation_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirmation_feedback_label.custom_minimum_size = Vector2(0, 28)
	column.add_child(_confirmation_feedback_label)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 8)
	column.add_child(button_row)

	var cancel_button := _make_button(
		"BATAL", Vector2(0, 38), COLOR_WOOD_LIGHT
	)
	cancel_button.name = "CancelPurchaseButton"
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.pressed.connect(cancel_purchase_confirmation)
	button_row.add_child(cancel_button)

	_confirmation_button = _make_button(
		"KONFIRMASI BELI", Vector2(0, 38), COLOR_GREEN
	)
	_confirmation_button.name = "ConfirmPurchaseButton"
	_confirmation_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirmation_button.pressed.connect(confirm_purchase)
	button_row.add_child(_confirmation_button)


func _build_header(parent: VBoxContainer) -> void:
	var header := PanelContainer.new()
	header.custom_minimum_size = Vector2(0, 48)
	header.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_INK, COLOR_GOLD, 2, 2, 8)
	)
	parent.add_child(header)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	header.add_child(row)

	var title_column := VBoxContainer.new()
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_column.add_theme_constant_override("separation", 0)
	row.add_child(title_column)

	title_column.add_child(_make_label(
		"PADEPOKAN PERABOT NUSANTARA",
		17,
		COLOR_GOLD
	))
	title_column.add_child(_make_label(
		"Perlengkapan untuk membangun restoran impianmu",
		9,
		COLOR_PAPER_DARK
	))

	_balance_label = _make_label(
		CurrencyFormatter.format_rupiah(GameState.get_money()),
		14,
		COLOR_PAPER,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	_balance_label.custom_minimum_size = Vector2(150, 0)
	row.add_child(_balance_label)

	var close_button := _make_button("X", Vector2(32, 30), COLOR_RED)
	close_button.add_theme_color_override("font_color", COLOR_PAPER)
	close_button.pressed.connect(close_panel)
	row.add_child(close_button)


func _build_body(parent: VBoxContainer) -> void:
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	parent.add_child(body)

	var catalog_panel := PanelContainer.new()
	catalog_panel.custom_minimum_size = Vector2(630, 0)
	catalog_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	catalog_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 2, 2, 7)
	)
	body.add_child(catalog_panel)
	_build_catalog_area(catalog_panel)

	var detail_panel := PanelContainer.new()
	detail_panel.custom_minimum_size = Vector2(350, 0)
	detail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_GOLD, 2, 2, 7)
	)
	body.add_child(detail_panel)
	_build_detail_area(detail_panel)


func _build_catalog_area(parent: PanelContainer) -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 5)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	parent.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	margin.add_child(column)

	var heading_row := HBoxContainer.new()
	heading_row.add_child(_make_label("KOLEKSI PERABOT", 12, COLOR_TEXT))
	column.add_child(heading_row)

	var category_row := HBoxContainer.new()
	category_row.add_theme_constant_override("separation", 4)
	column.add_child(category_row)
	_add_category_button(category_row, "all")
	_add_category_button(category_row, "dining_table")
	_add_category_button(category_row, "chair")
	_add_category_button(category_row, "decoration")
	_add_category_button(category_row, "lighting")

	_search_input = LineEdit.new()
	_search_input.placeholder_text = "Cari meja, kursi, tanaman, lampu..."
	_search_input.custom_minimum_size = Vector2(0, 30)
	_search_input.add_theme_font_size_override("font_size", 11)
	_search_input.add_theme_color_override("font_color", COLOR_TEXT)
	_search_input.add_theme_color_override("font_placeholder_color", COLOR_MUTED)
	_search_input.add_theme_stylebox_override(
		"normal",
		_make_stylebox(Color("#FFF5D9"), COLOR_WOOD_LIGHT, 1, 2, 6)
	)
	_search_input.add_theme_stylebox_override(
		"focus",
		_make_stylebox(Color("#FFF9E8"), COLOR_GOLD, 2, 2, 6)
	)
	_search_input.text_changed.connect(set_search_query)
	column.add_child(_search_input)

	_count_label = _make_label("0 PERABOT", 9, COLOR_MUTED)
	column.add_child(_count_label)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	_grid = GridContainer.new()
	_grid.name = "FurnitureGrid"
	_grid.columns = 3
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_grid)


func _add_category_button(parent: HBoxContainer, category: String) -> void:
	var button := _make_button(
		str(CATEGORY_LABELS.get(category, category.to_upper())),
		Vector2(0, 28),
		COLOR_WOOD_LIGHT
	)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 9)
	button.pressed.connect(set_category_filter.bind(category))
	_category_buttons[category] = button
	parent.add_child(button)


func _build_detail_area(parent: PanelContainer) -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	parent.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	margin.add_child(column)

	var detail_heading_row := HBoxContainer.new()
	detail_heading_row.add_theme_constant_override("separation", 5)
	column.add_child(detail_heading_row)

	_detail_category = _make_label("PILIHAN PERABOT", 9, COLOR_MUTED)
	_detail_category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_heading_row.add_child(_detail_category)

	_detail_status = _make_label("", 8, COLOR_GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	detail_heading_row.add_child(_detail_status)

	_detail_title = _make_label("Pilih Perabot", 17, COLOR_TEXT)
	_detail_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_detail_title)

	var preview_panel := PanelContainer.new()
	preview_panel.custom_minimum_size = Vector2(0, 92)
	preview_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(Color("#E4CF9F"), COLOR_WOOD_LIGHT, 2, 2, 4)
	)
	column.add_child(preview_panel)

	var preview_center := CenterContainer.new()
	preview_panel.add_child(preview_center)

	var preview_stack := VBoxContainer.new()
	preview_stack.add_theme_constant_override("separation", 2)
	preview_stack.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_center.add_child(preview_stack)

	_preview_texture = TextureRect.new()
	_preview_texture.custom_minimum_size = Vector2(132, 82)
	_preview_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_preview_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_texture.visible = false
	preview_stack.add_child(_preview_texture)

	_preview_placeholder = _make_label(
		"MEJA",
		22,
		COLOR_INK,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	preview_stack.add_child(_preview_placeholder)

	_detail_description = _make_label(
		"Pilih perabot untuk melihat detail.",
		10,
		COLOR_MUTED
	)
	_detail_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_description.custom_minimum_size = Vector2(0, 28)
	column.add_child(_detail_description)

	_detail_tags = HFlowContainer.new()
	_detail_tags.name = "DetailStyleTags"
	_detail_tags.add_theme_constant_override("h_separation", 4)
	_detail_tags.add_theme_constant_override("v_separation", 3)
	_detail_tags.custom_minimum_size = Vector2(0, 16)
	column.add_child(_detail_tags)

	_detail_price = _add_info_row(column, "Harga beli")
	_detail_resale = _add_info_row(column, "Estimasi jual kembali")
	_detail_max_owned = _add_info_row(column, "Batas kepemilikan")
	_detail_footprint = _add_info_row(column, "Ukuran grid")
	_detail_seating = _add_info_row(column, "Kapasitas kursi")
	_detail_level = _add_info_row(column, "Level tersedia")
	_detail_owned = _add_info_row(column, "Dimiliki")
	_detail_placed = _add_info_row(column, "Terpasang")
	_detail_available = _add_info_row(column, "Stok tersedia")

	var separator := HSeparator.new()
	column.add_child(separator)

	column.add_child(_make_label("JUMLAH PEMBELIAN", 9, COLOR_MUTED))

	var quantity_row := HBoxContainer.new()
	quantity_row.add_theme_constant_override("separation", 8)
	column.add_child(quantity_row)

	var minus_button := _make_button("-", Vector2(38, 30), COLOR_WOOD_LIGHT)
	minus_button.pressed.connect(_decrease_purchase_quantity)
	quantity_row.add_child(minus_button)

	_quantity_label = _make_label("1", 14, COLOR_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_quantity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quantity_row.add_child(_quantity_label)

	var plus_button := _make_button("+", Vector2(38, 30), COLOR_WOOD_LIGHT)
	plus_button.pressed.connect(_increase_purchase_quantity)
	quantity_row.add_child(plus_button)

	_purchase_total_label = _make_label("Total: Rp 0", 11, COLOR_TEXT)
	column.add_child(_purchase_total_label)

	_feedback_label = _make_label("", 9, COLOR_RED)
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.custom_minimum_size = Vector2(0, 20)
	column.add_child(_feedback_label)

	_purchase_button = _make_button(
		"BELI PERABOT",
		Vector2(0, 34),
		COLOR_GREEN
	)
	_purchase_button.name = "PurchaseButton"
	_purchase_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_purchase_button.add_theme_color_override("font_color", COLOR_PAPER)
	_purchase_button.pressed.connect(request_purchase_confirmation)
	column.add_child(_purchase_button)

	_placement_button = _make_button(
		"PASANG DI RESTORAN",
		Vector2(0, 34),
		COLOR_WOOD
	)
	_placement_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_placement_button.add_theme_color_override("font_color", COLOR_PAPER)
	_placement_button.pressed.connect(request_placement_selected)
	column.add_child(_placement_button)


func _build_footer(parent: VBoxContainer) -> void:
	var footer := PanelContainer.new()
	footer.custom_minimum_size = Vector2(0, 25)
	footer.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_INK, COLOR_GOLD, 1, 2, 5)
	)
	parent.add_child(footer)

	var label := _make_label(
		"RASA NUSANTARA  •  TATA RESTORANMU, CERITAKAN RASANYA",
		9,
		COLOR_GOLD,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	footer.add_child(label)


func _refresh_all() -> void:
	if not is_configured():
		return
	_balance_label.text = CurrencyFormatter.format_rupiah(GameState.get_money())
	_refresh_catalog()
	_refresh_details()


func _refresh_catalog() -> void:
	if not is_instance_valid(_grid):
		return

	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()

	var rows: Array[Dictionary] = _get_filtered_rows()
	_count_label.text = "%d PERABOT DITEMUKAN" % rows.size()

	var selected_is_visible: bool = false
	for row in rows:
		if str(row.get("furniture_id", "")) == _selected_furniture_id:
			selected_is_visible = true
			break
	if not selected_is_visible:
		_selected_furniture_id = (
			str(rows[0].get("furniture_id", "")) if not rows.is_empty() else ""
		)

	for row in rows:
		_grid.add_child(_create_furniture_card(row))

	_refresh_category_button_styles()


func _refresh_details() -> void:
	if not is_instance_valid(_detail_title):
		return

	var details: Dictionary = get_selected_details()
	if details.is_empty():
		_detail_category.text = "PILIHAN PERABOT"
		_detail_status.text = ""
		_detail_title.text = "Tidak ada perabot ditemukan"
		_detail_description.text = "Coba kategori atau kata pencarian lain."
		_clear_container(_detail_tags)
		_detail_price.text = "-"
		_detail_resale.text = "-"
		_detail_max_owned.text = "-"
		_detail_footprint.text = "-"
		_detail_seating.text = "-"
		_detail_level.text = "-"
		_detail_owned.text = "-"
		_detail_placed.text = "-"
		_detail_available.text = "-"
		_preview_texture.visible = false
		_preview_placeholder.visible = false
		_quantity_label.text = "1"
		_purchase_total_label.text = "Total: Rp 0"
		_feedback_label.text = _feedback_text
		_purchase_button.disabled = true
		_placement_button.disabled = true
		return

	var category: String = str(details.get("category", ""))
	_detail_category.text = _get_category_label(category)
	_detail_status.text = _get_item_status(details)
	_detail_status.add_theme_color_override(
		"font_color",
		_get_status_color(details)
	)
	_detail_title.text = str(details.get("display_name", "Perabot"))
	_detail_description.text = str(details.get("description", ""))
	var detail_style_tags: Array = details.get("style_tags", [])
	_refresh_detail_tags(detail_style_tags)
	_detail_price.text = CurrencyFormatter.format_rupiah(
		int(details.get("purchase_cost", 0))
	)
	_detail_resale.text = CurrencyFormatter.format_rupiah(
		int(details.get("resale_value", 0))
	)
	var max_owned_count: int = int(details.get("max_owned_count", 0))
	_detail_max_owned.text = (
		"Tidak terbatas" if max_owned_count <= 0 else str(max_owned_count) + " unit"
	)
	var footprint: Vector2i = details.get("footprint_cells", Vector2i.ONE)
	_detail_footprint.text = "%d × %d petak" % [footprint.x, footprint.y]
	var seating_capacity: int = int(details.get("seating_capacity", 0))
	_detail_seating.text = (
		"%d orang" % seating_capacity if seating_capacity > 0 else "Dekorasi"
	)
	_detail_level.text = "Level %d" % int(details.get("required_business_level", 1))
	_detail_owned.text = str(details.get("owned_count", 0))
	_detail_placed.text = str(details.get("placed_count", 0))
	_detail_available.text = str(details.get("available_count", 0))

	var item_icon: Texture2D = details.get("icon") as Texture2D
	_preview_texture.texture = item_icon
	_preview_texture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_preview_texture.modulate = (
		Color.WHITE if bool(details.get("is_unlocked", false))
		else Color(0.72, 0.68, 0.60, 1.0)
	)
	_preview_texture.visible = item_icon != null
	_preview_placeholder.visible = item_icon == null
	_preview_placeholder.text = _get_category_mark(str(details.get("category", "")))

	_quantity_label.text = str(_purchase_quantity)
	var purchase_preview: Dictionary = get_selected_purchase_preview()
	var total_cost: int = int(purchase_preview.get("total_cost", 0))
	_purchase_total_label.text = "Total: " + CurrencyFormatter.format_rupiah(total_cost)

	_feedback_label.text = _feedback_text
	if not _feedback_text.is_empty():
		_feedback_label.add_theme_color_override("font_color", COLOR_RED)
	else:
		_feedback_label.add_theme_color_override("font_color", COLOR_MUTED)

	var can_purchase: bool = bool(purchase_preview.get("can_purchase", false))
	_purchase_button.disabled = not can_purchase
	_purchase_button.text = (
		"BELI  •  " + CurrencyFormatter.format_rupiah(total_cost)
		if can_purchase
		else _format_reason(str(purchase_preview.get("reason", "")))
	)

	var can_place: bool = (
		bool(details.get("is_unlocked", false))
		and int(details.get("available_count", 0)) > 0
	)
	_placement_button.disabled = not can_place
	if can_place:
		_placement_button.text = "PASANG DI RESTORAN"
	elif bool(details.get("is_unlocked", false)):
		_placement_button.text = "BELUM ADA STOK"
	else:
		_placement_button.text = "TERKUNCI • LEVEL %d" % int(
			details.get("required_business_level", 2)
		)


func _create_furniture_card(details: Dictionary) -> Button:
	var furniture_id: String = str(details.get("furniture_id", ""))
	var selected: bool = furniture_id == _selected_furniture_id
	var category: String = str(details.get("category", "decoration"))
	var unlocked: bool = bool(details.get("is_unlocked", false))
	var owned_count: int = int(details.get("owned_count", 0))
	var available_count: int = int(details.get("available_count", 0))
	var accent: Color = _get_category_accent(category)
	var surface: Color = _get_category_surface(category)

	var button := Button.new()
	button.name = "FurnitureCard_" + furniture_id
	button.set_meta("furniture_id", furniture_id)
	button.custom_minimum_size = Vector2(0, 148)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(
			Color("#F8EDCF") if not selected else Color("#FFF5DB"),
			COLOR_GREEN if selected else COLOR_WOOD_LIGHT,
			2 if selected else 1,
			3,
			5
		)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(Color("#FFF7E2"), COLOR_GOLD, 2, 3, 5)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(Color("#E8D3A7"), COLOR_WOOD, 2, 3, 5)
	)

	var content := VBoxContainer.new()
	content.name = "CardContent"
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 4
	content.offset_right = -4
	content.offset_top = 4
	content.offset_bottom = -4
	content.add_theme_constant_override("separation", 4)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(content)

	# Category and stock status are separated into small readable chips.
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 4)
	top_row.add_child(_make_chip(
		_get_category_mark(category),
		surface,
		accent,
		accent,
		8
	))

	var status_text: String = _get_item_status(details)
	var status_color: Color = _get_status_color(details)
	var status_bg: Color = Color("#F1E2BF")
	if not unlocked:
		status_bg = Color("#F2D8CD")
	elif available_count > 0:
		status_bg = Color("#E2EBD8")
	elif owned_count > 0:
		status_bg = Color("#E9DFC9")
	var status_chip := _make_chip(
		status_text,
		status_bg,
		status_color,
		status_color,
		7
	)
	status_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(status_chip)
	content.add_child(top_row)

	# Illustrated area uses the per-item Texture2D from FurnitureData.
	var artwork_panel := PanelContainer.new()
	artwork_panel.name = "ArtworkPanel"
	artwork_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork_panel.custom_minimum_size = Vector2(0, 66)
	artwork_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	artwork_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(surface, accent, 1, 3, 3)
	)
	content.add_child(artwork_panel)

	var artwork_row := HBoxContainer.new()
	artwork_row.name = "ArtworkRow"
	artwork_row.add_theme_constant_override("separation", 5)
	artwork_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork_panel.add_child(artwork_row)

	var artwork := TextureRect.new()
	artwork.name = "Artwork"
	artwork.custom_minimum_size = Vector2(58, 58)
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	artwork.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var item_icon: Texture2D = details.get("icon") as Texture2D
	artwork.texture = item_icon
	artwork.modulate = (
		Color.WHITE if unlocked else Color(0.72, 0.68, 0.60, 1.0)
	)
	artwork.visible = item_icon != null
	artwork_row.add_child(artwork)

	if item_icon == null:
		var artwork_fallback := _make_label(
			_get_category_mark(category),
			12,
			accent,
			HORIZONTAL_ALIGNMENT_CENTER
		)
		artwork_fallback.name = "ArtworkFallback"
		artwork_fallback.custom_minimum_size = Vector2(58, 58)
		artwork_row.add_child(artwork_fallback)

	var item_copy := VBoxContainer.new()
	item_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item_copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	item_copy.add_theme_constant_override("separation", 2)
	item_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork_row.add_child(item_copy)

	var title := _make_label(
		str(details.get("display_name", "Perabot")),
		10,
		COLOR_INK
	)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(0, 26)
	item_copy.add_child(title)

	var description := _make_label(
		str(details.get("description", "")),
		8,
		COLOR_MUTED
	)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size = Vector2(0, 25)
	description.max_lines_visible = 2
	item_copy.add_child(description)

	# Price, footprint, and capacity remain visible without opening the detail pane.
	var stats_row := HBoxContainer.new()
	stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_row.add_theme_constant_override("separation", 4)
	var cost := _make_label(
		CurrencyFormatter.format_rupiah(int(details.get("purchase_cost", 0))),
		9,
		COLOR_GREEN
	)
	cost.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_row.add_child(cost)
	var footprint: Vector2i = details.get("footprint_cells", Vector2i.ONE)
	stats_row.add_child(_make_label(
		"%d×%d" % [footprint.x, footprint.y],
		8,
		COLOR_MUTED,
		HORIZONTAL_ALIGNMENT_RIGHT
	))
	var seating_capacity: int = int(details.get("seating_capacity", 0))
	if seating_capacity > 0:
		stats_row.add_child(_make_label(
			"%d kursi" % seating_capacity,
			8,
			COLOR_WOOD,
			HORIZONTAL_ALIGNMENT_RIGHT
		))
	content.add_child(stats_row)

	var tags: Array = details.get("style_tags", [])
	if not tags.is_empty():
		var tag_row := HFlowContainer.new()
		tag_row.name = "StyleTags"
		tag_row.add_theme_constant_override("h_separation", 3)
		tag_row.add_theme_constant_override("v_separation", 2)
		tag_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for index in mini(tags.size(), 2):
			tag_row.add_child(_make_chip(
				_format_style_tag(str(tags[index])),
				Color("#EDE2C7"),
				COLOR_MUTED,
				Color("#C9B58A"),
				7
			))
		content.add_child(tag_row)

	button.pressed.connect(select_furniture.bind(furniture_id))
	return button


func _get_filtered_rows() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_configured():
		return result

	var rows: Array[Dictionary] = _controller.get_inventory_rows(
		"" if _category_filter == "all" else _category_filter
	)
	var query: String = _search_query.to_lower()
	for row in rows:
		if query.is_empty():
			result.append(row)
			continue
		var searchable: String = (
			str(row.get("display_name", ""))
			+ " " + str(row.get("furniture_id", ""))
			+ " " + str(row.get("description", ""))
		).to_lower()
		if query in searchable:
			result.append(row)
	return result


func _refresh_detail_tags(tags: Array) -> void:
	if not is_instance_valid(_detail_tags):
		return
	_clear_container(_detail_tags)
	for index in mini(tags.size(), 3):
		_detail_tags.add_child(_make_chip(
			_format_style_tag(str(tags[index])),
			Color("#EDE2C7"),
			COLOR_WOOD,
			Color("#C9B58A"),
			8
		))


func _clear_container(container: Node) -> void:
	if not is_instance_valid(container):
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _make_chip(
	text_value: String,
	background: Color,
	foreground: Color,
	border: Color,
	font_size: int = 8
) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override(
		"panel",
		_make_stylebox(background, border, 1, 3, 3)
	)
	var label := _make_label(
		text_value,
		font_size,
		foreground,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	chip.add_child(label)
	return chip


func _get_category_accent(category: String) -> Color:
	match category:
		"dining_table":
			return Color("#9C663A")
		"chair":
			return Color("#80543A")
		"decoration":
			return Color("#668653")
		"lighting":
			return Color("#B58A38")
		_:
			return COLOR_WOOD_LIGHT


func _get_category_surface(category: String) -> Color:
	match category:
		"dining_table":
			return Color("#EAD5AF")
		"chair":
			return Color("#E7D4C1")
		"decoration":
			return Color("#E1E8D7")
		"lighting":
			return Color("#F1E5BF")
		_:
			return Color("#E4D0A5")


func _get_item_status(details: Dictionary) -> String:
	if not bool(details.get("is_unlocked", false)):
		return "LEVEL %d" % int(details.get("required_business_level", 2))
	var available_count: int = int(details.get("available_count", 0))
	var owned_count: int = int(details.get("owned_count", 0))
	if available_count > 0:
		return "STOK %d" % available_count
	if owned_count > 0:
		return "TERPASANG"
	return "BELUM DIMILIKI"


func _get_status_color(details: Dictionary) -> Color:
	if not bool(details.get("is_unlocked", false)):
		return COLOR_RED
	if int(details.get("available_count", 0)) > 0:
		return COLOR_GREEN
	if int(details.get("owned_count", 0)) > 0:
		return COLOR_TEXT
	return COLOR_MUTED


func _format_style_tag(tag: String) -> String:
	match tag:
		"wood":
			return "KAYU"
		"nusantara":
			return "NUSANTARA"
		"compact":
			return "RINGKAS"
		"dining":
			return "MAKAN"
		"seating":
			return "DUDUK"
		"greenery":
			return "TANAMAN"
		"decoration":
			return "HIASAN"
		"lighting":
			return "LAMPU"
		"warm":
			return "HANGAT"
		"interior":
			return "INTERIOR"
		_:
			return tag.replace("_", " ").to_upper()


func _refresh_category_button_styles() -> void:
	for category in _category_buttons:
		var button: Button = _category_buttons[category] as Button
		var selected: bool = category == _category_filter
		button.add_theme_stylebox_override(
			"normal",
			_make_stylebox(
				COLOR_GREEN if selected else COLOR_WOOD_LIGHT,
				COLOR_GOLD if selected else COLOR_WOOD,
				2 if selected else 1,
				2,
				3
			)
		)
		button.add_theme_color_override(
			"font_color",
			COLOR_PAPER if selected else COLOR_INK
		)


func _decrease_purchase_quantity() -> void:
	set_purchase_quantity(_purchase_quantity - 1)


func _increase_purchase_quantity() -> void:
	set_purchase_quantity(_purchase_quantity + 1)


func _add_info_row(parent: VBoxContainer, caption: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	var key_label := _make_label(caption, 9, COLOR_MUTED)
	key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key_label)
	var value_label := _make_label(
		"-",
		9,
		COLOR_TEXT,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	row.add_child(value_label)
	parent.add_child(row)
	return value_label


func _make_label(
	value: String,
	font_size: int,
	font_color: Color,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(
	value: String,
	minimum_size: Vector2,
	background: Color
) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 10)
	button.add_theme_color_override("font_color", COLOR_PAPER)
	button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(background, COLOR_GOLD, 1, 2, 5)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(COLOR_GREEN_LIGHT, COLOR_GOLD, 2, 2, 5)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(COLOR_INK, COLOR_GOLD, 2, 2, 5)
	)
	button.add_theme_stylebox_override(
		"disabled",
		_make_stylebox(Color("#A99D80"), COLOR_WOOD_LIGHT, 1, 2, 5)
	)
	return button


func _make_stylebox(
	background: Color,
	border: Color,
	border_width: int,
	corner_radius: int,
	content_margin: float
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(corner_radius)
	style.content_margin_left = content_margin
	style.content_margin_right = content_margin
	style.content_margin_top = content_margin
	style.content_margin_bottom = content_margin
	return style


func _get_category_label(category: String) -> String:
	match category:
		"dining_table":
			return "MEJA MAKAN"
		"chair":
			return "TEMPAT DUDUK"
		"decoration":
			return "DEKORASI"
		"lighting":
			return "PENCAHAYAAN"
		_:
			return "PERABOT"


func _get_category_mark(category: String) -> String:
	match category:
		"dining_table":
			return "MEJA"
		"chair":
			return "KURSI"
		"decoration":
			return "HIASAN"
		"lighting":
			return "LAMPU"
		_:
			return "RN"


func _format_reason(reason: String) -> String:
	match reason:
		"business_level_requirement_not_met":
			return "Terkunci sampai level bisnis berikutnya."
		"insufficient_funds":
			return "Uang belum mencukupi."
		"maximum_owned_count_reached":
			return "Batas kepemilikan sudah tercapai."
		"invalid_purchase_quantity":
			return "Jumlah pembelian tidak valid."
		"unknown_furniture_id":
			return "Data perabot tidak ditemukan."
		"purchase_system_not_initialized":
			return "Toko belum siap digunakan."
		"no_furniture_selected":
			return "Pilih perabot terlebih dahulu."
		_:
			return reason.replace("_", " ").to_upper() if not reason.is_empty() else "Aksi tidak dapat dilakukan."



func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and event.keycode == KEY_ESCAPE
	):
		if is_purchase_confirmation_open():
			cancel_purchase_confirmation()
		else:
			close_panel()
		get_viewport().set_input_as_handled()


func _on_backdrop_input(event: InputEvent) -> void:
	if (
		event is InputEventMouseButton
		and event.button_index == MOUSE_BUTTON_LEFT
		and event.pressed
	):
		close_panel()


func _on_confirmation_backdrop_input(event: InputEvent) -> void:
	if (
		event is InputEventMouseButton
		and event.button_index == MOUSE_BUTTON_LEFT
		and event.pressed
	):
		cancel_purchase_confirmation()


func _on_money_changed(_new_balance: int) -> void:
	_refresh_all()
	if not is_purchase_confirmation_open() or not is_configured():
		return

	var furniture_id: String = str(_pending_confirmation.get("furniture_id", ""))
	var quantity: int = int(_pending_confirmation.get("quantity", 0))
	if furniture_id.is_empty() or quantity <= 0:
		return

	var preview: Dictionary = _controller.get_purchase_preview(furniture_id, quantity)
	if bool(preview.get("can_purchase", false)):
		var details: Dictionary = _controller.get_furniture_details(furniture_id)
		_pending_confirmation = _build_confirmation_snapshot(
			furniture_id, quantity, details, preview
		)
		_confirmation_feedback = (
			"Saldo berubah. Periksa kembali total pembayaran."
		)
	else:
		_confirmation_feedback = _format_reason(
			str(preview.get("reason", "purchase_rejected"))
		)
	_refresh_confirmation_dialog(preview)


func _on_inventory_changed(
	_furniture_id: String,
	_total_owned_count: int,
	_placed_count: int,
	_available_count: int
) -> void:
	_refresh_all()


func _on_purchase_completed(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	remaining_balance: int,
	_new_owned_count: int
) -> void:
	var details: Dictionary = _controller.get_furniture_details(furniture_id)
	var display_name: String = str(details.get("display_name", furniture_id))
	_feedback_text = "Berhasil membeli %d × %s." % [quantity, display_name]
	purchase_succeeded.emit(
		furniture_id,
		quantity,
		total_cost,
		remaining_balance
	)
	_refresh_all()


func _on_purchase_rejected(_furniture_id: String, reason: String) -> void:
	_feedback_text = _format_reason(reason)
	if is_purchase_confirmation_open():
		_confirmation_feedback = _feedback_text
		_refresh_confirmation_dialog()
	action_failed.emit(reason)
	_refresh_all()


func _fail_action(message: String) -> bool:
	_feedback_text = message
	if is_instance_valid(_feedback_label):
		_feedback_label.text = message
	action_failed.emit(message)
	return false
