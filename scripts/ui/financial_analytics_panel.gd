class_name FinancialAnalyticsPanel
extends Control

signal close_requested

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
const COLOR_INK := Color("#38291F")
const MAX_VISIBLE_TRANSACTIONS: int = 8
const MAX_VISIBLE_PRODUCTS: int = 6

var _configured: bool = false
var _gross_label: Label
var _ingredient_label: Label
var _other_income_label: Label
var _other_expense_label: Label
var _total_expenses_label: Label
var _net_profit_label: Label
var _cash_label: Label
var _lifetime_label: Label
var _orders_label: Label
var _margin_label: Label
var _ingredient_bar: ProgressBar
var _other_expense_bar: ProgressBar
var _transaction_list: VBoxContainer
var _product_list: VBoxContainer
var _transaction_empty_label: Label
var _product_empty_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 95
	_build_interface()
	hide()


func setup() -> bool:
	if _configured:
		return false
	if not GameState.financial_accounting_changed.is_connected(_on_financial_accounting_changed):
		GameState.financial_accounting_changed.connect(_on_financial_accounting_changed)
	if not GameState.money_changed.is_connected(_on_money_changed):
		GameState.money_changed.connect(_on_money_changed)
	_configured = true
	_refresh()
	return true


func is_configured() -> bool:
	return _configured


func open_panel() -> bool:
	if not _configured or visible:
		return false
	_refresh()
	show()
	return true


func close_panel() -> void:
	if not visible:
		return
	hide()
	close_requested.emit()


func get_financial_snapshot() -> Dictionary:
	return GameState.get_financial_accounting()


func get_recent_transaction_count() -> int:
	if _transaction_list == null:
		return 0
	var count: int = 0
	for child in _transaction_list.get_children():
		if child is HBoxContainer:
			count += 1
	return count


func get_product_row_count() -> int:
	if _product_list == null:
		return 0
	var count: int = 0
	for child in _product_list.get_children():
		if child is HBoxContainer:
			count += 1
	return count


func get_net_profit_text() -> String:
	return _net_profit_label.text if _net_profit_label != null else ""


func get_margin_text() -> String:
	return _margin_label.text if _margin_label != null else ""


func _on_financial_accounting_changed(_summary: Dictionary) -> void:
	_refresh()


func _on_money_changed(_balance: int) -> void:
	_refresh()


func _refresh() -> void:
	if _gross_label == null:
		return
	var summary: Dictionary = GameState.get_financial_accounting()
	var gross_revenue: int = int(summary.get("gross_revenue", 0))
	var ingredient_expenses: int = int(summary.get("ingredient_expenses", 0))
	var other_income: int = int(summary.get("other_income", 0))
	var other_expenses: int = int(summary.get("other_expenses", 0))
	var total_expenses: int = int(summary.get("total_expenses", 0))
	var total_income: int = int(summary.get("total_income", gross_revenue + other_income))
	var net_profit: int = int(summary.get("net_profit", total_income - total_expenses))
	var completed_orders: int = int(summary.get("completed_orders", 0))
	var margin_percent: float = 0.0
	if total_income > 0:
		margin_percent = float(net_profit) * 100.0 / float(total_income)

	_gross_label.text = CurrencyFormatter.format_rupiah(gross_revenue)
	_ingredient_label.text = CurrencyFormatter.format_rupiah(ingredient_expenses)
	_other_income_label.text = CurrencyFormatter.format_rupiah(other_income)
	_other_expense_label.text = CurrencyFormatter.format_rupiah(other_expenses)
	_total_expenses_label.text = CurrencyFormatter.format_rupiah(total_expenses)
	_net_profit_label.text = CurrencyFormatter.format_rupiah(net_profit)
	_net_profit_label.add_theme_color_override(
		"font_color",
		COLOR_GREEN if net_profit >= 0 else COLOR_RED
	)
	_cash_label.text = CurrencyFormatter.format_rupiah(GameState.get_money())
	_lifetime_label.text = CurrencyFormatter.format_rupiah(GameState.get_total_earnings())
	_orders_label.text = str(completed_orders)
	_margin_label.text = "%.1f%%" % margin_percent
	_margin_label.add_theme_color_override(
		"font_color",
		COLOR_GREEN if margin_percent >= 0.0 else COLOR_RED
	)

	var safe_income: float = maxf(float(total_income), 1.0)
	_ingredient_bar.max_value = safe_income
	_ingredient_bar.value = clampf(float(ingredient_expenses), 0.0, safe_income)
	_other_expense_bar.max_value = safe_income
	_other_expense_bar.value = clampf(float(other_expenses), 0.0, safe_income)

	_refresh_transaction_list(summary.get("recent_transactions", []))
	_refresh_product_list(summary.get("product_totals", {}))


func _refresh_transaction_list(value: Variant) -> void:
	_clear_container(_transaction_list)
	if typeof(value) != TYPE_ARRAY:
		_show_empty_transaction_state()
		return
	var transactions: Array = value
	var visible_count: int = mini(transactions.size(), MAX_VISIBLE_TRANSACTIONS)
	for index in range(visible_count):
		var record_value: Variant = transactions[index]
		if typeof(record_value) != TYPE_DICTIONARY:
			continue
		_add_transaction_row(_transaction_list, record_value)
	_transaction_empty_label.visible = visible_count == 0
	if visible_count == 0:
		_transaction_empty_label.text = "Belum ada transaksi sejak pencatatan keuangan dimulai."


func _show_empty_transaction_state() -> void:
	_transaction_empty_label.visible = true
	_transaction_empty_label.text = "Riwayat transaksi belum tersedia."


func _add_transaction_row(parent: VBoxContainer, transaction: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 0)
	row.add_child(detail)

	var kind: String = str(transaction.get("type", ""))
	var kind_label: String = "PENJUALAN"
	match kind:
		"other_income":
			kind_label = "PENDAPATAN"
		"other_expense":
			kind_label = "PENGELUARAN"
	var title := _make_label(
		"%s  •  %s" % [kind_label, str(transaction.get("label", "Transaksi"))],
		9,
		COLOR_TEXT
	)
	detail.add_child(title)
	var timestamp: int = int(transaction.get("timestamp", 0))
	var time_text: String = (
		Time.get_datetime_string_from_unix_time(timestamp, true)
		if timestamp > 0
		else "Waktu tidak tersedia"
	)
	detail.add_child(_make_label(time_text, 8, COLOR_MUTED))

	var amount: int = int(transaction.get("amount", 0))
	var cash_delta: int = int(transaction.get("cash_delta", 0))
	var amount_text: String
	if kind == "sale":
		amount_text = "+%s bersih" % CurrencyFormatter.format_rupiah(cash_delta)
		amount_text += "\nKotor %s" % CurrencyFormatter.format_rupiah(amount)
	else:
		var sign_text: String = "+" if cash_delta >= 0 else "−"
		amount_text = "%s%s" % [sign_text, CurrencyFormatter.format_rupiah(absi(cash_delta))]
	var value_label := _make_label(
		amount_text,
		9,
		COLOR_GREEN if cash_delta >= 0 else COLOR_RED,
		HORIZONTAL_ALIGNMENT_RIGHT
	)
	value_label.custom_minimum_size = Vector2(150, 0)
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value_label)

	var separator := HSeparator.new()
	separator.add_theme_color_override("separator", COLOR_WOOD_LIGHT)
	parent.add_child(separator)


func _refresh_product_list(value: Variant) -> void:
	_clear_container(_product_list)
	if typeof(value) != TYPE_DICTIONARY:
		_product_empty_label.visible = true
		_product_empty_label.text = "Belum ada penjualan produk yang tercatat."
		return
	var product_totals: Dictionary = value
	var rows: Array[Dictionary] = []
	for product_id in product_totals.keys():
		var total_value: Variant = product_totals[product_id]
		if typeof(total_value) != TYPE_DICTIONARY:
			continue
		var total: Dictionary = total_value
		var gross: int = int(total.get("gross_revenue", 0))
		var ingredients: int = int(total.get("ingredient_expenses", 0))
		rows.append({
			"product_id": str(product_id),
			"product_name": str(total.get("product_name", product_id)),
			"completed_orders": int(total.get("completed_orders", 0)),
			"gross_revenue": gross,
			"ingredient_expenses": ingredients,
			"net_profit": gross - ingredients
		})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("net_profit", 0)) > int(b.get("net_profit", 0))
	)
	var visible_count: int = mini(rows.size(), MAX_VISIBLE_PRODUCTS)
	_product_empty_label.visible = visible_count == 0
	if visible_count == 0:
		_product_empty_label.text = "Belum ada penjualan produk yang tercatat."
		return
	for index in range(visible_count):
		var item: Dictionary = rows[index]
		var text := "%s  •  %d pesanan" % [
			str(item["product_name"]),
			int(item["completed_orders"])
		]
		var net: int = int(item["net_profit"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_product_list.add_child(row)
		var name_label := _make_label(text, 9, COLOR_TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(name_label)
		var profit_label := _make_label(
			CurrencyFormatter.format_rupiah(net),
			9,
			COLOR_GREEN if net >= 0 else COLOR_RED,
			HORIZONTAL_ALIGNMENT_RIGHT
		)
		profit_label.custom_minimum_size = Vector2(128, 0)
		row.add_child(profit_label)
		var separator := HSeparator.new()
		separator.add_theme_color_override("separator", COLOR_WOOD_LIGHT)
		_product_list.add_child(separator)


func _clear_container(container: VBoxContainer) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.035, 0.025, 0.018, 0.80)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var book := PanelContainer.new()
	book.name = "FinancialBook"
	book.set_anchors_preset(Control.PRESET_CENTER)
	book.offset_left = -430.0
	book.offset_top = -340.0
	book.offset_right = 430.0
	book.offset_bottom = 340.0
	book.custom_minimum_size = Vector2(860.0, 680.0)
	book.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_WOOD, COLOR_GOLD, 4, 8)
	)
	add_child(book)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	book.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)
	_build_header(column)
	_build_summary_grid(column)
	_build_profit_section(column)

	var lower_row := HBoxContainer.new()
	lower_row.add_theme_constant_override("separation", 8)
	lower_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(lower_row)
	_build_transactions_section(lower_row)
	_build_products_section(lower_row)

	var footer := _make_label(
		"Riwayat dan performa produk tercatat sejak Schema v13. Data transaksi sebelum migrasi tidak direkonstruksi.",
		8,
		COLOR_PAPER,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(footer)


func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	parent.add_child(header)
	var title_column := VBoxContainer.new()
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_column.add_theme_constant_override("separation", 1)
	header.add_child(title_column)
	title_column.add_child(_make_label("KEUANGAN RESTORAN", 18, COLOR_GOLD))
	title_column.add_child(_make_label(
		"Pantau arus kas, laba, transaksi, dan menu paling menguntungkan.",
		9,
		COLOR_PAPER
	))
	var close_button := _make_button("TUTUP", Vector2(68, 32))
	close_button.pressed.connect(close_panel)
	header.add_child(close_button)
	var separator := HSeparator.new()
	separator.add_theme_color_override("separator", COLOR_GOLD)
	parent.add_child(separator)


func _build_summary_grid(parent: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	_cash_label = _add_metric_card(grid, "SALDO SEKARANG", "Rp0")
	_gross_label = _add_metric_card(grid, "GROSS REVENUE", "Rp0")
	_net_profit_label = _add_metric_card(grid, "NET PROFIT", "Rp0")

	var expense_grid := GridContainer.new()
	expense_grid.columns = 3
	expense_grid.add_theme_constant_override("h_separation", 7)
	expense_grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(expense_grid)
	_total_expenses_label = _add_metric_card(expense_grid, "TOTAL EXPENSES", "Rp0")
	_ingredient_label = _add_metric_card(expense_grid, "BIAYA BAHAN BAKU", "Rp0")
	_other_expense_label = _add_metric_card(expense_grid, "PENGELUARAN LAIN", "Rp0")

	var additional_grid := GridContainer.new()
	additional_grid.columns = 3
	additional_grid.add_theme_constant_override("h_separation", 7)
	additional_grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(additional_grid)
	_other_income_label = _add_metric_card(additional_grid, "PENDAPATAN LAIN", "Rp0")
	_orders_label = _add_metric_card(additional_grid, "PESANAN SELESAI", "0")
	_lifetime_label = _add_metric_card(additional_grid, "LIFETIME EARNINGS", "Rp0")


func _build_profit_section(parent: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 1, 5)
	)
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := _make_label("RINGKASAN PROFITABILITAS", 9, COLOR_MUTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_margin_label = _make_label("Margin bersih 0.0%", 9, COLOR_GREEN, HORIZONTAL_ALIGNMENT_RIGHT)
	header.add_child(_margin_label)
	_ingredient_bar = _make_progress_bar(COLOR_RED)
	_other_expense_bar = _make_progress_bar(COLOR_WOOD_LIGHT)
	column.add_child(_make_label("Biaya bahan baku dibanding total pendapatan", 8, COLOR_TEXT))
	column.add_child(_ingredient_bar)
	column.add_child(_make_label("Pengeluaran lainnya dibanding total pendapatan", 8, COLOR_TEXT))
	column.add_child(_other_expense_bar)


func _build_transactions_section(parent: HBoxContainer) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD_LIGHT, 1, 5)
	)
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	column.add_child(_make_label("RIWAYAT TRANSAKSI TERBARU", 9, COLOR_MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 150)
	column.add_child(scroll)
	_transaction_list = VBoxContainer.new()
	_transaction_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_transaction_list)
	_transaction_empty_label = _make_label("Belum ada transaksi.", 9, COLOR_MUTED)
	_transaction_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_transaction_empty_label)


func _build_products_section(parent: HBoxContainer) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD_LIGHT, 1, 5)
	)
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	column.add_child(_make_label("PRODUK PALING MENGUNTUNGKAN", 9, COLOR_MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 150)
	column.add_child(scroll)
	_product_list = VBoxContainer.new()
	_product_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_product_list)
	_product_empty_label = _make_label("Belum ada penjualan produk.", 9, COLOR_MUTED)
	_product_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_product_empty_label)


func _add_metric_card(parent: GridContainer, title_text: String, initial_value: String) -> Label:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 55)
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD_LIGHT, 1, 5)
	)
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	card.add_child(column)
	column.add_child(_make_label(title_text, 8, COLOR_MUTED))
	var value := _make_label(initial_value, 14, COLOR_INK)
	column.add_child(value)
	return value


func _make_progress_bar(fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 0.0
	bar.custom_minimum_size = Vector2(0, 12)
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _make_stylebox(Color("#CDBB94"), COLOR_WOOD_LIGHT, 1, 3))
	bar.add_theme_stylebox_override("fill", _make_stylebox(fill_color, fill_color, 0, 3))
	return bar


func _make_label(
	label_text: String,
	font_size: int,
	font_color: Color,
	alignment: int = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label := Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	label.horizontal_alignment = alignment as HorizontalAlignment
	return label


func _make_button(button_text: String, minimum_size: Vector2) -> Button:
	var button := Button.new()
	button.text = button_text
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 10)
	button.add_theme_color_override("font_color", COLOR_PAPER)
	button.add_theme_color_override("font_hover_color", Color("#FFF1CD"))
	button.add_theme_stylebox_override("normal", _make_stylebox(COLOR_WOOD_LIGHT, COLOR_GOLD, 1, 4))
	button.add_theme_stylebox_override("hover", _make_stylebox(Color("#A77A4D"), COLOR_GOLD, 1, 4))
	button.add_theme_stylebox_override("pressed", _make_stylebox(Color("#493023"), COLOR_GOLD, 1, 4))
	return button


func _make_stylebox(
	background_color: Color,
	border_color: Color,
	border_width: int,
	corner_radius: int
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background_color
	style.border_color = border_color
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(corner_radius)
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style
