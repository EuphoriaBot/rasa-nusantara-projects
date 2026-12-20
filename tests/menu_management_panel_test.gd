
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
	assert(panel.get_visible_product_count() == 36)

	print("[PASS] Product collection display")

	# Test 5: Drink category.
	assert(panel.set_category_filter("drink"))
	assert(panel.get_visible_product_count() == 5)

	print("[PASS] Drink category filtering")

	# Test 6: Food category.
	assert(panel.set_category_filter("food"))
	assert(panel.get_visible_product_count() == 31)

	print("[PASS] Food category filtering")

	# Test 7: Invalid category.
	assert(
		not panel.set_category_filter("unknown")
	)

	assert(panel.get_visible_product_count() == 31)

	print("[PASS] Invalid category protection")

	# Test 8: Search.
	panel.set_category_filter("all")
	panel.set_search_query("goreng")

	assert(panel.get_visible_product_count() == 2)

	print("[PASS] Product search")

	# Test 9: Combined filtering.
	panel.set_category_filter("food")

	assert(panel.get_visible_product_count() == 2)

	print("[PASS] Combined search and category filtering")

	assert(panel.set_category_filter("snack"))
	panel.set_search_query("")
	assert(panel.get_visible_product_count() == 5)

	print("[PASS] Snack dish-type filtering")


	# Test 10: Empty results.
	panel.set_category_filter("drink")
	panel.set_search_query("menu_yang_tidak_ada")

	assert(panel.get_visible_product_count() == 0)

	print("[PASS] Empty search result handling")

	# Test 11: Reset search.
	panel.set_category_filter("all")
	panel.set_search_query("")

	assert(panel.get_visible_product_count() == 36)

	print("[PASS] Search reset")

	# Test 12: Product selection.
	assert(panel.select_product("nasi_goreng"))
	await get_tree().process_frame

	assert(
		panel.get_selected_product_id()
		== "nasi_goreng"
	)

	print("[PASS] Product detail selection")

	var detail_icon: TextureRect = panel.find_child("DetailProductIcon", true, false) as TextureRect
	assert(detail_icon != null)
	assert(detail_icon.texture != null)
	assert(detail_icon.texture.get_width() == 128)

	var product_grid: GridContainer = panel.find_child("ProductGrid", true, false) as GridContainer
	assert(product_grid != null)
	assert(product_grid.get_child_count() == 36)
	var first_card_icon: TextureRect = product_grid.get_child(0).find_child("ProductIcon", true, false) as TextureRect
	assert(first_card_icon != null)
	assert(first_card_icon.texture != null)
	assert(first_card_icon.texture.get_width() == 64)

	print("[PASS] Menu cards and detail display the food icons")


	# Test 13: Unknown selection.
	assert(
		not panel.select_product("unknown_product")
	)

	assert(
		panel.get_selected_product_id()
		== "nasi_goreng"
	)

	print("[PASS] Unknown product selection protection")

	# Test 14: Unlock integration.
	assert(unlock_system.is_unlocked("es_teh"))
	assert(unlock_system.is_unlocked("es_jeruk"))
	assert(not unlock_system.is_unlocked("bakso"))

	print("[PASS] Product unlock state integration")

	# Test 15: Initial active menu.
	assert(menu_system.is_product_active("es_teh"))
	assert(menu_system.get_active_count() == 1)

	print("[PASS] Initial active menu synchronization")

	# Test 16: Close panel.
	panel.close_panel()

	assert(not panel.visible)

	print("[PASS] Menu panel closing")

	# Test 17: Reopen panel.
	panel.open_panel()

	assert(panel.visible)

	print("[PASS] Menu panel reopening")

	# Test 18: Select unlocked product.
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

	# Test 19: Activate product from UI.
	active_button.pressed.emit()

	assert(menu_system.is_product_active("es_jeruk"))

	print("[PASS] Menu activation through UI")

	# Test 20: Active menu capacity.
	assert(menu_system.get_active_count() == 2)
	assert(menu_system.get_remaining_slots() == 0)

	print("[PASS] Menu capacity synchronization")

	# Test 21: Capacity prevents additional activation.
	assert(panel.select_product("kopi_tubruk"))

	assert(active_button.disabled)

	print("[PASS] Menu capacity protection")

	# Test 22: Station requirement.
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

	# Test 23: Deactivate existing product.
	assert(panel.select_product("es_jeruk"))
	assert(not active_button.disabled)

	active_button.pressed.emit()

	assert(not menu_system.is_product_active("es_jeruk"))

	print("[PASS] Menu deactivation through UI")

	# Test 24: Last active menu protection.
	assert(panel.select_product("es_teh"))

	assert(active_button.disabled)

	print("[PASS] Last active menu protection")

	# Test 25: Active menu collection.
	var active_ids: Array[String] = (
		menu_system.get_active_product_ids()
	)

	assert(active_ids.size() == 1)
	assert(active_ids.has("es_teh"))

	print("[PASS] Active menu collection")

	# Test 26: Original economy restoration.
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
