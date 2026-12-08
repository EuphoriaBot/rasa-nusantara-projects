
extends Node

const CATALOG_DATA = preload(
	"res://data/products/product_catalog.tres"
)

const MENU_SCENE = preload(
	"res://scenes/ui/menu_management_panel.tscn"
)


func _ready() -> void:
	# Prepare isolated runtime economy for UI preview.
	var snapshot: Dictionary = SaveData.create_default()

	snapshot["economy"]["money"] = 500000
	snapshot["business"]["level"] = 3

	assert(SaveData.is_valid(snapshot))

	assert(
		GameState.restore_economy_progress(snapshot)
	)

	# Initialize product unlock system.
	var unlock_system := ProductUnlockSystem.new()

	add_child(unlock_system)

	assert(
		unlock_system.setup(CATALOG_DATA)
	)

	# Instantiate menu scene.
	var panel: MenuManagementPanel = (
		MENU_SCENE.instantiate()
	)

	add_child(panel)

	# Test 1: UI configuration.
	assert(
		panel.configure(
			CATALOG_DATA,
			unlock_system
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
	assert(
		panel.get_visible_product_count() == 6
	)

	print("[PASS] Product collection display")

	# Test 5: Drink category.
	assert(
		panel.set_category_filter("drink")
	)

	assert(
		panel.get_visible_product_count() == 3
	)

	print("[PASS] Drink category filtering")

	# Test 6: Food category.
	assert(
		panel.set_category_filter("food")
	)

	assert(
		panel.get_visible_product_count() == 3
	)

	print("[PASS] Food category filtering")

	# Test 7: Invalid category rejection.
	assert(
		not panel.set_category_filter("unknown")
	)

	assert(
		panel.get_visible_product_count() == 3
	)

	print("[PASS] Invalid category protection")

	# Test 8: Product search.
	panel.set_category_filter("all")
	panel.set_search_query("goreng")

	assert(
		panel.get_visible_product_count() == 2
	)

	print("[PASS] Product search")

	# Test 9: Search and category combination.
	panel.set_category_filter("food")

	assert(
		panel.get_visible_product_count() == 2
	)

	print("[PASS] Combined search and category filtering")

	# Test 10: Empty search results.
	panel.set_category_filter("drink")

	assert(
		panel.get_visible_product_count() == 0
	)

	print("[PASS] Empty search result handling")

	# Test 11: Search reset.
	panel.set_category_filter("all")
	panel.set_search_query("")

	assert(
		panel.get_visible_product_count() == 6
	)

	print("[PASS] Search reset")

	# Test 12: Product selection.
	assert(
		panel.select_product("nasi_goreng")
	)

	assert(
		panel.get_selected_product_id()
		== "nasi_goreng"
	)

	print("[PASS] Product detail selection")

	# Test 13: Unknown product selection.
	assert(
		not panel.select_product("unknown_product")
	)

	assert(
		panel.get_selected_product_id()
		== "nasi_goreng"
	)

	print("[PASS] Unknown product selection protection")

	# Test 14: Unlock state integration.
	assert(
		unlock_system.is_unlocked("es_teh")
	)

	assert(
		not unlock_system.is_unlocked("nasi_goreng")
	)

	print("[PASS] Product unlock state integration")

	# Test 15: Unlock collection synchronization.
	assert(
		unlock_system.get_unlocked_count() == 1
	)

	assert(
		unlock_system.get_locked_count() == 5
	)

	print("[PASS] Product collection synchronization")

	# Test 16: Close menu.
	panel.close_panel()

	assert(not panel.visible)

	print("[PASS] Menu panel closing")

	# Test 17: Reopen menu.
	panel.open_panel()

	assert(panel.visible)

	print("[PASS] Menu panel reopening")

	# Leave menu open for visual inspection.
	panel.select_product("nasi_goreng")

	print(
		"[SUCCESS] All MenuManagementPanel tests passed!"
	)
