
extends Node

const CATALOG_DATA = preload(
	"res://data/products/product_catalog.tres"
)

const MENU_SCENE = preload(
	"res://scenes/ui/menu_management_panel.tscn"
)


func _ready() -> void:
	# Preserve actual player economy.
	var original_snapshot: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)

	assert(not original_snapshot.is_empty())

	# Isolated test balance.
	_set_test_economy(400000, 3)

	var unlock_system := ProductUnlockSystem.new()
	add_child(unlock_system)

	assert(unlock_system.setup(CATALOG_DATA))

	# Prepare products for menu testing.
	assert(unlock_system.unlock_product("es_jeruk"))
	assert(unlock_system.unlock_product("kopi_tubruk"))
	assert(unlock_system.unlock_product("nasi_goreng"))

	# Initialize active menu system.
	var menu_system := ProductMenuSystem.new()
	add_child(menu_system)

	assert(
		menu_system.setup(
			CATALOG_DATA,
			unlock_system,
			["drink_counter"],
			2
		)
	)

	# Instantiate UI.
	var panel: MenuManagementPanel = (
		MENU_SCENE.instantiate()
	)

	add_child(panel)

	# Test 1: UI configuration.
	assert(
		panel.configure(
			CATALOG_DATA,
			unlock_system,
			menu_system
		)
	)

	print("[PASS] Menu panel initialization")

	# Test 2: Initial hidden state.
	assert(not panel.visible)

	print("[PASS] Initial menu visibility")

	# Test 3: Open menu.
	panel.open_panel()

	assert(panel.visible)

	print("[PASS] Menu panel opening")

	# Test 4: Product collection.
	assert(panel.get_visible_product_count() == 60)

	print("[PASS] Product collection display")

	# Test 5: Regional filter control and broad group filtering.
	var region_button: OptionButton = panel.find_child(
		"RegionFilterButton",
		true,
		false
	) as OptionButton
	assert(region_button != null)
	assert(region_button.item_count == 9)
	assert(region_button.get_item_metadata(0) == "all")

	assert(panel.set_region_filter("sumatra"))
	assert(panel.get_region_filter() == "sumatra")
	assert(panel.get_visible_product_count() == 9)
	assert(region_button.get_item_metadata(region_button.selected) == "sumatra")

	assert(panel.set_region_filter("jawa"))
	assert(panel.get_visible_product_count() == 20)
	assert(panel.set_region_filter("kalimantan"))
	assert(panel.get_visible_product_count() == 7)
	assert(panel.set_region_filter("sulawesi"))
	assert(panel.get_visible_product_count() == 8)
	assert(panel.set_region_filter("bali_nusa_tenggara"))
	assert(panel.get_visible_product_count() == 6)
	assert(panel.set_region_filter("maluku_papua"))
	assert(panel.get_visible_product_count() == 5)
	assert(panel.set_region_filter("national"))
	assert(panel.get_visible_product_count() == 5)

	var kalimantan_index: int = -1
	for index in range(region_button.item_count):
		if region_button.get_item_metadata(index) == "kalimantan":
			kalimantan_index = index
			break
	assert(kalimantan_index >= 0)
	region_button.select(kalimantan_index)
	region_button.item_selected.emit(kalimantan_index)
	assert(panel.get_region_filter() == "kalimantan")
	assert(panel.get_visible_product_count() == 7)

	print("[PASS] Regional dropdown and all current region groups filter correctly")

	# Test 6: Invalid regional filter.
	assert(not panel.set_region_filter("unknown_region"))
	assert(panel.get_visible_product_count() == 7)

	print("[PASS] Invalid regional filter protection")

	# Test 7: Region and category can be combined.
	assert(panel.set_region_filter("jawa"))
	assert(panel.set_category_filter("food"))
	panel.set_search_query("soto")
	assert(panel.get_visible_product_count() == 2)
	panel.set_search_query("")
	assert(panel.set_category_filter("all"))
	assert(panel.set_region_filter("all"))
	assert(panel.get_visible_product_count() == 60)
	panel.set_search_query("Banyumas")
	assert(panel.get_visible_product_count() == 1)
	panel.set_search_query("")
	assert(panel.get_visible_product_count() == 60)

	print("[PASS] Region, category, and search filters combine and reset correctly")

	# Test 8: Drink category.
	assert(panel.set_category_filter("drink"))
	assert(panel.get_visible_product_count() == 9)

	print("[PASS] Drink category filtering")

	# Test 9: Food category.
	assert(panel.set_category_filter("food"))
	assert(panel.get_visible_product_count() == 51)

	print("[PASS] Food category filtering")

	# Test 10: Invalid category.
	assert(
		not panel.set_category_filter("unknown")
	)

	assert(panel.get_visible_product_count() == 51)

	print("[PASS] Invalid category protection")

	# Test 11: Search.
	panel.set_category_filter("all")
	panel.set_search_query("goreng")

	assert(panel.get_visible_product_count() == 3)

	print("[PASS] Product search")

	# Test 12: Combined filtering.
	panel.set_category_filter("food")

	assert(panel.get_visible_product_count() == 3)

	print("[PASS] Combined search and category filtering")

	assert(panel.set_category_filter("snack"))
	panel.set_search_query("")
	assert(panel.get_visible_product_count() == 9)

	print("[PASS] Snack dish-type filtering")


	# Test 13: Empty results.
	panel.set_category_filter("drink")
	panel.set_search_query("menu_yang_tidak_ada")

	assert(panel.get_visible_product_count() == 0)

	print("[PASS] Empty search result handling")

	# Test 14: Reset search.
	panel.set_category_filter("all")
	panel.set_search_query("")

	assert(panel.get_visible_product_count() == 60)

	print("[PASS] Search reset")

	# Test 15: Product selection.
	assert(panel.select_product("nasi_goreng"))
	await get_tree().process_frame

	assert(
		panel.get_selected_product_id()
		== "nasi_goreng"
	)

	print("[PASS] Product detail selection")

	assert(panel.select_product("sate_lilit"))
	await get_tree().process_frame
	var station_detail: Label = panel.get("_detail_station_value") as Label
	assert(station_detail != null)
	assert(station_detail.text == "Panggangan")
	print("[PASS] Grill products display the localized station name")

	var detail_icon: TextureRect = panel.find_child("DetailProductIcon", true, false) as TextureRect
	assert(detail_icon != null)
	assert(detail_icon.texture != null)
	assert(detail_icon.texture.get_width() == 128)

	var product_grid: GridContainer = panel.find_child("ProductGrid", true, false) as GridContainer
	assert(product_grid != null)
	assert(product_grid.get_child_count() == 60)
	var first_card_icon: TextureRect = product_grid.get_child(0).find_child("ProductIcon", true, false) as TextureRect
	assert(first_card_icon != null)
	assert(first_card_icon.texture != null)
	assert(first_card_icon.texture.get_width() == 64)

	print("[PASS] Menu cards and detail display the food icons")


	# Test 16: Unknown selection.
	assert(
		not panel.select_product("unknown_product")
	)

	assert(
		panel.get_selected_product_id()
		== "sate_lilit"
	)

	print("[PASS] Unknown product selection protection")

	# Test 17: Unlock integration.
	assert(unlock_system.is_unlocked("es_teh"))
	assert(unlock_system.is_unlocked("es_jeruk"))
	assert(not unlock_system.is_unlocked("bakso"))

	print("[PASS] Product unlock state integration")

	# Test 18: Initial active menu.
	assert(menu_system.is_product_active("es_teh"))
	assert(menu_system.get_active_count() == 1)

	print("[PASS] Initial active menu synchronization")

	# Test 19: Close panel.
	panel.close_panel()

	assert(not panel.visible)

	print("[PASS] Menu panel closing")

	# Test 20: Reopen panel.
	panel.open_panel()

	assert(panel.visible)

	print("[PASS] Menu panel reopening")

	# Test 21: Select unlocked product.
	assert(panel.select_product("es_jeruk"))

	var active_button: Button = (
		panel.find_child(
			"ActiveMenuButton",
			true,
			false
		) as Button
	)

	assert(active_button != null)
	assert(active_button.visible)
	assert(not active_button.disabled)

	print("[PASS] Active menu button availability")

	# Test 22: Activate product from UI.
	active_button.pressed.emit()

	assert(menu_system.is_product_active("es_jeruk"))

	print("[PASS] Menu activation through UI")

	# Test 23: Active menu capacity.
	assert(menu_system.get_active_count() == 2)
	assert(menu_system.get_remaining_slots() == 0)

	print("[PASS] Menu capacity synchronization")

	# Test 24: Capacity prevents additional activation.
	assert(panel.select_product("kopi_tubruk"))

	assert(active_button.disabled)

	print("[PASS] Menu capacity protection")

	# Test 25: Station requirement.
	assert(panel.select_product("nasi_goreng"))

	assert(active_button.disabled)

	var preview: Dictionary = (
		menu_system.get_activation_preview("nasi_goreng")
	)

	assert(
		preview["reason"]
		== ProductMenuSystem.REASON_STATION_UNAVAILABLE
	)

	print("[PASS] Production station restriction")

	# Test 26: Deactivate existing product.
	assert(panel.select_product("es_jeruk"))
	assert(not active_button.disabled)

	active_button.pressed.emit()

	assert(not menu_system.is_product_active("es_jeruk"))

	print("[PASS] Menu deactivation through UI")

	# Test 27: Last active menu protection.
	assert(panel.select_product("es_teh"))

	assert(active_button.disabled)

	print("[PASS] Last active menu protection")

	# Test 28: Active menu collection.
	var active_ids: Array[String] = (
		menu_system.get_active_product_ids()
	)

	assert(active_ids.size() == 1)
	assert(active_ids.has("es_teh"))

	print("[PASS] Active menu collection")

	# Test 29: Original economy restoration.
	assert(
		GameState.restore_economy_progress(
			original_snapshot
		)
	)

	print("[PASS] Original economy restoration")

	print(
		"[SUCCESS] All MenuManagementPanel tests passed!"
	)
	

func _set_test_economy(
	money: int,
	business_level: int
) -> void:

	var snapshot: Dictionary = SaveData.create_default()

	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = 12345

	snapshot["business"]["level"] = business_level

	assert(SaveData.is_valid(snapshot))

	assert(
		GameState.restore_economy_progress(snapshot)
	)
