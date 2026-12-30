class_name CustomerAnalyticsPanel
extends Control

signal close_requested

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

const BEHAVIOR_LABELS: Dictionary = {
	"normal": "Normal",
	"patient": "Sabar",
	"impatient": "Tidak sabar",
	"food_enthusiast": "Pencinta kuliner"
}
const MAX_RECENT_EVENTS: int = 5

var _customer_system: Node
var _satisfaction_system: Node
var _reputation_system: Node
var _experience_system: Node
var _experience_snapshot: Dictionary = {}
var _configured: bool = false

# Operational counters are intentionally session-only. Persistent reputation
# and total review count continue to come from RestaurantReputationSystem.
var _customers_spawned: int = 0
var _customers_abandoned: int = 0
var _session_review_count: int = 0
var _session_score_total: int = 0
var _waiting_customers: int = 0
var _queue_capacity: int = 5
var _behavior_counts: Dictionary = {
	"normal": 0,
	"patient": 0,
	"impatient": 0,
	"food_enthusiast": 0,
	"other": 0
}
var _recent_events: Array[String] = []
var _reputation_score: int = 0
var _reputation_tier: String = "unrated"
var _total_reviews: int = 0
var _latest_mood: String = "Belum ada penilaian"

var _reputation_value_label: Label
var _reputation_tier_label: Label
var _reputation_progress: ProgressBar
var _customers_value_label: Label
var _reviews_value_label: Label
var _abandoned_value_label: Label
var _average_value_label: Label
var _queue_value_label: Label
var _total_reviews_value_label: Label
var _behavior_value_label: Label
var _mood_value_label: Label
var _recent_events_label: Label
var _journey_queue_wait_label: Label
var _journey_visit_duration_label: Label
var _journey_preference_match_label: Label
var _journey_outcomes_label: Label
var _journey_behavior_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_interface()
	hide()


func setup(
	customer_system: Node,
	satisfaction_system: Node,
	reputation_system: Node,
	experience_system: Node = null
) -> bool:
	if _configured:
		return false
	if not is_instance_valid(customer_system):
		return false
	if not is_instance_valid(satisfaction_system):
		return false
	if not is_instance_valid(reputation_system):
		return false
	if not customer_system.has_signal("customer_spawned"):
		return false
	if not customer_system.has_signal("customer_abandoned"):
		return false
	if not customer_system.has_signal("customer_count_changed"):
		return false
	if not satisfaction_system.has_signal("satisfaction_calculated"):
		return false
	if not reputation_system.has_signal("reputation_updated"):
		return false
	if is_instance_valid(experience_system):
		if not experience_system.has_signal("experience_updated"):
			return false
		if not experience_system.has_method("get_snapshot"):
			return false

	_customer_system = customer_system
	_satisfaction_system = satisfaction_system
	_reputation_system = reputation_system
	_experience_system = experience_system

	_customer_system.connect(
		"customer_spawned",
		_on_customer_spawned
	)
	_customer_system.connect(
		"customer_abandoned",
		_on_customer_abandoned
	)
	_customer_system.connect(
		"customer_count_changed",
		_on_customer_count_changed
	)
	_satisfaction_system.connect(
		"satisfaction_calculated",
		_on_satisfaction_calculated
	)
	_reputation_system.connect(
		"reputation_updated",
		_on_reputation_updated
	)
	if is_instance_valid(_experience_system):
		_experience_system.connect(
			"experience_updated",
			_on_experience_updated
		)
		var initial_experience: Variant = _experience_system.call("get_snapshot")
		if typeof(initial_experience) == TYPE_DICTIONARY:
			var initial_experience_dictionary: Dictionary = initial_experience
			_experience_snapshot = initial_experience_dictionary.duplicate(true)

	if _customer_system.has_method("get_waiting_customers"):
		_waiting_customers = int(
			_customer_system.call("get_waiting_customers")
		)
	if _customer_system.has_method("get_capacity"):
		_queue_capacity = maxi(
			int(_customer_system.call("get_capacity")),
			1
		)
	if _reputation_system.has_method("get_reputation_score"):
		_reputation_score = int(
			_reputation_system.call("get_reputation_score")
		)
	if _reputation_system.has_method("get_reputation_tier"):
		_reputation_tier = str(
			_reputation_system.call("get_reputation_tier")
		)
	if _reputation_system.has_method("get_total_reviews"):
		_total_reviews = int(
			_reputation_system.call("get_total_reviews")
		)

	_configured = true
	_refresh_interface()
	return true


func is_configured() -> bool:
	return _configured


func open_panel() -> bool:
	if not _configured or visible:
		return false
	_refresh_interface()
	show()
	return true


func close_panel() -> void:
	if not visible:
		return
	hide()
	close_requested.emit()


func toggle_panel() -> void:
	if visible:
		close_panel()
	else:
		open_panel()


func get_analytics_snapshot() -> Dictionary:
	var average_score: int = 0
	if _session_review_count > 0:
		average_score = roundi(
			float(_session_score_total) / float(_session_review_count)
		)

	return {
		"customers_spawned": _customers_spawned,
		"customers_abandoned": _customers_abandoned,
		"session_review_count": _session_review_count,
		"session_average_satisfaction": average_score,
		"waiting_customers": _waiting_customers,
		"queue_capacity": _queue_capacity,
		"behavior_counts": _behavior_counts.duplicate(true),
		"recent_events": _recent_events.duplicate(),
		"reputation_score": _reputation_score,
		"reputation_tier": _reputation_tier,
		"total_reviews": _total_reviews,
		"latest_mood": _latest_mood,
		"journey_metrics": _experience_snapshot.duplicate(true)
	}


func _on_customer_spawned(
	_customer_id: int,
	behavior_id: String,
	_patience_seconds: float
) -> void:
	_customers_spawned += 1
	var normalized_id: String = behavior_id.strip_edges().to_lower()
	if _behavior_counts.has(normalized_id):
		_behavior_counts[normalized_id] = int(
			_behavior_counts[normalized_id]
		) + 1
	else:
		_behavior_counts["other"] = int(_behavior_counts["other"]) + 1
	_refresh_interface()


func _on_customer_abandoned(
	customer_id: int,
	behavior_id: String
) -> void:
	_customers_abandoned += 1
	_add_recent_event(
		"Pelanggan #%d meninggalkan antrean (%s)." % [
			customer_id,
			_format_behavior_name(behavior_id)
		]
	)
	_refresh_interface()


func _on_customer_count_changed(waiting: int, capacity: int) -> void:
	_waiting_customers = maxi(waiting, 0)
	_queue_capacity = maxi(capacity, 1)
	_refresh_interface()


func _on_satisfaction_calculated(result: Dictionary) -> void:
	if result.is_empty():
		return
	var score: int = int(result.get("score", -1))
	if score < 20 or score > 100:
		return

	_session_review_count += 1
	_session_score_total += score
	_latest_mood = _get_mood_for_score(score)
	_add_recent_event(
		"Pesanan %s memperoleh kepuasan %d/100 (%s)." % [
			str(result.get("product_name", "Menu")),
			score,
			str(result.get("rating", "dinilai"))
		]
	)
	_refresh_interface()


func _on_reputation_updated(
	_snapshot: Dictionary,
	latest_review: Dictionary
) -> void:
	if is_instance_valid(_reputation_system):
		if _reputation_system.has_method("get_reputation_score"):
			_reputation_score = int(
				_reputation_system.call("get_reputation_score")
			)
		if _reputation_system.has_method("get_reputation_tier"):
			_reputation_tier = str(
				_reputation_system.call("get_reputation_tier")
			)
		if _reputation_system.has_method("get_total_reviews"):
			_total_reviews = int(
				_reputation_system.call("get_total_reviews")
			)

	if latest_review.has("reputation_score"):
		_reputation_score = int(latest_review["reputation_score"])
	if latest_review.has("reputation_tier"):
		_reputation_tier = str(latest_review["reputation_tier"])
	if latest_review.has("total_reviews"):
		_total_reviews = int(latest_review["total_reviews"])
	_refresh_interface()


func _on_experience_updated(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	_experience_snapshot = snapshot.duplicate(true)
	_refresh_interface()


func _add_recent_event(event_text: String) -> void:
	_recent_events.push_front(event_text)
	while _recent_events.size() > MAX_RECENT_EVENTS:
		_recent_events.pop_back()


func _refresh_interface() -> void:
	if _reputation_value_label == null:
		return

	_reputation_value_label.text = "%d / 100" % _reputation_score
	_reputation_tier_label.text = _format_reputation_tier(_reputation_tier)
	_reputation_progress.value = clampf(float(_reputation_score), 0.0, 100.0)
	_customers_value_label.text = str(_customers_spawned)
	_reviews_value_label.text = str(_session_review_count)
	_abandoned_value_label.text = str(_customers_abandoned)
	_total_reviews_value_label.text = str(_total_reviews)
	_queue_value_label.text = "%d / %d" % [
		_waiting_customers,
		_queue_capacity
	]
	var average_score: int = 0
	if _session_review_count > 0:
		average_score = roundi(
			float(_session_score_total) / float(_session_review_count)
		)
	_average_value_label.text = (
		"%d / 100" % average_score
		if _session_review_count > 0
		else "—"
	)
	_mood_value_label.text = _latest_mood
	_behavior_value_label.text = _build_behavior_summary()
	_recent_events_label.text = _build_recent_events_text()
	_refresh_journey_metrics()


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.035, 0.025, 0.018, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var book := PanelContainer.new()
	book.name = "AnalyticsBook"
	book.set_anchors_preset(Control.PRESET_CENTER)
	book.offset_left = -330.0
	book.offset_top = -340.0
	book.offset_right = 330.0
	book.offset_bottom = 340.0
	book.custom_minimum_size = Vector2(660.0, 680.0)
	book.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_WOOD, COLOR_GOLD, 4, 8)
	)
	add_child(book)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	book.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	margin.add_child(column)

	_build_header(column)
	_build_reputation_section(column)
	_build_metric_grid(column)
	_build_journey_section(column)
	_build_behavior_section(column)
	_build_recent_activity_section(column)

	var footer := _make_label(
		"Statistik operasional dihitung sejak sesi ini dimulai. Reputasi dan total ulasan tersimpan.",
		9,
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
	title_column.add_child(_make_label(
		"PENGALAMAN & ANALITIK PELANGGAN",
		17,
		COLOR_GOLD
	))
	title_column.add_child(_make_label(
		"Pantau kepuasan, reputasi, antrean, dan karakter pelanggan.",
		9,
		COLOR_PAPER
	))

	var close_button := _make_button("TUTUP", Vector2(66, 32))
	close_button.name = "CloseButton"
	close_button.pressed.connect(close_panel)
	header.add_child(close_button)

	var separator := HSeparator.new()
	separator.add_theme_color_override("separator", COLOR_GOLD)
	parent.add_child(separator)


func _build_reputation_section(parent: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.name = "ReputationCard"
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 2, 6)
	)
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 2)
	row.add_child(left)
	left.add_child(_make_label("REPUTASI RESTORAN", 10, COLOR_MUTED))
	_reputation_tier_label = _make_label("Belum ada ulasan", 17, COLOR_TEXT)
	left.add_child(_reputation_tier_label)
	_reputation_progress = ProgressBar.new()
	_reputation_progress.min_value = 0.0
	_reputation_progress.max_value = 100.0
	_reputation_progress.value = 0.0
	_reputation_progress.custom_minimum_size = Vector2(0, 15)
	_reputation_progress.show_percentage = false
	_reputation_progress.add_theme_stylebox_override(
		"background",
		_make_stylebox(Color("#CDBB94"), COLOR_WOOD_LIGHT, 1, 3)
	)
	_reputation_progress.add_theme_stylebox_override(
		"fill",
		_make_stylebox(COLOR_GREEN, COLOR_GREEN, 0, 3)
	)
	left.add_child(_reputation_progress)

	_reputation_value_label = _make_label("0 / 100", 24, COLOR_INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_reputation_value_label.custom_minimum_size = Vector2(112, 0)
	_reputation_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_reputation_value_label)


func _build_metric_grid(parent: VBoxContainer) -> void:
	var grid := GridContainer.new()
	grid.name = "MetricGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 7)
	parent.add_child(grid)

	_customers_value_label = _add_metric_card(
		grid,
		"PELANGGAN DATANG",
		"0"
	)
	_reviews_value_label = _add_metric_card(
		grid,
		"ULASAN SESI INI",
		"0"
	)
	_abandoned_value_label = _add_metric_card(
		grid,
		"MENINGGALKAN ANTREAN",
		"0"
	)
	_average_value_label = _add_metric_card(
		grid,
		"RATA-RATA KEPUASAN",
		"—"
	)
	_queue_value_label = _add_metric_card(
		grid,
		"ANTREAN SAAT INI",
		"0 / 5"
	)
	_total_reviews_value_label = _add_metric_card(
		grid,
		"TOTAL ULASAN TERSIMPAN",
		"0"
	)


func _add_metric_card(
	parent: GridContainer,
	title_text: String,
	initial_value: String
) -> Label:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 59)
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD_LIGHT, 1, 5)
	)
	parent.add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 1)
	card.add_child(column)
	column.add_child(_make_label(title_text, 8, COLOR_MUTED))
	var value_label := _make_label(initial_value, 17, COLOR_TEXT)
	column.add_child(value_label)
	return value_label


func _build_journey_section(parent: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.name = "CustomerJourneyCard"
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 1, 5)
	)
	parent.add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	column.add_child(_make_label("PERJALANAN PELANGGAN — SESI INI", 9, COLOR_MUTED))

	var grid := GridContainer.new()
	grid.name = "JourneyMetricGrid"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	column.add_child(grid)
	_journey_queue_wait_label = _add_metric_card(grid, "RATA-RATA ANTREAN", "—")
	_journey_visit_duration_label = _add_metric_card(grid, "DURASI KUNJUNGAN", "—")
	_journey_preference_match_label = _add_metric_card(grid, "PREFERENSI COCOK", "—")

	_journey_outcomes_label = _make_label(
		"Selesai 0  •  Meninggalkan antrean 0  •  Sedang dilayani 0",
		9,
		COLOR_TEXT
	)
	_journey_outcomes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_journey_outcomes_label)
	_journey_behavior_label = _make_label(
		"Kepuasan per tipe pelanggan: belum ada data.",
		8,
		COLOR_MUTED
	)
	_journey_behavior_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_journey_behavior_label)


func _refresh_journey_metrics() -> void:
	if _journey_queue_wait_label == null:
		return
	var queue_samples: int = int(_experience_snapshot.get("queue_wait_samples", 0))
	var visit_samples: int = int(_experience_snapshot.get("visit_duration_samples", 0))
	var queue_average: float = float(_experience_snapshot.get("average_queue_wait_seconds", -1.0))
	var visit_average: float = float(_experience_snapshot.get("average_visit_duration_seconds", -1.0))
	var preference_rate: float = float(_experience_snapshot.get("preference_match_rate_percent", -1.0))
	_journey_queue_wait_label.text = (
		"%.1f dtk" % queue_average if queue_samples > 0 else "—"
	)
	_journey_visit_duration_label.text = (
		"%.1f dtk" % visit_average if visit_samples > 0 else "—"
	)
	_journey_preference_match_label.text = (
		"%.1f%%" % preference_rate if preference_rate >= 0.0 else "—"
	)
	_journey_outcomes_label.text = "Selesai %d  •  Meninggalkan antrean %d  •  Aktif %d" % [
		int(_experience_snapshot.get("journeys_completed", 0)),
		int(_experience_snapshot.get("customers_abandoned", 0)),
		int(_experience_snapshot.get("active_journeys", 0))
	]
	_journey_behavior_label.text = _build_journey_behavior_summary()


func _build_journey_behavior_summary() -> String:
	var behavior_metrics_value: Variant = _experience_snapshot.get("behavior_metrics", {})
	if typeof(behavior_metrics_value) != TYPE_DICTIONARY:
		return "Kepuasan per tipe pelanggan: belum ada data."
	var behavior_metrics: Dictionary = behavior_metrics_value
	if behavior_metrics.is_empty():
		return "Kepuasan per tipe pelanggan: belum ada data."
	var parts: Array[String] = []
	for behavior_id in ["normal", "patient", "impatient", "food_enthusiast"]:
		if not behavior_metrics.has(behavior_id):
			continue
		var metric_value: Variant = behavior_metrics.get(behavior_id, {})
		if typeof(metric_value) != TYPE_DICTIONARY:
			continue
		var metric: Dictionary = metric_value
		var completed_count: int = int(metric.get("completed", 0))
		var average_score: int = int(metric.get("average_satisfaction", -1))
		if completed_count <= 0 or average_score < 0:
			continue
		parts.append("%s %d/100" % [str(BEHAVIOR_LABELS.get(behavior_id, behavior_id)), average_score])
	if parts.is_empty():
		return "Kepuasan per tipe pelanggan: menunggu pesanan selesai."
	return "Kepuasan per tipe: " + "  •  ".join(PackedStringArray(parts))


func _build_behavior_section(parent: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER_DARK, COLOR_WOOD_LIGHT, 1, 5)
	)
	parent.add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	card.add_child(column)
	column.add_child(_make_label(
		"PROFIL PELANGGAN — SESI INI",
		9,
		COLOR_MUTED
	))
	_behavior_value_label = _make_label("Normal 0  •  Sabar 0  •  Tidak sabar 0  •  Pencinta kuliner 0", 10, COLOR_TEXT)
	_behavior_value_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_behavior_value_label)
	_mood_value_label = _make_label("Mood terbaru: Belum ada penilaian", 9, COLOR_GREEN)
	column.add_child(_mood_value_label)


func _build_recent_activity_section(parent: VBoxContainer) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		_make_stylebox(COLOR_PAPER, COLOR_WOOD_LIGHT, 1, 5)
	)
	parent.add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 3)
	card.add_child(column)
	column.add_child(_make_label("AKTIVITAS TERBARU", 9, COLOR_MUTED))
	_recent_events_label = _make_label(
		"Belum ada aktivitas pelanggan pada sesi ini.",
		9,
		COLOR_TEXT
	)
	_recent_events_label.custom_minimum_size = Vector2(0, 50)
	_recent_events_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_recent_events_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	column.add_child(_recent_events_label)


func _build_behavior_summary() -> String:
	var summary_parts: Array[String] = []
	for behavior_id in ["normal", "patient", "impatient", "food_enthusiast"]:
		var label_text: String = str(BEHAVIOR_LABELS[behavior_id])
		var count: int = int(_behavior_counts.get(behavior_id, 0))
		summary_parts.append("%s %d" % [label_text, count])
	var other_count: int = int(_behavior_counts.get("other", 0))
	if other_count > 0:
		summary_parts.append("Lainnya %d" % other_count)
	return "  •  ".join(PackedStringArray(summary_parts))


func _build_recent_events_text() -> String:
	if _recent_events.is_empty():
		return "Belum ada aktivitas pelanggan pada sesi ini."
	var lines: PackedStringArray = PackedStringArray()
	for event_text in _recent_events:
		lines.append("• " + event_text)
	return "\n".join(lines)


func _get_mood_for_score(score: int) -> String:
	if score >= 90:
		return "Senang"
	if score >= 75:
		return "Puas"
	if score >= 55:
		return "Biasa"
	return "Kecewa"


func _format_behavior_name(behavior_id: String) -> String:
	var normalized_id: String = behavior_id.strip_edges().to_lower()
	return str(BEHAVIOR_LABELS.get(normalized_id, "Lainnya"))


func _format_reputation_tier(tier: String) -> String:
	var tier_labels: Dictionary = {
		"unrated": "Belum ada ulasan",
		"poor": "Perlu ditingkatkan",
		"average": "Cukup",
		"good": "Baik",
		"excellent": "Sangat baik",
		"outstanding": "Istimewa"
	}
	return str(tier_labels.get(tier, "Belum ada ulasan"))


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
	button.add_theme_stylebox_override(
		"normal",
		_make_stylebox(COLOR_WOOD_LIGHT, COLOR_GOLD, 1, 4)
	)
	button.add_theme_stylebox_override(
		"hover",
		_make_stylebox(Color("#A77A4D"), COLOR_GOLD, 1, 4)
	)
	button.add_theme_stylebox_override(
		"pressed",
		_make_stylebox(Color("#493023"), COLOR_GOLD, 1, 4)
	)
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
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style
