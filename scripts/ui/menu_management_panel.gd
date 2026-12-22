
class_name MenuManagementPanel
extends Control

# Signals
signal close_requested
signal recipe_unlocked(product_id: String)

# Nusantara book palette
const COLOR_INK := Color("#493023")
const COLOR_WOOD := Color("#65432D")
const COLOR_WOOD_LIGHT := Color("#95683D")
const COLOR_GOLD := Color("#D6B477")
const COLOR_PAPER := Color("#F1E2BF")
const COLOR_PAPER_DARK := Color("#E4D0A5")
const COLOR_TEXT := Color("#563D2B")
const COLOR_MUTED := Color("#927654")
const COLOR_GREEN := Color("#667B4D")
const COLOR_RED := Color("#A54D3C")

# Data dependencies
var _catalog: ProductCatalog
var _unlock_system: ProductUnlockSystem
var _menu_system: ProductMenuSystem

# Runtime UI state
var _selected_product_id: String = ""
var _category_filter: String = "all"
var _region_filter: String = "all"
var _search_query: String = ""
var _feedback_text: String = ""

# UI references
var _grid: GridContainer
var _search_input: LineEdit
var _region_filter_button: OptionButton
var _count_label: Label
var _balance_label: Label

var _detail_title: Label
var _detail_category: Label
var _detail_mark: Label
var _detail_icon: TextureRect
var _detail_description: Label
var _detail_price_value: Label
var _detail_duration_value: Label
var _detail_station_value: Label
var _detail_level_value: Label
var _detail_status: Label

var _unlock_button: Button

var _category_buttons: Dictionary = {}

var _active_button: Button

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100

	_build_interface()

	hide()


# --------------------------------------------------
# Configuration
# --------------------------------------------------

func configure(
	catalog: ProductCatalog,
	unlock_system: ProductUnlockSystem,
	menu_system: ProductMenuSystem
) -> bool:

	if (
		_catalog != null
		or catalog == null
		or unlock_system == null
		or menu_system == null
	):
		return false

	if not catalog.is_valid():
		return false

	if not unlock_system.is_initialized():
		return false

	if not menu_system.is_initialized():
		return false

	_catalog = catalog
	_unlock_system = unlock_system
	_menu_system = menu_system

	if not _unlock_system.product_unlocked.is_connected(
		_on_product_unlocked
	):
		_unlock_system.product_unlocked.connect(
			_on_product_unlocked
		)

	if not _unlock_system.unlock_rejected.is_connected(
		_on_unlock_rejected
	):
		_unlock_system.unlock_rejected.connect(
			_on_unlock_rejected
		)

	if not _menu_system.menu_changed.is_connected(
		_on_menu_changed
	):
		_menu_system.menu_changed.connect(
			_on_menu_changed
		)

	if not GameState.money_changed.is_connected(
		_on_money_changed
	):
		GameState.money_changed.connect(
			_on_money_changed
		)

	var starting_products: Array[ProductData] = (
		_catalog.get_starting_products()
	)

	if not starting_products.is_empty():
		_selected_product_id = (
			starting_products[0].product_id
		)

	_refresh_all()

	return true

# --------------------------------------------------
# Public API
# --------------------------------------------------

func open_panel() -> void:
	if _catalog == null or _unlock_system == null:
		return

	_refresh_all()
	show()


func close_panel() -> void:
	if not visible:
		return

	hide()
	close_requested.emit()


func set_category_filter(category: String) -> bool:
	if category not in ["all", "drink", "food", "snack"]:
		return false

	_category_filter = category

	_apply_filter_state()

	return true


func set_region_filter(region_group: String) -> bool:
	if not ProductCatalog.is_valid_region_group(region_group):
		return false

	_region_filter = region_group
	_sync_region_filter_button()
	_apply_filter_state()

	return true


func get_region_filter() -> String:
	return _region_filter


func set_search_query(query: String) -> void:
	_search_query = query.strip_edges()

	if (
		is_instance_valid(_search_input)
		and _search_input.text != _search_query
	):
		_search_input.text = _search_query

	_apply_filter_state()


func select_product(product_id: String) -> bool:
	if _catalog == null:
		return false

	if not _catalog.has_product(product_id):
		return false

	_selected_product_id = product_id
	_feedback_text = ""

	_refresh_all()

	return true


func get_selected_product_id() -> String:
	return _selected_product_id


func get_visible_product_count() -> int:
	return _get_filtered_products().size()


# --------------------------------------------------
# Main interface construction
# --------------------------------------------------

func _build_interface() -> void:
	# Darkened background.
	var backdrop := ColorRect.new()

	backdrop.name = "Backdrop"
	backdrop.color = Color(0.04, 0.025, 0.015, 0.78)

	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP

	backdrop.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	backdrop.gui_input.connect(
		_on_backdrop_input
	)

	add_child(backdrop)

	# Main wooden book frame.
	var book := PanelContainer.new()

	book.name = "MenuBook"

	book.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	book.offset_left = 32.0
	book.offset_top = 24.0
	book.offset_right = -32.0
	book.offset_bottom = -24.0

	book.add_theme_stylebox_override(
		"panel",
		_make_stylebox(
			COLOR_WOOD,
			COLOR_GOLD,
			4,
			7
		)
	)

	add_child(book)

	# Inner paper margin.
	var margin := MarginContainer.new()

	for side in [
		"left",
		"right",
		"top",
		"bottom"
	]:
		margin.add_theme_constant_override(
			"margin_" + side,
			7
		)

	book.add_child(margin)

	var main_column := VBoxContainer.new()

	main_column.add_theme_constant_override(
		"separation",
		5
	)

	margin.add_child(main_column)

	_build_header(main_column)
	_build_body(main_column)
	_build_footer(main_column)


# --------------------------------------------------
# Header
# --------------------------------------------------

func _build_header(parent: VBoxContainer) -> void:
	var header := PanelContainer.new()

	header.custom_minimum_size = Vector2(0, 32)

	header.add_theme_stylebox_override(
		"panel",
		_make_stylebox(
			COLOR_INK,
			COLOR_GOLD,
			2,
			5
		)
	)

	parent.add_child(header)

	var row := HBoxContainer.new()

	row.add_theme_constant_override(
		"separation",
		7
	)

	header.add_child(row)

	var heading := _make_label(
		"BUKU MENU NUSANTARA",
		15,
		COLOR_GOLD
	)

	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	row.add_child(heading)

	_balance_label = _make_label(
		"Rp 0",
		12,
		COLOR_PAPER
	)

	row.add_child(_balance_label)

	var close_button := _make_button(
		"X",
		Vector2(27, 25)
	)

	close_button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(
			COLOR_RED,
			COLOR_GOLD,
			1,
			2
		)
	)

	close_button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(
			Color("#BF6650"),
			COLOR_GOLD,
			1,
			2
		)
	)

	close_button.pressed.connect(close_panel)

	row.add_child(close_button)


# --------------------------------------------------
# Main book body
# --------------------------------------------------

func _build_body(parent: VBoxContainer) -> void:
	var body := HBoxContainer.new()

	body.size_flags_vertical = Control.SIZE_EXPAND_FILL

	body.add_theme_constant_override(
		"separation",
		6
	)

	parent.add_child(body)

	# Left recipe collection.
	var left_panel := PanelContainer.new()

	left_panel.custom_minimum_size = Vector2(560, 0)
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_stretch_ratio = 1.8

	left_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(
			COLOR_PAPER_DARK,
			COLOR_WOOD_LIGHT,
			2,
			4
		)
	)

	body.add_child(left_panel)

	_build_collection_page(left_panel)

	# Right product detail.
	var right_panel := PanelContainer.new()

	right_panel.custom_minimum_size = Vector2(320, 0)

	right_panel.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	right_panel.size_flags_vertical = (
		Control.SIZE_EXPAND_FILL
	)

	right_panel.size_flags_stretch_ratio = 1.0

	right_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(
			COLOR_PAPER,
			COLOR_GOLD,
			2,
			4
		)
	)

	body.add_child(right_panel)

	_build_detail_page(right_panel)


# --------------------------------------------------
# Left page: categories and recipe collection
# --------------------------------------------------

func _build_collection_page(parent: PanelContainer) -> void:
	var margin := MarginContainer.new()

	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override(
			"margin_" + side,
			5
		)

	parent.add_child(margin)

	var column := VBoxContainer.new()

	column.add_theme_constant_override(
		"separation",
		4
	)

	margin.add_child(column)

	var heading := _make_label(
		"KOLEKSI RESEP",
		11,
		COLOR_TEXT
	)

	column.add_child(heading)

	# Category tabs.
	var categories := HBoxContainer.new()

	categories.add_theme_constant_override(
		"separation",
		4
	)

	column.add_child(categories)

	_add_category_button(
		categories,
		"all",
		"SEMUA"
	)

	_add_category_button(
		categories,
		"drink",
		"MINUMAN"
	)

	_add_category_button(
		categories,
		"food",
		"MAKANAN"
	)

	_add_category_button(
		categories,
		"snack",
		"JAJANAN"
	)

	# Broad culinary region filter. The ProductCatalog owns the mapping
	# from detailed product regions to these display groups.
	var region_row := HBoxContainer.new()
	region_row.add_theme_constant_override("separation", 6)
	column.add_child(region_row)

	var region_label := _make_label(
		"ASAL KULINER",
		9,
		COLOR_MUTED
	)
	region_label.custom_minimum_size = Vector2(82, 0)
	region_row.add_child(region_label)

	_region_filter_button = OptionButton.new()
	_region_filter_button.name = "RegionFilterButton"
	_region_filter_button.custom_minimum_size = Vector2(0, 26)
	_region_filter_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)
	_region_filter_button.add_theme_font_size_override(
		"font_size",
		9
	)
	_region_filter_button.add_theme_color_override(
		"font_color",
		COLOR_TEXT
	)
	_region_filter_button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD_LIGHT, 1, 3)
	)
	_region_filter_button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_GOLD, 1, 3)
	)
	_region_filter_button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_GOLD, 1, 3)
	)

	var region_popup: PopupMenu = _region_filter_button.get_popup()
	region_popup.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_GOLD, 1, 3)
	)
	region_popup.add_theme_color_override(
		"font_color",
		COLOR_TEXT
	)
	region_popup.add_theme_color_override(
		"font_hover_color",
		COLOR_PAPER
	)

	for option in ProductCatalog.get_region_group_options():
		_region_filter_button.add_item(str(option["label"]))
		_region_filter_button.set_item_metadata(
			_region_filter_button.item_count - 1,
			str(option["id"])
		)

	_region_filter_button.item_selected.connect(
		_on_region_filter_selected
	)
	region_row.add_child(_region_filter_button)

	# Search field.
	_search_input = LineEdit.new()

	_search_input.placeholder_text = (
		"Cari menu, ID, atau daerah asal..."
	)

	_search_input.custom_minimum_size = Vector2(0, 27)

	_search_input.add_theme_font_size_override(
		"font_size",
		10
	)

	_search_input.add_theme_color_override(
		"font_color",
		COLOR_TEXT
	)

	_search_input.add_theme_color_override(
		"font_placeholder_color",
		COLOR_MUTED
	)

	_search_input.add_theme_stylebox_override(
		"normal",
		_make_stylebox(
			Color("#F8EDCF"),
			COLOR_WOOD_LIGHT,
			1,
			5
		)
	)

	_search_input.add_theme_stylebox_override(
		"focus",
		_make_stylebox(
			Color("#FFF5DA"),
			COLOR_GOLD,
			2,
			5
		)
	)

	_search_input.text_changed.connect(
		_on_search_text_changed
	)

	column.add_child(_search_input)

	# Result counter.
	_count_label = _make_label(
		"0 RESEP DITEMUKAN",
		9,
		COLOR_MUTED
	)

	column.add_child(_count_label)

	# Scrollable recipe collection.
	var scroll := ScrollContainer.new()

	scroll.size_flags_vertical = (
		Control.SIZE_EXPAND_FILL
	)

	scroll.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	scroll.horizontal_scroll_mode = (
		ScrollContainer.SCROLL_MODE_DISABLED
	)

	column.add_child(scroll)

	_grid = GridContainer.new()

	_grid.name = "ProductGrid"
	_grid.columns = 4

	_grid.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	_grid.add_theme_constant_override(
		"h_separation",
		5
	)

	_grid.add_theme_constant_override(
		"v_separation",
		5
	)

	scroll.add_child(_grid)


func _add_category_button(
	parent: HBoxContainer,
	category: String,
	label_text: String
) -> void:

	var button := _make_button(
		label_text,
		Vector2(0, 26)
	)

	button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	button.add_theme_font_size_override(
		"font_size",
		9
	)

	button.pressed.connect(
		set_category_filter.bind(category)
	)

	_category_buttons[category] = button

	parent.add_child(button)


# --------------------------------------------------
# Right page: selected product detail
# --------------------------------------------------

func _build_detail_page(parent: PanelContainer) -> void:
	var margin := MarginContainer.new()

	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override(
			"margin_" + side,
			6
		)

	parent.add_child(margin)

	var column := VBoxContainer.new()

	column.add_theme_constant_override(
		"separation",
		3
	)

	margin.add_child(column)

	_detail_category = _make_label(
		"RESEP TERPILIH",
		9,
		COLOR_MUTED
	)

	column.add_child(_detail_category)

	_detail_title = _make_label(
		"Pilih Menu",
		16,
		COLOR_TEXT
	)

	_detail_title.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	column.add_child(_detail_title)

	# Pixel-style recipe emblem.
	var art_panel := PanelContainer.new()

	art_panel.custom_minimum_size = Vector2(0, 70)

	art_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(
			Color("#DDC28E"),
			COLOR_WOOD_LIGHT,
			2,
			2
		)
	)

	column.add_child(art_panel)

	var art_center := CenterContainer.new()

	art_panel.add_child(art_center)

	_detail_mark = _make_label(
		"RN",
		20,
		COLOR_INK,
		HORIZONTAL_ALIGNMENT_CENTER
	)

	_detail_mark.add_theme_font_size_override(
		"font_size",
		20
	)

	art_center.add_child(_detail_mark)

	_detail_icon = TextureRect.new()
	_detail_icon.name = "DetailProductIcon"
	_detail_icon.custom_minimum_size = Vector2(64, 64)
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_detail_icon.visible = false
	art_center.add_child(_detail_icon)

	_detail_description = _make_label(
		"Pilih resep untuk melihat detailnya.",
		10,
		COLOR_MUTED
	)

	_detail_description.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	_detail_description.custom_minimum_size = Vector2(0, 32)

	column.add_child(_detail_description)

	# Product information rows.
	_detail_price_value = _add_info_row(
		column,
		"Harga jual"
	)

	_detail_duration_value = _add_info_row(
		column,
		"Waktu produksi"
	)

	_detail_station_value = _add_info_row(
		column,
		"Peralatan"
	)

	_detail_level_value = _add_info_row(
		column,
		"Level bisnis"
	)

	_detail_status = _make_label(
		"",
		9,
		COLOR_MUTED
	)

	_detail_status.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)

	_detail_status.custom_minimum_size = Vector2(0, 27)

	column.add_child(_detail_status)

	_unlock_button = _make_button(
		"BUKA RESEP",
		Vector2(0, 29)
	)

	_unlock_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	_unlock_button.add_theme_color_override(
		"font_color",
		Color("#FFF1CD")
	)

	_unlock_button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(
			COLOR_GREEN,
			COLOR_INK,
			2,
			4
		)
	)

	_unlock_button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(
			Color("#82945F"),
			COLOR_GOLD,
			2,
			4
		)
	)

	_unlock_button.add_theme_stylebox_override(
		"disabled",
		_make_stylebox(
			Color("#A99D80"),
			COLOR_WOOD_LIGHT,
			1,
			4
		)
	)

	_unlock_button.pressed.connect(
		_on_unlock_pressed
	)

	column.add_child(_unlock_button)

	# Active selling menu button.
	_active_button = _make_button(
		"JADIKAN MENU AKTIF",
		Vector2(0, 29)
	)

	_active_button.name = "ActiveMenuButton"

	_active_button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	_active_button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(
			COLOR_GREEN,
			COLOR_INK,
			2,
			4
		)
	)

	_active_button.add_theme_color_override(
		"font_color",
		COLOR_PAPER
	)

	_active_button.pressed.connect(
		_on_active_button_pressed
	)

	_active_button.visible = false

	column.add_child(_active_button)

func _add_info_row(
	parent: VBoxContainer,
	caption: String
) -> Label:

	var row := HBoxContainer.new()

	row.add_theme_constant_override(
		"separation",
		3
	)

	var key_label := _make_label(
		caption,
		9,
		COLOR_MUTED
	)

	key_label.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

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


# --------------------------------------------------
# Footer
# --------------------------------------------------

func _build_footer(parent: VBoxContainer) -> void:
	var footer := PanelContainer.new()

	footer.custom_minimum_size = Vector2(0, 19)

	footer.add_theme_stylebox_override(
		"panel",
		_make_stylebox(
			COLOR_INK,
			COLOR_GOLD,
			1,
			3
		)
	)

	parent.add_child(footer)

	var label := _make_label(
		"SETIAP RASA PUNYA CERITA  •  KOLEKSI KULINER NUSANTARA",
		9,
		COLOR_GOLD,
		HORIZONTAL_ALIGNMENT_CENTER
	)

	footer.add_child(label)


# --------------------------------------------------
# Product cards
# --------------------------------------------------

func _create_product_card(
	product: ProductData
) -> Button:

	var opened: bool = (
		_unlock_system.is_unlocked(
			product.product_id
		)
	)

	var active: bool = (
		_menu_system.is_product_active(
			product.product_id
		)
	)

	var selected: bool = (
		product.product_id == _selected_product_id
	)

	var button := Button.new()

	button.custom_minimum_size = Vector2(0, 82)

	button.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	button.focus_mode = Control.FOCUS_NONE

	button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(
			Color("#F5E7C6"),
			COLOR_GREEN if selected else COLOR_WOOD_LIGHT,
			2 if selected else 1,
			3
		)
	)

	button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(
			Color("#FFF2D0"),
			COLOR_GOLD,
			2,
			3
		)
	)

	button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(
			Color("#E0C99A"),
			COLOR_WOOD,
			2,
			3
		)
	)

	# Card contents.
	var column := VBoxContainer.new()

	column.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	column.offset_left = 5
	column.offset_right = -5
	column.offset_top = 4
	column.offset_bottom = -4

	column.add_theme_constant_override(
		"separation",
		2
	)

	column.mouse_filter = Control.MOUSE_FILTER_IGNORE

	button.add_child(column)

	# Emblem and ownership status.
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE

	top.add_theme_constant_override(
		"separation",
		3
	)

	column.add_child(top)

	var emblem := PanelContainer.new()
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE

	emblem.custom_minimum_size = Vector2(34, 34)

	emblem.add_theme_stylebox_override(
		"panel",
		_make_stylebox(
			Color("#D8BC84"),
			COLOR_WOOD_LIGHT,
			1,
			1
		)
	)

	var emblem_center := CenterContainer.new()
	emblem_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem.add_child(emblem_center)

	var emblem_icon := TextureRect.new()
	emblem_icon.name = "ProductIcon"
	emblem_icon.custom_minimum_size = Vector2(30, 30)
	emblem_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	emblem_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem_icon.texture = product.icon
	emblem_icon.visible = product.icon != null
	emblem_center.add_child(emblem_icon)

	var emblem_label := _make_label(
		_get_product_mark(product),
		10,
		COLOR_INK,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	emblem_label.name = "ProductFallbackMark"
	emblem_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblem_label.visible = product.icon == null
	emblem_center.add_child(emblem_label)
	top.add_child(emblem)

	var status_text: String = "TERKUNCI"
	var status_color: Color = COLOR_MUTED

	if active:
		status_text = "DIJUAL"
		status_color = COLOR_GREEN
	elif opened:
		status_text = "DIMILIKI"
		status_color = COLOR_TEXT

	var status := _make_label(
		status_text,
		8,
		status_color,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE

	status.size_flags_horizontal = (
		Control.SIZE_EXPAND_FILL
	)

	top.add_child(status)

	# Product name.
	var name_label := _make_label(
		product.display_name,
		10,
		COLOR_TEXT
	)

	name_label.custom_minimum_size = Vector2(0, 22)

	name_label.autowrap_mode = (
		TextServer.AUTOWRAP_WORD_SMART
	)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	column.add_child(name_label)

	# Selling price.
	var price_label := _make_label(
		_format_money(product.sale_price),
		9,
		COLOR_GREEN
	)
	price_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	column.add_child(price_label)

	button.pressed.connect(
		select_product.bind(product.product_id)
	)

	return button


func _get_product_mark(product: ProductData) -> String:
	var words: PackedStringArray = (
		product.display_name.split(" ", false)
	)

	var mark: String = ""

	for word in words:
		if word.is_empty():
			continue

		mark += word.substr(0, 1).to_upper()

		if mark.length() >= 2:
			break

	if mark.is_empty():
		return "RN"

	return mark


# --------------------------------------------------
# Filtering and search
# --------------------------------------------------

func _get_filtered_products() -> Array[ProductData]:
	var result: Array[ProductData] = []

	if _catalog == null:
		return result

	var matching_products: Array[ProductData] = (
		_catalog.search_products(
			_search_query,
			_region_filter
		)
	)

	for product in matching_products:
		if _category_filter == "snack" and product.dish_type != "snack":
			continue

		if (
			_category_filter in ["drink", "food"]
			and product.category != _category_filter
		):
			continue

		result.append(product)

	return result


func _on_region_filter_selected(index: int) -> void:
	if not is_instance_valid(_region_filter_button):
		return

	if index < 0 or index >= _region_filter_button.item_count:
		return

	var selected_group: String = str(
		_region_filter_button.get_item_metadata(index)
	)
	set_region_filter(selected_group)


func _sync_region_filter_button() -> void:
	if not is_instance_valid(_region_filter_button):
		return

	for index in range(_region_filter_button.item_count):
		var option_group: String = str(
			_region_filter_button.get_item_metadata(index)
		)
		if option_group == _region_filter:
			_region_filter_button.select(index)
			return


func _apply_filter_state() -> void:
	var filtered: Array[ProductData] = (
		_get_filtered_products()
	)

	var selection_visible: bool = false

	for product in filtered:
		if product.product_id == _selected_product_id:
			selection_visible = true
			break

	if not selection_visible:
		if filtered.is_empty():
			_selected_product_id = ""
		else:
			_selected_product_id = filtered[0].product_id

	_refresh_all()


func _on_search_text_changed(value: String) -> void:
	_search_query = value.strip_edges()

	_apply_filter_state()


func _refresh_category_buttons() -> void:
	for category in _category_buttons:
		var button: Button = _category_buttons[category]

		var active: bool = (
			category == _category_filter
		)

		button.add_theme_stylebox_override(
			"normal",
			_make_stylebox(
				COLOR_WOOD if active else COLOR_PAPER,
				COLOR_GOLD if active else COLOR_WOOD_LIGHT,
				1,
				2
			)
		)

		button.add_theme_stylebox_override(
			"hover",
			_make_stylebox(
				COLOR_WOOD_LIGHT,
				COLOR_GOLD,
				1,
				2
			)
		)

		button.add_theme_color_override(
			"font_color",
			COLOR_PAPER if active else COLOR_TEXT
		)


# --------------------------------------------------
# UI refresh
# --------------------------------------------------

func _refresh_all() -> void:
	if _catalog == null or _unlock_system == null:
		return

	_balance_label.text = _format_money(
		GameState.get_money()
	)

	_refresh_category_buttons()
	_sync_region_filter_button()
	_refresh_grid()
	_refresh_detail()


func _refresh_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()

	var products: Array[ProductData] = (
		_get_filtered_products()
	)

	_count_label.text = (
		"%d RESEP • %d MENU DIJUAL / %d SLOT"
		% [
			products.size(),
			_menu_system.get_active_count(),
			_menu_system.get_max_active_slots()
		]
	)

	for product in products:
		var card := _create_product_card(product)
		_grid.add_child(card)



func _refresh_detail() -> void:
	if _selected_product_id.is_empty():
		_detail_category.text = "KOLEKSI RESEP"
		_detail_title.text = "Menu tidak ditemukan"
		_detail_mark.text = "RN"
		_detail_icon.texture = null
		_detail_icon.visible = false
		_detail_mark.visible = true

		_detail_description.text = (
			"Coba gunakan kategori atau pencarian lain."
		)

		_detail_price_value.text = "-"
		_detail_duration_value.text = "-"
		_detail_station_value.text = "-"
		_detail_level_value.text = "-"

		_detail_status.text = ""

		_unlock_button.disabled = true
		_unlock_button.text = "TIDAK ADA MENU"

		_active_button.visible = false

		return

	var product: ProductData = (
		_catalog.get_product(
			_selected_product_id
		)
	)

	if product == null:
		return

	_detail_category.text = (
		_get_dish_type_label(product.dish_type)
		+ " • "
		+ product.region.to_upper()
	)

	_detail_title.text = product.display_name
	_detail_mark.text = _get_product_mark(product)
	_detail_icon.texture = product.detail_icon if product.detail_icon != null else product.icon
	_detail_icon.visible = _detail_icon.texture != null
	_detail_mark.visible = not _detail_icon.visible

	_detail_description.text = product.description

	_detail_price_value.text = (
		_format_money(product.sale_price)
	)

	_detail_duration_value.text = (
		"%.1f detik" % product.base_cooking_duration
	)

	_detail_station_value.text = (
		_get_station_name(
			product.production_station_id
		)
	)

	_detail_level_value.text = (
		"Level %d" % product.required_business_level
	)

	_active_button.visible = false

	# Locked recipes.
	if not _unlock_system.is_unlocked(
		product.product_id
	):
		_unlock_button.disabled = false

		var preview: Dictionary = (
			_unlock_system.get_unlock_preview(
				product.product_id
			)
		)

		var can_unlock: bool = bool(
			preview.get("can_unlock", false)
		)

		if can_unlock:
			_unlock_button.text = (
				"BUKA RESEP • "
				+ _format_money(product.unlock_cost)
			)

			_detail_status.text = (
				"Persyaratan terpenuhi. Resep siap dibuka."
			)

			_detail_status.add_theme_color_override(
				"font_color",
				COLOR_GREEN
			)

		else:
			_unlock_button.disabled = true

			_unlock_button.text = (
				"PERSYARATAN BELUM TERPENUHI"
			)

			_detail_status.text = _get_rejection_message(
				str(preview.get("reason", "")),
				int(preview.get("required_business_level", 1))
			)

			_detail_status.add_theme_color_override(
				"font_color",
				COLOR_RED
			)

		return

	# Already owned.
	_unlock_button.disabled = true
	_unlock_button.text = "RESEP DIMILIKI"

	_active_button.visible = true

	if _menu_system.is_product_active(
		product.product_id
	):
		_active_button.disabled = (
			not _menu_system.can_deactivate_product(
				product.product_id
			)
		)

		_active_button.text = "HENTIKAN PENJUALAN"

		if _active_button.disabled:
			_detail_status.text = (
				"Minimal satu menu harus tetap dijual."
			)
		elif not _menu_system.is_station_available(
			product.production_station_id
		):
			_detail_status.text = (
				"Menu dipilih, tetapi peralatannya tidak tersedia."
			)
		else:
			_detail_status.text = (
				"Menu ini sedang tersedia bagi pelanggan."
			)

		_detail_status.add_theme_color_override(
			"font_color",
			COLOR_GREEN
		)

	else:
		var activation_preview: Dictionary = (
			_menu_system.get_activation_preview(
				product.product_id
			)
		)

		var can_activate: bool = bool(
			activation_preview.get(
				"can_activate",
				false
			)
		)

		_active_button.disabled = not can_activate

		_active_button.text = (
			"JADIKAN MENU AKTIF"
			if can_activate
			else "TIDAK DAPAT DIAKTIFKAN"
		)

		if can_activate:
			_detail_status.text = (
				"Resep siap ditambahkan ke daftar menu jual."
			)
		else:
			_detail_status.text = (
				_get_activation_message(
					str(
						activation_preview.get(
							"reason",
							""
						)
					)
				)
			)

		_detail_status.add_theme_color_override(
			"font_color",
			COLOR_RED if not can_activate else COLOR_GREEN
		)


func _get_activation_message(reason: String) -> String:
	match reason:
		ProductMenuSystem.REASON_PRODUCT_LOCKED:
			return "Resep harus dibuka terlebih dahulu."

		ProductMenuSystem.REASON_STATION_UNAVAILABLE:
			return "Butuh peralatan produksi yang sesuai."

		ProductMenuSystem.REASON_MENU_CAPACITY:
			return "Slot menu penuh. Hentikan penjualan menu lain."

		ProductMenuSystem.REASON_ALREADY_ACTIVE:
			return "Menu sudah sedang dijual."

		ProductMenuSystem.REASON_PRODUCT_NOT_FOUND:
			return "Data menu tidak ditemukan."

		_:
			return "Menu belum dapat diaktifkan."


func _on_active_button_pressed() -> void:
	if _selected_product_id.is_empty():
		return

	if _menu_system.is_product_active(
		_selected_product_id
	):
		_menu_system.deactivate_product(
			_selected_product_id
		)
	else:
		_menu_system.set_product_active(
			_selected_product_id
		)

	_refresh_all()


func _on_menu_changed(
	_active_ids: Array[String]
) -> void:
	_feedback_text = ""
	_refresh_all()


# --------------------------------------------------
# Unlock transactions
# --------------------------------------------------

func _on_unlock_pressed() -> void:
	if _selected_product_id.is_empty():
		return

	_unlock_system.unlock_product(
		_selected_product_id
	)


func _on_product_unlocked(
	product_id: String,
	_remaining_balance: int
) -> void:

	_feedback_text = "Resep berhasil dibuka"

	_refresh_all()

	recipe_unlocked.emit(product_id)


func _on_unlock_rejected(
	_product_id: String,
	_reason: String
) -> void:

	_feedback_text = ""

	_refresh_all()


func _on_money_changed(
	_new_balance: int
) -> void:
	_refresh_all()

func _get_rejection_message(
	reason: String,
	required_level: int
) -> String:

	match reason:
		ProductUnlockSystem.REASON_ALREADY_UNLOCKED:
			return "Resep sudah dimiliki pemain"

		ProductUnlockSystem.REASON_BUSINESS_LEVEL:
			return (
				"Butuh bisnis Level %d. Level saat ini %d."
				% [
					required_level,
					GameState.get_warung_level()
				]
			)

		ProductUnlockSystem.REASON_INSUFFICIENT_FUNDS:
			return "Saldo belum mencukupi untuk membuka resep"

		ProductUnlockSystem.REASON_PRODUCT_NOT_FOUND:
			return "Data resep tidak ditemukan"

		ProductUnlockSystem.REASON_NOT_INITIALIZED:
			return "Sistem menu belum siap"

		_:
			return "Persyaratan belum terpenuhi"

# --------------------------------------------------
# Presentation helpers
# --------------------------------------------------

func _get_dish_type_label(dish_type: String) -> String:
	match dish_type:
		"main_course":
			return "MAKANAN UTAMA"
		"soup":
			return "SUP / BERKUAH"
		"snack":
			return "JAJANAN"
		"drink":
			return "MINUMAN"
		_:
			return "HIDANGAN"


func _get_station_name(station_id: String) -> String:
	match station_id:
		"drink_counter":
			return "Counter minuman"

		"fryer":
			return "Penggorengan"

		"stove":
			return "Kompor"

		"boiling_pot":
			return "Panci rebus"

		"grill":
			return "Panggangan"

		_:
			return station_id.replace("_", " ")


func _format_money(amount: int) -> String:
	var digits: String = str(amount)
	var formatted: String = ""

	for index in range(digits.length()):
		if (
			index > 0
			and (digits.length() - index) % 3 == 0
		):
			formatted += "."

		formatted += digits.substr(index, 1)

	return "Rp " + formatted


func _make_label(
	value: String,
	font_size: int,
	font_color: Color,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:

	var label := Label.new()

	label.text = value

	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	label.add_theme_font_size_override(
		"font_size",
		font_size
	)

	label.add_theme_color_override(
		"font_color",
		font_color
	)

	label.mouse_filter = Control.MOUSE_FILTER_IGNORE

	return label


func _make_button(
	value: String,
	minimum_size: Vector2
) -> Button:

	var button := Button.new()

	button.text = value
	button.custom_minimum_size = minimum_size

	button.focus_mode = Control.FOCUS_NONE

	button.add_theme_font_size_override(
		"font_size",
		10
	)

	button.add_theme_color_override(
		"font_color",
		COLOR_TEXT
	)

	button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(
			COLOR_PAPER_DARK,
			COLOR_WOOD_LIGHT,
			1,
			3
		)
	)

	button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(
			COLOR_PAPER,
			COLOR_GOLD,
			2,
			3
		)
	)

	button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(
			Color("#D8C08F"),
			COLOR_WOOD,
			2,
			3
		)
	)

	return button


func _make_stylebox(
	background: Color,
	border: Color,
	border_width: int,
	margin: int
) -> StyleBoxFlat:

	var style := StyleBoxFlat.new()

	style.bg_color = background
	style.border_color = border

	style.set_border_width_all(
		border_width
	)

	style.set_corner_radius_all(0)

	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin

	return style


# --------------------------------------------------
# Background and keyboard input
# --------------------------------------------------

func _on_backdrop_input(event: InputEvent) -> void:
	if (
		event is InputEventMouseButton
		and event.pressed
		and event.button_index == MOUSE_BUTTON_LEFT
	):
		close_panel()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return

	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and event.keycode == KEY_ESCAPE
	):
		close_panel()
		get_viewport().set_input_as_handled()
