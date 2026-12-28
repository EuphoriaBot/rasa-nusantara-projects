class_name RestaurantExpansionBuildingPanel
extends PanelContainer

signal closed
signal building_selected(building_id: String)

const CurrencyFormatter = preload("res://scripts/utils/currency_formatter.gd")

const COLOR_WOOD: Color = Color("#65432F")
const COLOR_WOOD_DARK: Color = Color("#493023")
const COLOR_PAPER: Color = Color("#F0DFB8")
const COLOR_PAPER_DARK: Color = Color("#E4CCA0")
const COLOR_GOLD: Color = Color("#D6B477")
const COLOR_TEXT: Color = Color("#513725")
const COLOR_MUTED: Color = Color("#82664A")
const COLOR_GREEN: Color = Color("#527A45")
const COLOR_RED: Color = Color("#A34D3D")

var _building_system: RestaurantExpansionBuildingSystem
var _list_container: VBoxContainer
var _detail_label: Label
var _status_label: Label
var _close_button: Button
var _building_buttons: Dictionary = {}
var _built: bool = false


func _ready() -> void:
	_build_interface()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 65


func setup(building_system: RestaurantExpansionBuildingSystem) -> bool:
	if is_instance_valid(_building_system):
		return false
	if not is_instance_valid(building_system) or not building_system.is_initialized():
		return false
	_building_system = building_system
	if not _building_system.selection_changed.is_connected(_on_selection_changed):
		_building_system.selection_changed.connect(_on_selection_changed)
	if not GameState.money_changed.is_connected(_on_money_changed):
		GameState.money_changed.connect(_on_money_changed)
	_populate_buildings()
	return true


func open_panel() -> void:
	if not is_instance_valid(_building_system):
		return
	_populate_buildings()
	visible = true
	_status_label.text = "Pilih bangunan, lalu klik area tanah milikmu."
	_status_label.add_theme_color_override("font_color", COLOR_PAPER_DARK)


func close_panel() -> void:
	if not visible:
		return
	if is_instance_valid(_building_system):
		_building_system.clear_selection()
	visible = false
	closed.emit()


func is_open() -> bool:
	return visible


func get_building_button_count() -> int:
	return _building_buttons.size()


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func get_selected_building_id() -> String:
	if not is_instance_valid(_building_system):
		return ""
	return _building_system.get_selected_building_id()


func show_preview_state(preview_state: Dictionary) -> void:
	if not visible or _status_label == null:
		return
	if not bool(preview_state.get("has_position", false)):
		return
	var coordinate: Vector2i = preview_state.get("chunk_coordinate", Vector2i.ZERO)
	var cell: Vector2i = preview_state.get("cell_coordinate", Vector2i.ZERO)
	if bool(preview_state.get("is_valid", false)):
		_status_label.text = "LOKASI VALID  ·  Chunk (%d, %d)  ·  Sel (%d, %d). Klik kiri untuk membangun." % [
			coordinate.x,
			coordinate.y,
			cell.x,
			cell.y
		]
		_status_label.add_theme_color_override("font_color", COLOR_GREEN)
	else:
		_status_label.text = _reason_text(str(preview_state.get("reason", "")))
		_status_label.add_theme_color_override("font_color", COLOR_RED)


func report_placement_succeeded(
	placement_record: Dictionary,
	remaining_balance: int
) -> void:
	var building: RestaurantExpansionBuildingData = _building_system.get_building_data(
		str(placement_record.get("building_id", ""))
	) if is_instance_valid(_building_system) else null
	var display_name: String = building.display_name if building != null else "Bangunan"
	_status_label.text = "%s berhasil dibangun. Saldo: %s" % [
		display_name,
		CurrencyFormatter.format_rupiah(remaining_balance)
	]
	_status_label.add_theme_color_override("font_color", COLOR_GREEN)


func report_placement_failed(_building_id: String, reason: String) -> void:
	if _status_label == null:
		return
	_status_label.text = _reason_text(reason)
	_status_label.add_theme_color_override("font_color", COLOR_RED)


func _build_interface() -> void:
	if _built:
		return
	_built = true
	custom_minimum_size = Vector2(370.0, 470.0)
	add_theme_stylebox_override("panel", _make_stylebox(COLOR_WOOD, COLOR_GOLD, 3, 8))

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 13)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title := _make_label("PEMBANGUNAN AREA", 17, COLOR_PAPER)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_close_button = _make_button("×", Vector2(36, 30), false)
	_close_button.pressed.connect(close_panel)
	header.add_child(_close_button)

	var subtitle := _make_label(
		"Pilih bangunan yang sesuai dengan jenis lahan yang telah dibeli.",
		10,
		COLOR_PAPER_DARK
	)
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(subtitle)
	column.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 280)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	_list_container = VBoxContainer.new()
	_list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_container.add_theme_constant_override("separation", 6)
	scroll.add_child(_list_container)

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
	_detail_label = _make_label(
		"Bangunan yang dipilih akan ditempatkan pada satu chunk milik dengan tipe lahan yang cocok.",
		10,
		COLOR_TEXT
	)
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_margin.add_child(_detail_label)

	_status_label = _make_label(
		"Pilih bangunan, lalu klik area tanah milikmu.",
		10,
		COLOR_PAPER_DARK
	)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status_label)

	var instructions := _make_label(
		"Klik kiri: bangun  ·  R: putar  ·  Klik kanan/Esc: batal pilih",
		9,
		COLOR_GOLD
	)
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(instructions)


func _populate_buildings() -> void:
	if _list_container == null or not is_instance_valid(_building_system):
		return
	for child in _list_container.get_children():
		child.queue_free()
	_building_buttons.clear()

	var available_buildings: Array[RestaurantExpansionBuildingData] = (
		_building_system.get_available_buildings(GameState.get_warung_level())
	)
	for building in available_buildings:
		var button_text: String = "%s  ·  %s\n%s sel  |  Level %d" % [
			building.display_name,
			CurrencyFormatter.format_rupiah(building.purchase_cost),
			"%d×%d" % [building.footprint_cells.x, building.footprint_cells.y],
			building.required_business_level
		]
		var building_button := _make_button(
			button_text,
			Vector2(0.0, 56.0),
			false
		)
		building_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		building_button.custom_minimum_size.y = 56.0
		building_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		building_button.pressed.connect(
			_on_building_button_pressed.bind(building.building_id)
		)
		_list_container.add_child(building_button)
		_building_buttons[building.building_id] = building_button

	if available_buildings.is_empty():
		_detail_label.text = "Belum ada bangunan yang terbuka pada level bisnis saat ini."


func _on_building_button_pressed(building_id: String) -> void:
	if not is_instance_valid(_building_system):
		return
	if not _building_system.select_building(building_id):
		_status_label.text = "Bangunan belum tersedia pada level bisnis saat ini."
		_status_label.add_theme_color_override("font_color", COLOR_RED)
		return
	var building: RestaurantExpansionBuildingData = _building_system.get_building_data(
		building_id
	)
	if building == null:
		return
	_detail_label.text = "%s\nJenis lahan: %s\nUkuran: %d×%d sel\nBiaya pembangunan: %s" % [
		building.description,
		building.required_land_type,
		building.footprint_cells.x,
		building.footprint_cells.y,
		CurrencyFormatter.format_rupiah(building.purchase_cost)
	]
	_status_label.text = "Bangunan dipilih. Arahkan pointer ke lahan yang cocok."
	_status_label.add_theme_color_override("font_color", COLOR_PAPER_DARK)
	building_selected.emit(building_id)


func _on_selection_changed(building_id: String, _rotation_degrees: int) -> void:
	if not visible:
		return
	if building_id.is_empty():
		_status_label.text = "Pemilihan bangunan dibatalkan."
		_status_label.add_theme_color_override("font_color", COLOR_PAPER_DARK)


func _on_money_changed(_new_balance: int) -> void:
	if visible:
		_populate_buildings()


func _reason_text(reason: String) -> String:
	match reason:
		RestaurantExpansionBuildingSystem.REASON_NO_OWNED_CHUNK:
			return "Bangunan hanya dapat ditempatkan pada lahan ekspansi yang sudah dimiliki."
		RestaurantExpansionBuildingSystem.REASON_WRONG_LAND_TYPE:
			return "Jenis bangunan tidak cocok dengan tipe lahan ini."
		RestaurantExpansionBuildingSystem.REASON_OUT_OF_BOUNDS:
			return "Ukuran bangunan melewati batas chunk."
		RestaurantExpansionBuildingSystem.REASON_OCCUPIED:
			return "Area tersebut sudah ditempati bangunan lain."
		RestaurantExpansionBuildingSystem.REASON_INSUFFICIENT_FUNDS:
			return "Saldo tidak mencukupi untuk membangun."
		RestaurantExpansionBuildingSystem.REASON_LEVEL_LOCKED:
			return "Bangunan belum terbuka pada level bisnis saat ini."
		RestaurantExpansionBuildingSystem.REASON_MAXIMUM_REACHED:
			return "Jumlah bangunan sudah mencapai batas."
		"transaction_busy":
			return "Transaksi lain sedang berlangsung."
		"save_session_unavailable":
			return "Penyimpanan tidak tersedia. Bangunan tidak ditempatkan."
		"placement_or_balance_changed":
			return "Status area atau saldo berubah. Periksa kembali sebelum membangun."
		_:
			return "Penempatan ditolak: %s" % reason.replace("_", " ")


func _make_label(
	value: String,
	font_size: int,
	color: Color
) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _make_button(
	value: String,
	minimum_size: Vector2,
	highlighted: bool
) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 10)
	var normal_color: Color = COLOR_GREEN if highlighted else COLOR_WOOD_DARK
	button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(normal_color, COLOR_GOLD, 1, 3)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(normal_color.lightened(0.12), COLOR_GOLD, 2, 3)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(normal_color.darkened(0.12), COLOR_GOLD, 2, 3)
	)
	button.add_theme_color_override("font_color", COLOR_PAPER)
	button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))
	return button


func _make_stylebox(
	background: Color,
	border: Color,
	border_width: int,
	radius: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style
