class_name BusinessUpgradePanel
extends Control

signal close_requested

const CurrencyFormatter = preload(
	"res://scripts/utils/currency_formatter.gd"
)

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

var _progression: BusinessProgressionSystem
var _feedback_override: String = ""

var _current_level_label: Label
var _current_name_label: Label
var _current_description_label: Label
var _target_level_label: Label
var _target_name_label: Label
var _target_description_label: Label
var _balance_label: Label
var _earnings_label: Label
var _capacity_label: Label
var _status_label: Label
var _upgrade_button: Button
var _balance_progress: ProgressBar
var _earnings_progress: ProgressBar
var _requirements_heading: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_interface()
	hide()


func setup(progression_system: BusinessProgressionSystem) -> bool:
	if _progression != null:
		return false
	if not is_instance_valid(progression_system):
		return false
	if not progression_system.is_initialized():
		return false

	_progression = progression_system

	if not GameState.money_changed.is_connected(_on_game_state_changed):
		GameState.money_changed.connect(_on_game_state_changed)
	if not GameState.business_level_changed.is_connected(_on_game_state_changed):
		GameState.business_level_changed.connect(_on_game_state_changed)
	if not _progression.business_level_upgraded.is_connected(_on_business_level_upgraded):
		_progression.business_level_upgraded.connect(_on_business_level_upgraded)
	if not _progression.upgrade_rejected.is_connected(_on_upgrade_rejected):
		_progression.upgrade_rejected.connect(_on_upgrade_rejected)

	_refresh()
	return true


func open_panel() -> void:
	if not is_instance_valid(_progression):
		return
	_feedback_override = ""
	_refresh()
	show()


func close_panel() -> void:
	if not visible:
		return
	hide()
	close_requested.emit()


func is_upgrade_button_disabled() -> bool:
	return _upgrade_button == null or _upgrade_button.disabled


func get_upgrade_button() -> Button:
	return _upgrade_button


func get_current_level_name() -> String:
	return _current_name_label.text if _current_name_label != null else ""


func get_target_level_name() -> String:
	return _target_name_label.text if _target_name_label != null else ""


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func get_balance_text() -> String:
	return _balance_label.text if _balance_label != null else ""


func get_earnings_text() -> String:
	return _earnings_label.text if _earnings_label != null else ""


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.035, 0.025, 0.018, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var book := PanelContainer.new()
	book.name = "BusinessBook"
	book.set_anchors_preset(Control.PRESET_CENTER)
	book.offset_left = -286.0
	book.offset_top = -238.0
	book.offset_right = 286.0
	book.offset_bottom = 238.0
	book.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_WOOD, COLOR_GOLD, 4, 8)
	)
	add_child(book)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	book.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)

	_build_header(column)
	_build_business_cards(column)
	_build_requirements(column)
	_build_footer(column)


func _build_header(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	parent.add_child(header)

	var title_column := VBoxContainer.new()
	title_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_column.add_theme_constant_override("separation", 1)
	header.add_child(title_column)

	title_column.add_child(_make_label(
		"PERKEMBANGAN USAHA",
		17,
		COLOR_GOLD
	))
	title_column.add_child(_make_label(
		"Bangun bisnis kecil menjadi restoran kebanggaan Nusantara.",
		10,
		COLOR_PAPER
	))

	var close_button := _make_button("X", Vector2(38, 34))
	close_button.name = "CloseButton"
	close_button.pressed.connect(close_panel)
	header.add_child(close_button)

	var separator := HSeparator.new()
	separator.add_theme_color_override("separator", COLOR_GOLD)
	parent.add_child(separator)


func _build_business_cards(parent: VBoxContainer) -> void:
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 8)
	parent.add_child(cards)

	var current_card := _make_card(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT)
	cards.add_child(current_card)
	var current_column := VBoxContainer.new()
	current_column.add_theme_constant_override("separation", 3)
	current_card.add_child(current_column)

	_current_level_label = _make_label("BISNIS SAAT INI", 9, COLOR_MUTED)
	current_column.add_child(_current_level_label)
	_current_name_label = _make_label("Gerobak Dorong", 18, COLOR_TEXT)
	current_column.add_child(_current_name_label)
	_current_description_label = _make_label("", 9, COLOR_MUTED)
	_current_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	current_column.add_child(_current_description_label)

	var target_card := _make_card(COLOR_PAPER, COLOR_GOLD)
	cards.add_child(target_card)
	var target_column := VBoxContainer.new()
	target_column.add_theme_constant_override("separation", 3)
	target_card.add_child(target_column)

	_target_level_label = _make_label("PENINGKATAN BERIKUTNYA", 9, COLOR_MUTED)
	target_column.add_child(_target_level_label)
	_target_name_label = _make_label("Warung Tenda", 18, COLOR_TEXT)
	target_column.add_child(_target_name_label)
	_target_description_label = _make_label("", 9, COLOR_MUTED)
	_target_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	target_column.add_child(_target_description_label)


func _build_requirements(parent: VBoxContainer) -> void:
	var requirements := PanelContainer.new()
	requirements.name = "RequirementsPanel"
	requirements.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 2, 6)
	)
	parent.add_child(requirements)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	requirements.add_child(column)

	_requirements_heading = _make_label(
		"SYARAT PENINGKATAN",
		10,
		COLOR_INK
	)
	column.add_child(_requirements_heading)

	_balance_label = _make_label("", 10, COLOR_TEXT)
	column.add_child(_balance_label)
	_balance_progress = _make_progress_bar()
	column.add_child(_balance_progress)

	_earnings_label = _make_label("", 10, COLOR_TEXT)
	column.add_child(_earnings_label)
	_earnings_progress = _make_progress_bar()
	column.add_child(_earnings_progress)

	_capacity_label = _make_label("", 9, COLOR_MUTED)
	_capacity_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_capacity_label)


func _build_footer(parent: VBoxContainer) -> void:
	_status_label = _make_label(
		"Periksa persyaratan untuk melanjutkan.",
		10,
		COLOR_TEXT,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(_status_label)

	_upgrade_button = _make_button(
		"TINGKATKAN BISNIS",
		Vector2(0, 44)
	)
	_upgrade_button.name = "UpgradeBusinessButton"
	_upgrade_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upgrade_button.add_theme_color_override("font_color", COLOR_PAPER)
	_upgrade_button.add_theme_color_override("font_disabled_color", COLOR_PAPER_DARK)
	_upgrade_button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(COLOR_GREEN, COLOR_INK, 2, 5)
	)
	_upgrade_button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(Color("#82945F"), COLOR_GOLD, 2, 5)
	)
	_upgrade_button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(Color("#53663F"), COLOR_GOLD, 2, 5)
	)
	_upgrade_button.add_theme_stylebox_override(
		"disabled",
		_make_stylebox(Color("#A99D80"), COLOR_WOOD_LIGHT, 1, 5)
	)
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	parent.add_child(_upgrade_button)

	var footer := _make_label(
		"SETIAP LANGKAH MEMBANGUN CERITA BARU",
		8,
		COLOR_GOLD,
		HORIZONTAL_ALIGNMENT_CENTER
	)
	parent.add_child(footer)


func _refresh() -> void:
	if not is_instance_valid(_progression):
		return
	if _upgrade_button == null:
		return

	var preview: Dictionary = _progression.get_upgrade_preview()
	var current_data: BusinessLevelData = _progression.get_current_level_data()
	var next_data: BusinessLevelData = _progression.get_next_level_data()

	if preview.is_empty() or current_data == null:
		return

	_current_level_label.text = "LEVEL %d · BISNIS SAAT INI" % current_data.level
	_current_name_label.text = current_data.display_name
	_current_description_label.text = current_data.description

	var current_balance: int = int(preview.get("current_balance", 0))
	var total_earnings: int = int(preview.get("total_earnings", 0))

	if next_data == null:
		_target_level_label.text = "PUNCAK PERKEMBANGAN"
		_target_name_label.text = "Level Maksimum"
		_target_description_label.text = "Bisnis telah mencapai tingkat tertinggi dalam katalog saat ini."
		_balance_label.text = "Saldo tersedia: %s" % CurrencyFormatter.format_rupiah(current_balance)
		_earnings_label.text = "Total pendapatan: %s" % CurrencyFormatter.format_rupiah(total_earnings)
		_balance_progress.value = 100.0
		_earnings_progress.value = 100.0
		_requirements_heading.text = "PROGRES BISNIS SELESAI"
		_capacity_label.text = "Kapasitas saat ini: %d pelanggan · %d pegawai · %d slot menu" % [
			current_data.max_customer_capacity,
			current_data.max_employee_capacity,
			current_data.max_active_menu_slots
		]
		_upgrade_button.text = "LEVEL MAKSIMUM"
		_upgrade_button.disabled = true
		_status_label.text = "Kamu telah mencapai level bisnis maksimum."
		return

	_target_level_label.text = "TARGET LEVEL %d" % next_data.level
	_target_name_label.text = next_data.display_name
	_target_description_label.text = next_data.description

	var upgrade_cost: int = int(preview.get("upgrade_cost", 0))
	var required_earnings: int = int(preview.get("required_total_earnings", 0))

	_balance_label.text = "Saldo: %s / %s" % [
		CurrencyFormatter.format_rupiah(current_balance),
		CurrencyFormatter.format_rupiah(upgrade_cost)
	]
	_earnings_label.text = "Pendapatan total: %s / %s" % [
		CurrencyFormatter.format_rupiah(total_earnings),
		CurrencyFormatter.format_rupiah(required_earnings)
	]

	_balance_progress.value = _get_progress_percent(current_balance, upgrade_cost)
	_earnings_progress.value = _get_progress_percent(total_earnings, required_earnings)

	_capacity_label.text = "Setelah upgrade: %d pelanggan · %d pegawai · %d slot menu" % [
		next_data.max_customer_capacity,
		next_data.max_employee_capacity,
		next_data.max_active_menu_slots
	]

	var can_upgrade: bool = bool(preview.get("can_upgrade", false))
	var reason: String = str(preview.get("reason", ""))
	_upgrade_button.disabled = not can_upgrade
	_upgrade_button.text = "TINGKATKAN BISNIS · %s" % CurrencyFormatter.format_rupiah(upgrade_cost)
	_status_label.text = _get_reason_text(reason)

	if not _feedback_override.is_empty():
		_status_label.text = _feedback_override


func _get_progress_percent(current_value: int, required_value: int) -> float:
	if required_value <= 0:
		return 100.0
	return clampf(float(current_value) / float(required_value) * 100.0, 0.0, 100.0)


func _get_reason_text(reason: String) -> String:
	match reason:
		BusinessProgressionSystem.REASON_NONE:
			return "Semua persyaratan terpenuhi. Bisnis siap ditingkatkan."
		BusinessProgressionSystem.REASON_EARNINGS_REQUIREMENT:
			return "Total pendapatan belum memenuhi persyaratan."
		BusinessProgressionSystem.REASON_INSUFFICIENT_FUNDS:
			return "Saldo belum mencukupi untuk membayar peningkatan."
		BusinessProgressionSystem.REASON_MAX_LEVEL:
			return "Kamu telah mencapai level bisnis maksimum."
		BusinessProgressionSystem.REASON_SAVE_SESSION_INACTIVE:
			return "Sesi penyimpanan tidak aktif. Peningkatan dinonaktifkan."
		_:
			return "Peningkatan belum dapat dilakukan. Periksa kembali persyaratan."


func _on_upgrade_pressed() -> void:
	if not is_instance_valid(_progression):
		return
	_feedback_override = ""
	_progression.try_upgrade()
	_refresh()


func _on_game_state_changed(_value: int) -> void:
	_feedback_override = ""
	_refresh()


func _on_business_level_upgraded(
	_previous_level: int,
	new_level: int,
	_remaining_balance: int
) -> void:
	_feedback_override = "Selamat! Bisnis berhasil naik ke Level %d." % new_level
	_refresh()


func _on_upgrade_rejected(
	_current_level: int,
	_target_level: int,
	reason: String
) -> void:
	_feedback_override = _get_reason_text(reason)
	_refresh()


func _make_card(
	background: Color,
	border: Color
) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size = Vector2(0, 92)
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(background, border, 2, 6)
	)
	return card


func _make_progress_bar() -> ProgressBar:
	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return bar


func _make_label(
	value: String,
	font_size: int,
	font_color: Color,
	alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT
) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)
	label.horizontal_alignment = alignment
	return label


func _make_button(
	value: String,
	minimum_size: Vector2
) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = minimum_size
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 11)
	button.add_theme_color_override("font_color", COLOR_TEXT)
	button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD_LIGHT, 1, 4)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(Color("#FFF2D0"), COLOR_GOLD, 2, 4)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(Color("#E0C99A"), COLOR_WOOD, 2, 4)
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
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(0)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style
