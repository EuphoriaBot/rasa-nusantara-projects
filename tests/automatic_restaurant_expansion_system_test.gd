extends Node2D

const CUSTOMER_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCTION_DATA: ProductionUpgradeData = preload(
	"res://data/upgrades/production_equipment.tres"
)
const EMPLOYEE_DATA: EmployeeData = preload(
	"res://data/employees/mas_joko.tres"
)
const GRID_DATA: RestaurantExpansionGridData = preload(
	"res://data/expansion/restaurant_expansion_grid.tres"
)

const BUSINESS_LEVEL_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const BUSINESS_VISUAL_STAGE_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)

var _customer: CustomerSystem
var _cooking: CookingSystem
var _upgrade: UpgradeSystem
var _employee: EmployeeSystem
var _session: SaveSession
var _expansion: RestaurantExpansionSystem
var _automatic: AutomaticRestaurantExpansionSystem
var _visual_stage_root: Node2D
var _visual_stage_controller: BusinessVisualStageController
var _automatic_renderer: AutomaticRestaurantExpansionRenderer
var _test_path: String


func _ready() -> void:
	_test_path = "user://automatic_restaurant_expansion_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	var original_snapshot: Dictionary = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not original_snapshot.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))
	_run_tests()
	_cleanup_test_files()
	if is_instance_valid(_automatic_renderer): _automatic_renderer.queue_free()
	if is_instance_valid(_visual_stage_controller): _visual_stage_controller.queue_free()
	if is_instance_valid(_visual_stage_root): _visual_stage_root.queue_free()
	if is_instance_valid(_automatic): _automatic.queue_free()
	if is_instance_valid(_expansion): _expansion.queue_free()
	if is_instance_valid(_session): _session.queue_free()
	if is_instance_valid(_upgrade): _upgrade.queue_free()
	if is_instance_valid(_cooking): _cooking.queue_free()
	if is_instance_valid(_customer): _customer.queue_free()
	if is_instance_valid(_employee): _employee.queue_free()
	await get_tree().process_frame
	assert(GameState.restore_economy_progress(original_snapshot))
	print("[SUCCESS] All AutomaticRestaurantExpansionSystem tests passed!")


func _run_tests() -> void:
	assert(_has_expected_expansion_capacity(
		GRID_DATA.max_expansion_chunks,
		SaveData.MAX_RESTAURANT_EXPANSION_CHUNKS
	))
	print("[PASS] Expansion storage preserves 128 legacy chunks and reserves all 40 automatic progression chunks")

	_customer = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(_customer)
	_cooking = CookingSystem.new()
	_cooking.customer_system = _customer
	add_child(_cooking)
	_upgrade = UpgradeSystem.new()
	_upgrade.cooking_system = _cooking
	_upgrade.production_data = PRODUCTION_DATA
	add_child(_upgrade)
	_employee = EmployeeSystem.new()
	_employee.employee_data = EMPLOYEE_DATA
	add_child(_employee)

	_session = SaveSession.new()
	_session.autosave_interval = 3600.0
	add_child(_session)
	assert(_session.start_session(_upgrade, _employee, _test_path) == OK)

	# Simulate reaching the Level 10 restaurant before Phase 2 begins.
	for level in range(1, 10):
		assert(GameState.try_advance_business_level(level, level + 1))
	assert(GameState.get_warung_level() == 10)

	var property_root := Node2D.new()
	property_root.name = "AutomaticExpansionProperty"
	add_child(property_root)
	_expansion = RestaurantExpansionSystem.new()
	add_child(_expansion)
	assert(_expansion.setup(GRID_DATA, property_root))
	assert(_session.attach_restaurant_expansion_system(_expansion) == OK)

	# Existing manually owned land remains untouched while the curated east corridor stays free.
	assert(_expansion.claim_chunk(Vector2i(0, 2), "dining_area", 250000))
	assert(_session.save_now() == OK)

	_automatic = AutomaticRestaurantExpansionSystem.new()
	add_child(_automatic)
	assert(_automatic.setup(_expansion, _session))
	assert(_automatic.is_initialized())
	assert(_automatic.validate_blueprints())
	for level in range(11, 51):
		var blueprint: Dictionary = _automatic.get_blueprint_for_level(level)
		assert(not blueprint.is_empty())
		assert(not str(blueprint.get("display_name", "")).is_empty())
	assert(_automatic.get_blueprint_for_level(10).is_empty())
	assert(_automatic.get_blueprint_for_level(51).is_empty())
	assert(_automatic.get_last_applied_business_level() == 10)
	_visual_stage_root = Node2D.new()
	_visual_stage_root.name = "TestBusinessVisualRoot"
	add_child(_visual_stage_root)
	_visual_stage_controller = BusinessVisualStageController.new()
	_visual_stage_controller.name = "TestBusinessVisualStageController"
	add_child(_visual_stage_controller)
	assert(_visual_stage_controller.setup(
		_visual_stage_root,
		BUSINESS_VISUAL_STAGE_CATALOG,
		BUSINESS_LEVEL_CATALOG,
		10
	))
	_automatic_renderer = AutomaticRestaurantExpansionRenderer.new()
	_automatic_renderer.name = "TestAutomaticExpansionRenderer"
	property_root.add_child(_automatic_renderer)
	assert(_automatic_renderer.setup(
		_expansion,
		_automatic,
		_visual_stage_controller
	))
	assert(_automatic.get_blueprint_for_level(13).get("chunk_type", "") == "regional_pavilion")
	assert(_automatic.get_blueprint_for_level(16).get("display_name", "") == "Area Makan VIP")
	assert(_automatic.get_blueprint_for_level(31).get("display_name", "") == "Festival Kuliner Nusantara")
	assert(_automatic.get_blueprint_for_level(36).get("display_name", "") == "Rooftop Dining Nusantara")
	assert(_automatic.get_blueprint_for_level(39).get("display_name", "") == "Fine Dining Nusantara")
	assert(_automatic.get_blueprint_for_level(22).get("chunk_type", "") == "warehouse")
	var phase_two_visual_styles: Dictionary = {
		11: "dining_area",
		12: "kitchen",
		13: "regional_pavilion",
		14: "garden",
		15: "family_dining",
		16: "vip_dining",
		17: "parking",
		18: "service_area",
		19: "themed_garden",
		20: "plaza",
		21: "central_kitchen",
		22: "warehouse",
		23: "sumatra_pavilion",
		24: "kalimantan_pavilion",
		25: "sulawesi_pavilion",
		26: "spice_garden",
		27: "family_dining_iii",
		28: "dropoff_parking",
		29: "sanitation_service",
		30: "fountain_courtyard",
		31: "festival_ground",
		32: "java_pavilion",
		33: "bali_nusa_pavilion",
		34: "maluku_papua_pavilion",
		35: "botanical_garden",
		36: "rooftop_dining",
		37: "rooftop_garden",
		38: "sky_lounge",
		39: "fine_dining",
		40: "chef_table_kitchen",
		41: "main_production_kitchen",
		42: "logistics_hub",
		43: "private_vip_dining",
		44: "grand_event_hall",
		45: "heritage_gallery",
		46: "poolside_garden",
		47: "valet_parking",
		48: "outdoor_dining_pavilion",
		49: "grand_nusantara_pavilion",
		50: "grand_culinary_estate"
	}
	for level in range(11, 51):
		var level_blueprint: Dictionary = _automatic.get_blueprint_for_level(level)
		var level_style: String = _automatic_renderer.get_attached_facility_style(
			level,
			str(level_blueprint.get("chunk_type", ""))
		)
		assert(level_style == str(phase_two_visual_styles[level]))
	print("[PASS] Levels 11-50 resolve to their dedicated connected-complex facility visuals")

	var expected_level_descriptions: Dictionary = {
		21: "Dapur persiapan terpusat menyatukan proses pencucian, pemotongan, dan persiapan bahan.",
		22: "Gudang bahan baku menyediakan penyimpanan terorganisasi untuk kebutuhan restoran.",
		23: "Paviliun Cita Rasa Sumatra memperkenalkan hidangan khas Sumatra.",
		24: "Paviliun Cita Rasa Kalimantan memperkenalkan hidangan khas Kalimantan.",
		25: "Paviliun Cita Rasa Sulawesi memperkenalkan hidangan khas Sulawesi.",
		26: "Kebun Rempah Nusantara menyediakan area tanaman rempah untuk identitas kuliner restoran.",
		27: "Ruang makan keluarga tambahan memperluas kapasitas untuk rombongan dan keluarga besar.",
		28: "Area parkir dan antar jemput meningkatkan akses kendaraan menuju restoran.",
		29: "Area sanitasi dan servis menyediakan fasilitas kebersihan dan dukungan operasional.",
		30: "Courtyard air mancur menjadi plaza terbuka untuk bersantai dan berkumpul.",
		31: "Festival Kuliner Nusantara menghadirkan area acara terbuka untuk bazar, demonstrasi memasak, dan perayaan kuliner.",
		32: "Paviliun Cita Rasa Jawa menampilkan hidangan Jawa dalam paviliun berarsitektur tradisional.",
		33: "Paviliun Cita Rasa Bali dan Nusa Tenggara memperkenalkan sajian khas kepulauan tersebut.",
		34: "Paviliun Cita Rasa Maluku dan Papua memperluas pengalaman kuliner dari wilayah timur Nusantara.",
		35: "Taman Botani dan Rempah menambah koleksi tanaman aromatik serta area santai.",
		36: "Rooftop Dining Nusantara menghadirkan ruang makan terbuka dengan pemandangan kompleks restoran.",
		37: "Rooftop Garden menyediakan ruang hijau di atas kompleks restoran.",
		38: "Rooftop Lounge Keluarga menawarkan area bersantai premium untuk keluarga dan kelompok.",
		39: "Fine Dining Nusantara menghadirkan pengalaman bersantap premium dengan tata meja eksklusif.",
		40: "Dapur Chef's Table menyediakan area persiapan dan layanan khusus untuk pengalaman makan langsung.",
		41: "Dapur Produksi Utama menambah lini produksi berkapasitas besar untuk mendukung seluruh area restoran.",
		42: "Pusat Logistik Restoran mengatur penerimaan, penyimpanan, dan distribusi bahan baku ke seluruh dapur.",
		43: "VIP Private Dining menyediakan ruang makan privat eksklusif untuk tamu dan pertemuan khusus.",
		44: "Grand Event Hall menjadi ruang serbaguna untuk jamuan besar, perayaan, dan acara resmi.",
		45: "Galeri Kuliner Nusantara menampilkan sejarah, ragam, dan warisan kuliner dari berbagai daerah.",
		46: "Taman Tepi Kolam menghadirkan area hijau dan kolam refleksi untuk pengalaman bersantai.",
		47: "Parkir Premium dan Valet menyediakan akses kendaraan dan layanan antar-jemput eksklusif.",
		48: "Outdoor Dining Pavilion menawarkan pengalaman bersantap terbuka dengan pemandangan kompleks restoran.",
		49: "Paviliun Agung Nusantara menjadi ruang utama untuk sajian dan acara budaya dari seluruh kepulauan.",
		50: "Kompleks restoran mencapai tahap Grand Culinary Estate dengan seluruh fasilitas utama terintegrasi sebagai destinasi kuliner Nusantara."
	}
	var expected_blueprint_names: Dictionary = {
		21: "Dapur Persiapan Terpusat",
		22: "Gudang Bahan Baku",
		23: "Paviliun Cita Rasa Sumatra",
		24: "Paviliun Cita Rasa Kalimantan",
		25: "Paviliun Cita Rasa Sulawesi",
		26: "Kebun Rempah Nusantara",
		27: "Ruang Makan Keluarga III",
		28: "Parkir dan Area Antar Jemput",
		29: "Area Sanitasi dan Servis",
		30: "Courtyard Air Mancur",
		31: "Festival Kuliner Nusantara",
		32: "Paviliun Cita Rasa Jawa",
		33: "Paviliun Cita Rasa Bali dan Nusa Tenggara",
		34: "Paviliun Cita Rasa Maluku dan Papua",
		35: "Taman Botani dan Rempah",
		36: "Rooftop Dining Nusantara",
		37: "Rooftop Garden",
		38: "Rooftop Lounge Keluarga",
		39: "Fine Dining Nusantara",
		40: "Dapur Chef's Table",
		41: "Dapur Produksi Utama",
		42: "Pusat Logistik Restoran",
		43: "VIP Private Dining",
		44: "Grand Event Hall",
		45: "Galeri Kuliner Nusantara",
		46: "Taman Tepi Kolam",
		47: "Parkir Premium dan Valet",
		48: "Outdoor Dining Pavilion",
		49: "Paviliun Agung Nusantara",
		50: "Grand Culinary Estate"
	}
	for level in range(21, 51):
		var level_data: BusinessLevelData = BUSINESS_LEVEL_CATALOG.get_level_data(level)
		var expected_blueprint: Dictionary = _automatic.get_blueprint_for_level(level)
		assert(is_instance_valid(level_data))
		assert(level_data.description == str(expected_level_descriptions[level]))
		assert(expected_blueprint.get("display_name", "") == str(expected_blueprint_names[level]))
	print("[PASS] Level 21-50 names and progression descriptions match their automatic facility blueprints")
	assert(_automatic.get_blueprint_for_level(25).get("display_name", "") == "Paviliun Cita Rasa Sulawesi")
	assert(_automatic.get_blueprint_for_level(31).get("display_name", "") == "Festival Kuliner Nusantara")
	assert(_automatic.get_blueprint_for_level(36).get("display_name", "") == "Rooftop Dining Nusantara")
	assert(_automatic.get_blueprint_for_level(39).get("display_name", "") == "Fine Dining Nusantara")
	assert(_automatic.get_blueprint_for_level(42).get("chunk_type", "") == "warehouse")
	assert(_automatic.get_blueprint_for_level(50).get("display_name", "") == "Grand Culinary Estate")
	assert(_automatic.get_blueprint_for_level(10).is_empty())
	assert(_automatic.get_blueprint_for_level(51).is_empty())
	print("[PASS] Automatic expansion attaches to the existing Level 10 restaurant and save")
	print("[PASS] Signature expansion blueprints are registered for VIP, festival, rooftop, fine dining, and Level 50")

	assert(GameState.try_advance_business_level(10, 11))
	var balance_before: int = GameState.get_money()
	assert(_automatic.apply_business_level(11))
	assert(_automatic.get_last_applied_business_level() == 11)
	assert(_expansion.get_expansion_chunk_count() == 2)
	assert(GameState.get_money() == balance_before)
	var manual_record: Dictionary = _expansion.get_expansion_chunk(Vector2i(0, 2))
	assert(manual_record.get("ownership_source", "") == "manual")
	assert(int(manual_record.get("purchase_cost", -1)) == 250000)
	var automatic_records: Array[Dictionary] = _automatic.get_automatic_expansion_chunks()
	assert(automatic_records.size() == 1)
	assert(automatic_records[0].get("ownership_source", "") == "automatic")
	assert(int(automatic_records[0].get("business_level", 0)) == 11)
	assert(int(automatic_records[0].get("purchase_cost", -1)) == 0)
	assert(automatic_records[0].get("chunk_type", "") == "dining_area")
	var automatic_coordinate := Vector2i(
		int(automatic_records[0].get("chunk_x", 0)),
		int(automatic_records[0].get("chunk_y", 0))
	)
	var logical_chunk_rect: Rect2 = _expansion.get_chunk_local_rect(automatic_coordinate)
	var visual_chunk_rect: Rect2 = _automatic_renderer.get_display_rect(automatic_records[0])
	var grid_data: RestaurantExpansionGridData = _expansion.get_grid_data()
	var core_rect: Rect2i = grid_data.get_core_chunk_rect()
	var primary_east_coordinate := Vector2i(
		core_rect.position.x + core_rect.size.x,
		core_rect.position.y
	)
	var active_stage: BusinessVisualStage = _visual_stage_controller.get_active_stage()
	var wing_top: Marker2D = active_stage.get_node("ExpansionAnchors/WingJoinTop") as Marker2D
	var wing_bottom: Marker2D = active_stage.get_node("ExpansionAnchors/WingJoinBottom") as Marker2D
	var synthetic_primary_record: Dictionary = automatic_records[0].duplicate(true)
	synthetic_primary_record["chunk_x"] = primary_east_coordinate.x
	synthetic_primary_record["chunk_y"] = primary_east_coordinate.y
	var continuous_wing_rect: Rect2 = _automatic_renderer.get_display_rect(synthetic_primary_record)
	var expected_wing_top: Vector2 = _automatic_renderer.to_local(wing_top.global_position)
	var expected_wing_bottom: Vector2 = _automatic_renderer.to_local(wing_bottom.global_position)
	var primary_chunk_rect: Rect2 = _expansion.get_chunk_local_rect(primary_east_coordinate)
	assert(is_equal_approx(continuous_wing_rect.position.x, expected_wing_top.x))
	assert(is_equal_approx(continuous_wing_rect.position.y, expected_wing_top.y))
	assert(is_equal_approx(continuous_wing_rect.end.y, expected_wing_bottom.y))
	assert(is_equal_approx(continuous_wing_rect.end.x, primary_chunk_rect.end.x))
	assert(continuous_wing_rect.size.y > primary_chunk_rect.size.y)
	var second_column_upper_record: Dictionary = {
		"chunk_x": primary_east_coordinate.x + 1,
		"chunk_y": primary_east_coordinate.y,
		"ownership_source": "automatic",
		"business_level": 13
	}
	var second_column_upper_rect: Rect2 = _automatic_renderer.get_east_corridor_segment_rect(
		second_column_upper_record
	)
	assert(is_equal_approx(second_column_upper_rect.position.x, continuous_wing_rect.end.x))
	assert(is_equal_approx(second_column_upper_rect.position.y, continuous_wing_rect.position.y))
	assert(is_equal_approx(second_column_upper_rect.end.y, continuous_wing_rect.end.y))
	var first_column_lower_record: Dictionary = {
		"chunk_x": primary_east_coordinate.x,
		"chunk_y": primary_east_coordinate.y + 1,
		"ownership_source": "automatic",
		"business_level": 12
	}
	var first_column_lower_rect: Rect2 = _automatic_renderer.get_east_corridor_segment_rect(
		first_column_lower_record
	)
	assert(is_equal_approx(first_column_lower_rect.position.x, continuous_wing_rect.position.x))
	assert(is_equal_approx(first_column_lower_rect.position.y, continuous_wing_rect.end.y))
	assert(is_equal_approx(first_column_lower_rect.end.x, continuous_wing_rect.end.x))
	assert(is_equal_approx(
		first_column_lower_rect.end.y,
		_expansion.get_chunk_local_rect(Vector2i(primary_east_coordinate.x, primary_east_coordinate.y + 1)).end.y
	))
	print("[PASS] East-corridor upper and lower facility zones share continuous edges without changing saved chunk coordinates")
	print("[PASS] First eastward expansion extends the restaurant shell across its full facade height without an internal side wall")

	# A pre-owned southern property chunk must remain untouched while the automatic
	# east corridor can merge into the restaurant without colliding with legacy land.
	var manual_chunk_rect: Rect2 = _expansion.get_chunk_local_rect(Vector2i(0, 2))
	assert(not visual_chunk_rect.intersects(manual_chunk_rect))
	if automatic_coordinate != primary_east_coordinate:
		assert(is_equal_approx(visual_chunk_rect.position.x, logical_chunk_rect.position.x))
		assert(is_equal_approx(visual_chunk_rect.position.y, logical_chunk_rect.position.y))
	print("[PASS] Automatic expansion preserves manually owned land and only merges into an unblocked east edge")
	print("[PASS] Level 11 adds a free dining area and preserves manually owned land")

	assert(_automatic.apply_business_level(11))
	assert(_expansion.get_expansion_chunk_count() == 2)
	assert(GameState.try_advance_business_level(11, 12))
	assert(_automatic.apply_business_level(12))
	assert(_automatic.get_last_applied_business_level() == 12)
	assert(_automatic.get_automatic_expansion_chunks().size() == 2)
	var level_twelve_found: bool = false
	for record in _automatic.get_automatic_expansion_chunks():
		if int(record.get("business_level", 0)) == 12:
			level_twelve_found = true
			assert(record.get("chunk_type", "") == "kitchen")
	assert(level_twelve_found)
	assert(_expansion.get_expansion_chunk_count() == 3)
	print("[PASS] Level 12 adds a production kitchen and repeated application is idempotent")

	var loaded: Dictionary = SaveManager.load_game(_test_path)
	assert(loaded["error"] == OK)
	assert(loaded["data"]["business"]["level"] == 12)
	assert(loaded["data"]["business"]["automatic_expansion_level"] == 12)
	assert(loaded["data"]["restaurant_expansion"]["records"].size() == 3)
	var persisted_automatic_count: int = 0
	for record in loaded["data"]["restaurant_expansion"]["records"]:
		if str(record.get("ownership_source", "manual")) == "automatic":
			persisted_automatic_count += 1
	assert(persisted_automatic_count == 2)
	print("[PASS] Automatic expansion chunks and the progression watermark persist together")

	var expected_level_coordinates: Dictionary = {
		11: Vector2i(4, 0),
		12: Vector2i(4, 1),
		13: Vector2i(5, 0),
		14: Vector2i(5, 1),
		15: Vector2i(6, 0),
		16: Vector2i(6, 1),
		17: Vector2i(7, 0),
		18: Vector2i(7, 1),
		19: Vector2i(8, 0),
		20: Vector2i(8, 1),
		21: Vector2i(9, 0),
		22: Vector2i(9, 1),
		23: Vector2i(10, 0),
		24: Vector2i(10, 1),
		25: Vector2i(11, 0),
		26: Vector2i(11, 1),
		27: Vector2i(12, 0),
		28: Vector2i(12, 1),
		29: Vector2i(13, 0),
		30: Vector2i(13, 1),
		31: Vector2i(14, 0),
		32: Vector2i(14, 1),
		33: Vector2i(15, 0),
		34: Vector2i(15, 1),
		35: Vector2i(16, 0),
		36: Vector2i(16, 1),
		37: Vector2i(17, 0),
		38: Vector2i(17, 1),
		39: Vector2i(18, 0),
		40: Vector2i(18, 1),
		41: Vector2i(19, 0),
		42: Vector2i(19, 1),
		43: Vector2i(20, 0),
		44: Vector2i(20, 1),
		45: Vector2i(21, 0),
		46: Vector2i(21, 1),
		47: Vector2i(22, 0),
		48: Vector2i(22, 1),
		49: Vector2i(23, 0),
		50: Vector2i(23, 1)
	}
	var expected_level_types: Dictionary = {
		13: "regional_pavilion",
		14: "garden",
		15: "dining_area",
		16: "dining_area",
		17: "parking",
		18: "service_area",
		19: "garden",
		20: "decorative_area",
		21: "kitchen",
		22: "warehouse",
		23: "regional_pavilion",
		24: "regional_pavilion",
		25: "regional_pavilion",
		26: "garden",
		27: "dining_area",
		28: "parking",
		29: "service_area",
		30: "decorative_area",
		31: "decorative_area",
		32: "regional_pavilion",
		33: "regional_pavilion",
		34: "regional_pavilion",
		35: "garden",
		36: "dining_area",
		37: "garden",
		38: "dining_area",
		39: "dining_area",
		40: "kitchen",
		41: "kitchen",
		42: "warehouse",
		43: "dining_area",
		44: "dining_area",
		45: "decorative_area",
		46: "garden",
		47: "parking",
		48: "dining_area",
		49: "regional_pavilion",
		50: "decorative_area"
	}
	for target_level in range(13, 21):
		assert(GameState.try_advance_business_level(target_level - 1, target_level))
		assert(_automatic.apply_business_level(target_level))
		var target_record: Dictionary = _expansion.get_expansion_chunk(
			expected_level_coordinates[target_level]
		)
		assert(target_record.get("ownership_source", "") == "automatic")
		assert(int(target_record.get("business_level", 0)) == target_level)
		assert(target_record.get("chunk_type", "") == expected_level_types[target_level])
		print("[PASS] Level %d adds %s to the connected restaurant complex" % [
			target_level,
			str(_automatic.get_blueprint_for_level(target_level).get("display_name", "facility"))
		])

	assert(_automatic.get_last_applied_business_level() == 20)
	assert(_automatic.get_automatic_expansion_chunks().size() == 10)
	assert(_expansion.get_expansion_chunk_count() == 11)

	for expanded_level in range(21, 51):
		assert(GameState.try_advance_business_level(expanded_level - 1, expanded_level))
		assert(_automatic.apply_business_level(expanded_level))
		var expanded_record: Dictionary = _expansion.get_expansion_chunk(
			expected_level_coordinates[expanded_level]
		)
		assert(expanded_record.get("ownership_source", "") == "automatic")
		assert(int(expanded_record.get("business_level", 0)) == expanded_level)
		assert(expanded_record.get("chunk_type", "") == expected_level_types[expanded_level])
		assert(_automatic_renderer._is_east_corridor_expansion(expanded_record))
		print("[PASS] Level %d adds %s to the connected restaurant complex" % [
			expanded_level,
			str(_automatic.get_blueprint_for_level(expanded_level).get("display_name", "facility"))
		])

	assert(_automatic.get_last_applied_business_level() == 50)
	assert(_automatic.get_automatic_expansion_chunks().size() == 40)
	assert(_expansion.get_expansion_chunk_count() == 41)
	var level_50_record: Dictionary = _expansion.get_expansion_chunk(Vector2i(23, 1))
	assert(int(level_50_record.get("business_level", 0)) == 50)
	assert(_automatic_renderer._is_east_corridor_expansion(level_50_record))
	var beyond_cap_record: Dictionary = {
		"chunk_x": 24,
		"chunk_y": 0,
		"ownership_source": "automatic",
		"business_level": 51
	}
	assert(not _automatic_renderer._is_east_corridor_expansion(beyond_cap_record))
	print("[PASS] Level 50 completes the corridor and Level 51 is rejected beyond the progression cap")
	var records_by_level: Dictionary = {}
	for record in _automatic.get_automatic_expansion_chunks():
		records_by_level[int(record.get("business_level", 0))] = record
	var top_row_level_11: Rect2 = _automatic_renderer.get_display_rect(records_by_level[11])
	var top_row_level_13: Rect2 = _automatic_renderer.get_display_rect(records_by_level[13])
	var lower_row_level_12: Rect2 = _automatic_renderer.get_display_rect(records_by_level[12])
	var lower_row_level_14: Rect2 = _automatic_renderer.get_display_rect(records_by_level[14])
	assert(is_equal_approx(top_row_level_11.end.x, top_row_level_13.position.x))
	assert(is_equal_approx(top_row_level_11.position.y, top_row_level_13.position.y))
	assert(is_equal_approx(top_row_level_11.end.y, top_row_level_13.end.y))
	assert(is_equal_approx(lower_row_level_12.end.x, lower_row_level_14.position.x))
	assert(is_equal_approx(lower_row_level_12.position.y, lower_row_level_14.position.y))
	assert(is_equal_approx(lower_row_level_12.end.y, lower_row_level_14.end.y))
	assert(is_equal_approx(top_row_level_11.end.y, lower_row_level_12.position.y))
	var upper_row_levels: Array[int] = [11, 13, 15, 17, 19, 21, 23, 25, 27, 29, 31, 33, 35, 37, 39, 41, 43, 45, 47, 49]
	var lower_row_levels: Array[int] = [12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 40, 42, 44, 46, 48, 50]
	for column_index in range(upper_row_levels.size() - 1):
		var upper_left_rect: Rect2 = _automatic_renderer.get_display_rect(
			records_by_level[upper_row_levels[column_index]]
		)
		var upper_right_rect: Rect2 = _automatic_renderer.get_display_rect(
			records_by_level[upper_row_levels[column_index + 1]]
		)
		var lower_left_rect: Rect2 = _automatic_renderer.get_display_rect(
			records_by_level[lower_row_levels[column_index]]
		)
		var lower_right_rect: Rect2 = _automatic_renderer.get_display_rect(
			records_by_level[lower_row_levels[column_index + 1]]
		)
		assert(is_equal_approx(upper_left_rect.end.x, upper_right_rect.position.x))
		assert(is_equal_approx(lower_left_rect.end.x, lower_right_rect.position.x))
	for column_index in range(upper_row_levels.size()):
		var upper_rect: Rect2 = _automatic_renderer.get_display_rect(
			records_by_level[upper_row_levels[column_index]]
		)
		var lower_rect: Rect2 = _automatic_renderer.get_display_rect(
			records_by_level[lower_row_levels[column_index]]
		)
		assert(is_equal_approx(upper_rect.position.x, lower_rect.position.x))
		assert(is_equal_approx(upper_rect.end.x, lower_rect.end.x))
		assert(is_equal_approx(upper_rect.end.y, lower_rect.position.y))
	print("[PASS] Levels 11-50 form a continuous twenty-column restaurant wing with adjoining upper/lower facility zones")

	loaded = SaveManager.load_game(_test_path)
	assert(loaded["error"] == OK)
	assert(loaded["data"]["business"]["level"] == 50)
	assert(loaded["data"]["business"]["automatic_expansion_level"] == 50)
	assert(loaded["data"]["restaurant_expansion"]["records"].size() == 41)
	var level_21_to_50_persisted: int = 0
	for saved_record in loaded["data"]["restaurant_expansion"]["records"]:
		if (
			str(saved_record.get("ownership_source", "manual")) == "automatic"
			and int(saved_record.get("business_level", 0)) >= 21
		):
			level_21_to_50_persisted += 1
	assert(level_21_to_50_persisted == 30)
	print("[PASS] Levels 11-50 and all facility ownership records persist after save reload")

	assert(_session.commit_automatic_restaurant_expansion(52, Vector2i(24, 0), "garden") == ERR_INVALID_PARAMETER)
	assert(_automatic.get_last_applied_business_level() == 50)
	assert(_expansion.get_expansion_chunk_count() == 41)
	print("[PASS] Out-of-sequence automatic expansion transactions are rejected safely")


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var error: Error = DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			assert(error == OK)

func _has_expected_expansion_capacity(grid_limit: int, save_limit: int) -> bool:
	return grid_limit == 168 and save_limit == 168
