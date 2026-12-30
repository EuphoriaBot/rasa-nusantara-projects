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

const FIRST_AUTOMATIC_FACILITY_LEVEL: int = 11
const LAST_AUTOMATIC_FACILITY_LEVEL: int = 50
const TOTAL_AUTOMATIC_FACILITIES: int = 40

signal close_requested

var _unlock_system: ProductionStationUnlockSystem
var _facility_effect_system: RestaurantFacilityEffectSystem
var _automatic_expansion_source: Node

var _station_page: VBoxContainer
var _facility_page: VBoxContainer
var _station_list: VBoxContainer
var _facility_list: VBoxContainer
var _status_label: Label
var _facility_summary_label: Label
var _facility_production_label: Label
var _facility_satisfaction_label: Label
var _facility_next_label: Label
var _close_button: Button
var _station_tab_button: Button
var _facility_tab_button: Button
var _row_nodes: Dictionary = {}
var _facility_row_nodes: Dictionary = {}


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


func configure_facility_analytics(
	effect_system: RestaurantFacilityEffectSystem,
	automatic_expansion_source: Node
) -> bool:
	if _facility_effect_system != null or _automatic_expansion_source != null:
		return false
	if not is_instance_valid(effect_system) or not effect_system.is_initialized():
		return false
	if (
		not is_instance_valid(automatic_expansion_source)
		or not automatic_expansion_source.has_method("get_automatic_expansion_chunks")
	):
		return false

	_facility_effect_system = effect_system
	_automatic_expansion_source = automatic_expansion_source
	if not GameState.business_level_changed.is_connected(_on_runtime_state_changed):
		GameState.business_level_changed.connect(_on_runtime_state_changed)

	if automatic_expansion_source.has_signal("expansion_level_completed"):
		var expansion_callback := Callable(self, "_on_automatic_expansion_completed")
		if not automatic_expansion_source.is_connected(
			"expansion_level_completed",
			expansion_callback
		):
			automatic_expansion_source.connect(
				"expansion_level_completed",
				expansion_callback
			)

	_refresh_facility_page()
	return true


func open_panel() -> void:
	if _unlock_system == null and _facility_effect_system == null:
		return
	_refresh()
	show()


func close_panel() -> void:
	if not visible:
		return
	hide()
	close_requested.emit()


func show_station_page() -> void:
	_set_active_page("stations")


func show_facility_analytics_page() -> void:
	if _facility_effect_system == null:
		return
	_set_active_page("facilities")
	_refresh_facility_page()


func get_station_row_count() -> int:
	return _row_nodes.size()


func get_station_purchase_button(station_id: String) -> Button:
	if not _row_nodes.has(station_id):
		return null
	var row: Dictionary = _row_nodes[station_id]
	return row.get("button") as Button


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func get_facility_row_count() -> int:
	return _facility_row_nodes.size()


func get_facility_row_status(business_level: int) -> String:
	if not _facility_row_nodes.has(business_level):
		return ""
	return str(_facility_row_nodes[business_level].get("status", ""))


func get_facility_row_effect_text(business_level: int) -> String:
	if not _facility_row_nodes.has(business_level):
		return ""
	return str(_facility_row_nodes[business_level].get("effect_text", ""))


func get_facility_summary_text() -> String:
	return _facility_summary_label.text if _facility_summary_label != null else ""


func get_facility_satisfaction_total_text() -> String:
	return _facility_satisfaction_label.text if _facility_satisfaction_label != null else ""


func get_facility_unlocked_count() -> int:
	var count: int = 0
	for row_value in _facility_row_nodes.values():
		if str(row_value.get("status", "")) == "AKTIF":
			count += 1
	return count


func is_facility_page_visible() -> bool:
	return _facility_page != null and _facility_page.visible


func refresh_facility_analytics() -> void:
	_refresh_facility_page()


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.035, 0.025, 0.018, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var book := PanelContainer.new()
	book.name = "FacilityBook"
	book.set_anchors_preset(Control.PRESET_CENTER)
	book.offset_left = -390.0
	book.offset_top = -310.0
	book.offset_right = 390.0
	book.offset_bottom = 310.0
	book.add_theme_stylebox_override("panel", _make_stylebox(COLOR_WOOD, COLOR_GOLD, 4, 8))
	add_child(book)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	book.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	var title_column := VBoxContainer.new()
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_column)
	title_column.add_child(_make_label("PENGELOLAAN FASILITAS", 18, COLOR_GOLD))
	title_column.add_child(_make_label(
		"Kelola stasiun produksi dan pantau kontribusi kompleks restoran.",
		10,
		COLOR_PAPER
	))
	_close_button = _make_button("X", Vector2(38, 34))
	_close_button.pressed.connect(close_panel)
	header.add_child(_close_button)

	var separator := HSeparator.new()
	separator.add_theme_color_override("separator", COLOR_GOLD)
	column.add_child(separator)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	column.add_child(tabs)
	_station_tab_button = _make_button("STASIUN PRODUKSI", Vector2(190, 36))
	_station_tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_station_tab_button.pressed.connect(show_station_page)
	tabs.add_child(_station_tab_button)
	_facility_tab_button = _make_button("EKSPANSI & ANALITIK", Vector2(190, 36))
	_facility_tab_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_facility_tab_button.pressed.connect(show_facility_analytics_page)
	tabs.add_child(_facility_tab_button)

	_station_page = VBoxContainer.new()
	_station_page.name = "StationPage"
	_station_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_station_page.add_theme_constant_override("separation", 8)
	column.add_child(_station_page)

	var balance_panel := PanelContainer.new()
	balance_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 1, 4)
	)
	_station_page.add_child(balance_panel)
	var balance_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		balance_margin.add_theme_constant_override(side, 6)
	balance_panel.add_child(balance_margin)
	_status_label = _make_label("Saldo dan akses bisnis akan ditampilkan di sini.", 10, COLOR_TEXT)
	balance_margin.add_child(_status_label)

	var station_scroll := ScrollContainer.new()
	station_scroll.name = "StationScroll"
	station_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	station_scroll.custom_minimum_size = Vector2(0, 405)
	_station_page.add_child(station_scroll)
	_station_list = VBoxContainer.new()
	_station_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_station_list.add_theme_constant_override("separation", 7)
	station_scroll.add_child(_station_list)

	_station_page.add_child(_make_label(
		"FASILITAS PRODUKSI YANG DIBELI AKAN TERSIMPAN PADA PROGRES BISNIS.",
		8,
		COLOR_GOLD,
		HORIZONTAL_ALIGNMENT_CENTER
	))

	_facility_page = VBoxContainer.new()
	_facility_page.name = "FacilityAnalyticsPage"
	_facility_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_facility_page.add_theme_constant_override("separation", 7)
	column.add_child(_facility_page)

	_facility_summary_label = _make_label("Analitik fasilitas belum tersedia.", 11, COLOR_PAPER)
	_facility_page.add_child(_facility_summary_label)

	var metrics := HBoxContainer.new()
	metrics.add_theme_constant_override("separation", 8)
	_facility_page.add_child(metrics)
	_facility_production_label = _make_metric_card(metrics, "BONUS PRODUKSI", "+0%")
	_facility_satisfaction_label = _make_metric_card(metrics, "BONUS KEPUASAN", "+0 poin")

	var next_panel := PanelContainer.new()
	next_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 1, 4)
	)
	_facility_page.add_child(next_panel)
	var next_margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		next_margin.add_theme_constant_override(side, 7)
	next_panel.add_child(next_margin)
	_facility_next_label = _make_label("Fasilitas berikutnya akan ditampilkan di sini.", 10, COLOR_TEXT)
	_facility_next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next_margin.add_child(_facility_next_label)

	var facility_scroll := ScrollContainer.new()
	facility_scroll.name = "FacilityScroll"
	facility_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	facility_scroll.custom_minimum_size = Vector2(0, 300)
	_facility_page.add_child(facility_scroll)
	_facility_list = VBoxContainer.new()
	_facility_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_facility_list.add_theme_constant_override("separation", 5)
	facility_scroll.add_child(_facility_list)

	_facility_page.add_child(_make_label(
		"STATUS AKTIF DIBACA DARI CATATAN EKSPANSI YANG TERSIMPAN.",
		8,
		COLOR_GOLD,
		HORIZONTAL_ALIGNMENT_CENTER
	))

	_set_active_page("stations")


func _make_metric_card(parent: HBoxContainer, title_text: String, value_text: String) -> Label:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_stylebox(COLOR_PAPER, COLOR_GOLD, 1, 4))
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	panel.add_child(column)
	column.add_child(_make_label(title_text, 8, COLOR_MUTED, HORIZONTAL_ALIGNMENT_CENTER))
	var value_label := _make_label(value_text, 19, COLOR_GREEN, HORIZONTAL_ALIGNMENT_CENTER)
	column.add_child(value_label)
	return value_label


func _set_active_page(page_id: String) -> void:
	if _station_page != null:
		_station_page.visible = page_id == "stations"
	if _facility_page != null:
		_facility_page.visible = page_id == "facilities"
	if _station_tab_button != null:
		_station_tab_button.modulate = Color.WHITE if page_id == "stations" else Color(0.78, 0.72, 0.62)
	if _facility_tab_button != null:
		_facility_tab_button.modulate = Color.WHITE if page_id == "facilities" else Color(0.78, 0.72, 0.62)


func _refresh() -> void:
	if _unlock_system != null and is_instance_valid(_unlock_system) and _station_list != null:
		_refresh_station_page()
	if _facility_effect_system != null and is_instance_valid(_facility_effect_system):
		_refresh_facility_page()


func _refresh_station_page() -> void:
	if _station_list == null:
		return
	for child in _station_list.get_children():
		child.queue_free()
	_row_nodes.clear()

	if not is_instance_valid(_unlock_system) or not _unlock_system.is_initialized():
		_status_label.text = "Data stasiun produksi belum tersedia."
		return

	_status_label.text = "LEVEL BISNIS %d  |  SALDO %s" % [
		GameState.get_warung_level(),
		CurrencyFormatter.format_rupiah(GameState.get_money())
	]

	for station_id in _unlock_system.get_station_ids():
		var preview: Dictionary = _unlock_system.get_station_preview(station_id)
		_station_list.add_child(_create_station_row(station_id, preview))


func _refresh_facility_page() -> void:
	if (
		_facility_effect_system == null
		or not is_instance_valid(_facility_effect_system)
		or _facility_list == null
	):
		return

	for child in _facility_list.get_children():
		child.queue_free()
	_facility_row_nodes.clear()

	var current_level: int = _facility_effect_system.get_current_business_level()
	var active_levels: Dictionary = {}
	var chunks_value: Variant = _automatic_expansion_source.call(
		"get_automatic_expansion_chunks"
	) if is_instance_valid(_automatic_expansion_source) else []
	if typeof(chunks_value) == TYPE_ARRAY:
		for record_value in chunks_value:
			if typeof(record_value) != TYPE_DICTIONARY:
				continue
			var record: Dictionary = record_value
			var level_value: Variant = record.get("business_level", 0)
			if typeof(level_value) == TYPE_INT:
				var level_number: int = int(level_value)
				if level_number >= FIRST_AUTOMATIC_FACILITY_LEVEL and level_number <= LAST_AUTOMATIC_FACILITY_LEVEL:
					active_levels[level_number] = true

	var active_count: int = active_levels.size()
	_facility_summary_label.text = "LEVEL BISNIS %d  |  FASILITAS EKSPANSI AKTIF %d / %d" % [
		current_level,
		active_count,
		TOTAL_AUTOMATIC_FACILITIES
	]
	_facility_production_label.text = "+%d%%" % _facility_effect_system.get_production_speed_bonus_percent()
	_facility_satisfaction_label.text = "+%d poin" % _facility_effect_system.get_customer_satisfaction_bonus()

	var next_level: int = current_level + 1
	if next_level < FIRST_AUTOMATIC_FACILITY_LEVEL:
		next_level = FIRST_AUTOMATIC_FACILITY_LEVEL
	if current_level >= LAST_AUTOMATIC_FACILITY_LEVEL:
		_facility_next_label.text = "PUNCAK PROGRES: Grand Culinary Estate telah tercapai. Semua fasilitas ekspansi tersedia."
	else:
		var next_blueprint: Dictionary = AutomaticRestaurantExpansionSystem.MILESTONE_BLUEPRINTS.get(
			next_level,
			{}
		)
		_facility_next_label.text = "FASILITAS BERIKUTNYA · LEVEL %d\n%s" % [
			next_level,
			str(next_blueprint.get("display_name", "Fasilitas restoran berikutnya"))
		]

	for business_level in range(FIRST_AUTOMATIC_FACILITY_LEVEL, LAST_AUTOMATIC_FACILITY_LEVEL + 1):
		var blueprint: Dictionary = AutomaticRestaurantExpansionSystem.MILESTONE_BLUEPRINTS.get(
			business_level,
			{}
		)
		var display_name: String = str(blueprint.get("display_name", "Fasilitas restoran"))
		var chunk_type: String = str(blueprint.get("chunk_type", ""))
		var status: String = "AKTIF" if active_levels.has(business_level) else "TERKUNCI"
		if business_level <= current_level and not active_levels.has(business_level):
			status = "PERLU SINKRONISASI"
		var effect: Dictionary = RestaurantFacilityEffectSystem.get_milestone_effect_for_level(
			business_level
		)
		var production_percent: int = int(effect.get("production_bonus_percent", 0))
		var satisfaction_points: int = int(effect.get("customer_satisfaction_bonus", 0))
		var effect_text: String
		if production_percent > 0 or satisfaction_points > 0:
			effect_text = "Bonus produksi +%d%%  ·  Kepuasan +%d poin" % [
			production_percent,
			satisfaction_points
		]
		else:
			effect_text = "Kontribusi: %s" % _get_facility_category_label(chunk_type)

		_facility_list.add_child(_create_facility_row(
			business_level,
			display_name,
			_get_facility_category_label(chunk_type),
			status,
			effect_text
		))


func _create_facility_row(
	business_level: int,
	display_name: String,
	category_label: String,
	status: String,
	effect_text: String
) -> Control:
	var row_panel := PanelContainer.new()
	row_panel.name = "Facility_Level_%02d" % business_level
	var row_background: Color = COLOR_PAPER if status == "AKTIF" else COLOR_PAPER_DARK
	row_panel.add_theme_stylebox_override(
		"panel",
		_make_stylebox(row_background, COLOR_GOLD if status == "AKTIF" else COLOR_WOOD_LIGHT, 1, 4)
	)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 7)
	row_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 2)
	row.add_child(details)
	details.add_child(_make_label(
		"LEVEL %02d · %s" % [business_level, display_name],
		11,
		COLOR_TEXT
	))
	details.add_child(_make_label("%s  |  %s" % [category_label, effect_text], 8, COLOR_MUTED))

	var status_label := _make_label(
		status,
		8,
		COLOR_GREEN if status == "AKTIF" else COLOR_RED,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	status_label.custom_minimum_size = Vector2(126, 0)
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(status_label)

	_facility_row_nodes[business_level] = {
		"panel": row_panel,
		"status": status,
		"effect_text": effect_text,
		"category": category_label
	}
	return row_panel


func _get_facility_category_label(chunk_type: String) -> String:
	match chunk_type:
		"kitchen":
			return "DAPUR & PRODUKSI"
		"warehouse":
			return "LOGISTIK & PENYIMPANAN"
		"regional_pavilion":
			return "PAVILIUN KULINER"
		"garden":
			return "TAMAN & REKREASI"
		"dining_area":
			return "RUANG MAKAN & PELAYANAN"
		"parking":
			return "PARKIR & TRANSPORTASI"
		"service_area":
			return "LAYANAN OPERASIONAL"
		"decorative_area":
			return "AREA PUBLIK & IKONIK"
		_:
			return "FASILITAS RESTORAN"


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


func _on_automatic_expansion_completed(
	_business_level: int,
	_chunk_coordinate: Vector2i,
	_chunk_type: String,
	_display_name: String
) -> void:
	if visible:
		_refresh_facility_page()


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
