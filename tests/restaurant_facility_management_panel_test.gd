extends Node

const FACILITY_PANEL_SCENE: PackedScene = preload(
	"res://scenes/ui/production_station_panel.tscn"
)


class MockAutomaticExpansionSource:
	extends Node

	var chunks: Array[Dictionary] = []

	func get_automatic_expansion_chunks() -> Array[Dictionary]:
		return chunks.duplicate(true)


func _ready() -> void:
	var effect_system := RestaurantFacilityEffectSystem.new()
	add_child(effect_system)
	assert(effect_system.setup(13))

	var expansion_source := MockAutomaticExpansionSource.new()
	expansion_source.chunks = [
		{"business_level": 11, "chunk_type": "dining_area"},
		{"business_level": 12, "chunk_type": "kitchen"},
		{"business_level": 13, "chunk_type": "regional_pavilion"}
	]
	add_child(expansion_source)

	var panel := FACILITY_PANEL_SCENE.instantiate() as ProductionStationPanel
	add_child(panel)
	assert(panel.configure_facility_analytics(effect_system, expansion_source))
	print("[PASS] Facility analytics panel configures from runtime effects and saved expansion ownership")

	assert(panel.get_facility_row_count() == 40)
	print("[PASS] Facility analytics lists every automatic facility from Level 11 through Level 50")

	assert(panel.get_facility_unlocked_count() == 3)
	assert(panel.get_facility_row_status(11) == "AKTIF")
	assert(panel.get_facility_row_status(13) == "AKTIF")
	assert(panel.get_facility_row_status(14) == "TERKUNCI")
	assert(panel.get_facility_row_status(50) == "TERKUNCI")
	print("[PASS] Facility statuses reflect persisted expansion records rather than level guesses")

	assert(panel.get_facility_summary_text().contains("LEVEL BISNIS 13"))
	assert(panel.get_facility_summary_text().contains("3 / 40"))
	assert(panel.get_facility_row_effect_text(12).contains("produksi +3%"))
	print("[PASS] Summary and per-facility production contribution are accurate at Level 13")

	panel.open_panel()
	panel.show_facility_analytics_page()
	assert(panel.visible)
	assert(panel.is_facility_page_visible())
	print("[PASS] Facility analytics tab opens inside the existing FASILITAS panel")

	assert(effect_system.refresh_for_business_level(14))
	expansion_source.chunks.append({
		"business_level": 14,
		"chunk_type": "garden"
	})
	panel.refresh_facility_analytics()
	assert(panel.get_facility_unlocked_count() == 4)
	assert(panel.get_facility_row_status(14) == "AKTIF")
	assert(panel.get_facility_row_effect_text(14).contains("Kepuasan +1 poin"))
	assert(panel.get_facility_satisfaction_total_text() == "+1 poin")
	print("[PASS] Analytics refreshes after a new expansion and exposes its satisfaction bonus")

	assert(panel.get_facility_row_status(15) == "TERKUNCI")
	print("[PASS] Future facilities remain locked until their expansion records are restored")

	panel.close_panel()
	assert(not panel.visible)
	print("[PASS] Facility analytics panel closes through its existing modal lifecycle")

	print("[SUCCESS] All RestaurantFacilityManagementPanel tests passed! (8 checks)")
	get_tree().quit(0)
