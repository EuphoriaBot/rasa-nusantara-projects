class_name AutomaticRestaurantExpansionRenderer
extends Node2D

const OUTLINE: Color = Color("#3B2A20")
const LABEL_COLOR: Color = Color("#FFF2D5")
const TILE_LINE: Color = Color(0.18, 0.14, 0.10, 0.18)
const FIRST_EXPANSION_LEVEL: int = 11
const MAX_AUTOMATIC_CORRIDOR_LEVEL: int = 50
const RESTAURANT_FOUNDATION_COLOR: Color = Color("#594231")
const RESTAURANT_WALL_COLOR: Color = Color("#6E4A33")
const RESTAURANT_TRIM_COLOR: Color = Color("#D4A653")
const RESTAURANT_WING_FLOOR_COLOR: Color = Color("#C9AB85")
const RESTAURANT_FLOOR_DETAIL_COLOR: Color = Color(0.34, 0.25, 0.18, 0.12)

var _expansion_system: RestaurantExpansionSystem
var _automatic_system: AutomaticRestaurantExpansionSystem
var _visual_stage_controller: BusinessVisualStageController


func setup(
	expansion_system: RestaurantExpansionSystem,
	automatic_system: AutomaticRestaurantExpansionSystem,
	visual_stage_controller: BusinessVisualStageController
) -> bool:
	if (
		is_instance_valid(_expansion_system)
		or is_instance_valid(_automatic_system)
		or is_instance_valid(_visual_stage_controller)
	):
		return false
	if not is_instance_valid(expansion_system) or not expansion_system.is_initialized():
		return false
	if not is_instance_valid(automatic_system) or not automatic_system.is_initialized():
		return false
	if (
		not is_instance_valid(visual_stage_controller)
		or not visual_stage_controller.is_initialized()
	):
		return false
	if not is_instance_valid(visual_stage_controller.get_active_stage()):
		return false

	_expansion_system = expansion_system
	_automatic_system = automatic_system
	_visual_stage_controller = visual_stage_controller
	z_index = 17
	_expansion_system.expansion_chunk_claimed.connect(_on_expansion_changed)
	_expansion_system.expansion_snapshot_restored.connect(_on_expansion_snapshot_restored)
	_automatic_system.expansion_level_completed.connect(_on_automatic_expansion_completed)
	_visual_stage_controller.stage_changed.connect(_on_visual_stage_changed)
	queue_redraw()
	return true


func is_initialized() -> bool:
	return (
		is_instance_valid(_expansion_system)
		and _expansion_system.is_initialized()
		and is_instance_valid(_automatic_system)
		and _automatic_system.is_initialized()
		and is_instance_valid(_visual_stage_controller)
		and _visual_stage_controller.is_initialized()
	)


func _draw() -> void:
	if not is_initialized():
		return
	var automatic_records: Array[Dictionary] = (
		_automatic_system.get_automatic_expansion_chunks()
	)
	for record in automatic_records:
		var rect: Rect2 = get_display_rect(record)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		if _is_east_corridor_expansion(record):
			var coordinate := Vector2i(
				int(record.get("chunk_x", 0)),
				int(record.get("chunk_y", 0))
			)
			_draw_attached_restaurant_wing(
				rect,
				str(record.get("chunk_type", "dining_area")),
				int(record.get("business_level", 0)),
				not _has_east_corridor_neighbor(coordinate + Vector2i.UP),
				not _has_east_corridor_neighbor(coordinate + Vector2i.DOWN),
				not _has_east_corridor_neighbor(coordinate + Vector2i.RIGHT)
			)
		else:
			_draw_module(
				rect,
				str(record.get("chunk_type", "")),
				int(record.get("business_level", 0))
			)


func _is_east_corridor_expansion(record: Dictionary) -> bool:
	if not is_initialized():
		return false
	if str(record.get("ownership_source", "manual")) != "automatic":
		return false
	var business_level: int = int(record.get("business_level", 0))
	if business_level < FIRST_EXPANSION_LEVEL or business_level > MAX_AUTOMATIC_CORRIDOR_LEVEL:
		return false
	var grid_data: RestaurantExpansionGridData = _expansion_system.get_grid_data()
	if grid_data == null:
		return false
	var core_rect: Rect2i = grid_data.get_core_chunk_rect()
	var core_right: int = core_rect.position.x + core_rect.size.x
	var core_top: int = core_rect.position.y
	var core_bottom: int = core_top + core_rect.size.y
	var coordinate := Vector2i(
		int(record.get("chunk_x", 0)),
		int(record.get("chunk_y", 0))
	)
	if coordinate.x < core_right:
		return false
	if coordinate.y == core_top:
		if coordinate.x == core_right:
			return true
		return _has_automatic_chunk_at(Vector2i(coordinate.x - 1, coordinate.y))
	if coordinate.y == core_bottom - 1:
		if not _has_automatic_chunk_at(Vector2i(coordinate.x, core_top)):
			return false
		if coordinate.x > core_right:
			return _has_automatic_chunk_at(Vector2i(coordinate.x - 1, coordinate.y))
		return true
	return false


func _has_automatic_chunk_at(coordinate: Vector2i) -> bool:
	if not is_initialized():
		return false
	for record in _automatic_system.get_automatic_expansion_chunks():
		if (
			int(record.get("chunk_x", 2147483647)) == coordinate.x
			and int(record.get("chunk_y", 2147483647)) == coordinate.y
		):
			return true
	return false


func _has_east_corridor_neighbor(coordinate: Vector2i) -> bool:
	if not is_initialized():
		return false
	for record in _automatic_system.get_automatic_expansion_chunks():
		var record_coordinate := Vector2i(
			int(record.get("chunk_x", 2147483647)),
			int(record.get("chunk_y", 2147483647))
		)
		if record_coordinate == coordinate and _is_east_corridor_expansion(record):
			return true
	return false


func get_display_rect(record: Dictionary) -> Rect2:
	if not is_initialized():
		return Rect2()
	var coordinate := Vector2i(
		int(record.get("chunk_x", 0)),
		int(record.get("chunk_y", 0))
	)
	var logical_rect: Rect2 = _expansion_system.get_chunk_local_rect(coordinate)
	if logical_rect.size == Vector2.ZERO:
		return logical_rect
	if not _is_east_corridor_expansion(record):
		return logical_rect
	return get_east_corridor_segment_rect(record)


# Public geometry helper used by visual integration tests. It maps the two
# east-side property rows into adjoining upper/lower restaurant wings while
# leaving the saved chunk coordinates untouched.
func get_east_corridor_segment_rect(record: Dictionary) -> Rect2:
	if not is_initialized():
		return Rect2()
	var coordinate := Vector2i(
		int(record.get("chunk_x", 0)),
		int(record.get("chunk_y", 0))
	)
	var logical_rect: Rect2 = _expansion_system.get_chunk_local_rect(coordinate)
	if logical_rect.size == Vector2.ZERO:
		return logical_rect
	var grid_data: RestaurantExpansionGridData = _expansion_system.get_grid_data()
	if grid_data == null:
		return logical_rect
	var core_rect: Rect2i = grid_data.get_core_chunk_rect()
	var core_right: int = core_rect.position.x + core_rect.size.x
	var core_top: int = core_rect.position.y
	var core_bottom: int = core_top + core_rect.size.y
	if coordinate.x < core_right:
		return logical_rect
	if coordinate.y != core_top and coordinate.y != core_bottom - 1:
		return logical_rect

	var active_stage: BusinessVisualStage = (
		_visual_stage_controller.get_active_stage() as BusinessVisualStage
	)
	if not is_instance_valid(active_stage):
		return logical_rect
	var join_top: Marker2D = active_stage.get_node_or_null(
		"ExpansionAnchors/WingJoinTop"
	) as Marker2D
	var join_bottom: Marker2D = active_stage.get_node_or_null(
		"ExpansionAnchors/WingJoinBottom"
	) as Marker2D
	if not is_instance_valid(join_top) or not is_instance_valid(join_bottom):
		return logical_rect

	var shell_top: Vector2 = to_local(join_top.global_position)
	var shell_bottom: Vector2 = to_local(join_bottom.global_position)
	var segment_left: float = shell_top.x if coordinate.x == core_right else logical_rect.position.x
	var segment_top: float = shell_top.y if coordinate.y == core_top else shell_bottom.y
	var segment_bottom: float = shell_bottom.y if coordinate.y == core_top else logical_rect.end.y
	var segment_rect := Rect2(
		Vector2(segment_left, segment_top),
		Vector2(logical_rect.end.x - segment_left, segment_bottom - segment_top)
	)
	if segment_rect.size.x <= 0.0 or segment_rect.size.y <= 0.0:
		return logical_rect
	return segment_rect


func get_attached_facility_style(business_level: int, chunk_type: String) -> String:
	match business_level:
		13: return "regional_pavilion"
		14: return "garden"
		15: return "family_dining"
		16: return "vip_dining"
		17: return "parking"
		18: return "service_area"
		19: return "themed_garden"
		20: return "plaza"
		21: return "central_kitchen"
		22: return "warehouse"
		23: return "sumatra_pavilion"
		24: return "kalimantan_pavilion"
		25: return "sulawesi_pavilion"
		26: return "spice_garden"
		27: return "family_dining_iii"
		28: return "dropoff_parking"
		29: return "sanitation_service"
		30: return "fountain_courtyard"
		31: return "festival_ground"
		32: return "java_pavilion"
		33: return "bali_nusa_pavilion"
		34: return "maluku_papua_pavilion"
		35: return "botanical_garden"
		36: return "rooftop_dining"
		37: return "rooftop_garden"
		38: return "sky_lounge"
		39: return "fine_dining"
		40: return "chef_table_kitchen"
		41: return "main_production_kitchen"
		42: return "logistics_hub"
		43: return "private_vip_dining"
		44: return "grand_event_hall"
		45: return "heritage_gallery"
		46: return "poolside_garden"
		47: return "valet_parking"
		48: return "outdoor_dining_pavilion"
		49: return "grand_nusantara_pavilion"
		50: return "grand_culinary_estate"
		_: return chunk_type


func _draw_attached_restaurant_wing(
	rect: Rect2,
	chunk_type: String,
	business_level: int,
	draw_top_wall: bool,
	draw_bottom_wall: bool,
	draw_right_wall: bool
) -> void:
	# Every east-corridor chunk is a zone inside one shared restaurant envelope.
	# Only exposed perimeter edges are drawn; adjacent expansion chunks have no
	# divider, second foundation, or detached-building outline.
	var outer_right: float = rect.end.x
	var inner_left: float = rect.position.x
	var top: float = rect.position.y
	var bottom: float = rect.end.y
	var shell_width: float = rect.size.x
	var shell_height: float = rect.size.y
	var foundation_strip: float = 20.0
	var wall_thickness: float = 42.0
	var facility_style: String = get_attached_facility_style(business_level, chunk_type)
	var is_outdoor: bool = facility_style in [
		"garden",
		"themed_garden",
		"parking",
		"plaza",
		"spice_garden",
		"dropoff_parking",
		"fountain_courtyard",
		"festival_ground",
		"botanical_garden",
		"rooftop_dining",
		"rooftop_garden",
		"poolside_garden",
		"valet_parking",
		"outdoor_dining_pavilion",
		"grand_nusantara_pavilion",
		"grand_culinary_estate"
	]
	var top_inset: float = 14.0 if is_outdoor and draw_top_wall else (55.0 if draw_top_wall else 0.0)
	var bottom_inset: float = 14.0 if is_outdoor and draw_bottom_wall else (55.0 if draw_bottom_wall else 0.0)
	var right_inset: float = 14.0 if is_outdoor and draw_right_wall else (foundation_strip + wall_thickness if draw_right_wall else 0.0)
	var floor_top: float = top + top_inset
	var floor_bottom: float = bottom - bottom_inset
	var floor_right: float = outer_right - right_inset
	var floor_rect := Rect2(
		Vector2(inner_left, floor_top),
		Vector2(maxf(0.0, floor_right - inner_left), maxf(0.0, floor_bottom - floor_top))
	)

	draw_rect(rect, RESTAURANT_FOUNDATION_COLOR, true)
	draw_rect(floor_rect, _get_attached_floor_color(chunk_type, business_level), true)
	if not is_outdoor:
		_draw_restaurant_floor_details(floor_rect)

	var exposed_right_inset: float = 0.0
	if draw_right_wall:
		exposed_right_inset = 14.0 if is_outdoor else foundation_strip
	var wall_run_width: float = maxf(0.0, outer_right - inner_left - exposed_right_inset)
	if is_outdoor:
		# Gardens, parking and plazas remain open-air facilities. Their outer
		# boundary is a low curb/hedge instead of an enclosing restaurant wall.
		if draw_top_wall:
			draw_rect(Rect2(Vector2(inner_left, top), Vector2(wall_run_width, 14.0)), Color("#527347"), true)
			draw_line(Vector2(inner_left, top + 14.0), Vector2(inner_left + wall_run_width, top + 14.0), RESTAURANT_TRIM_COLOR, 2.0)
		if draw_bottom_wall:
			draw_rect(Rect2(Vector2(inner_left, bottom - 14.0), Vector2(wall_run_width, 14.0)), Color("#527347"), true)
		if draw_right_wall:
			draw_rect(Rect2(Vector2(outer_right - 14.0, top), Vector2(14.0, shell_height)), Color("#527347"), true)
	else:
		if draw_top_wall:
			draw_rect(Rect2(Vector2(inner_left, top), Vector2(wall_run_width, 45.0)), RESTAURANT_WALL_COLOR, true)
			draw_rect(Rect2(Vector2(inner_left, top), Vector2(wall_run_width, 18.0)), RESTAURANT_TRIM_COLOR, true)
		if draw_bottom_wall:
			draw_rect(
				Rect2(Vector2(inner_left, bottom - 55.0), Vector2(wall_run_width, 35.0)),
				RESTAURANT_WALL_COLOR,
				true
			)
		if draw_right_wall:
			draw_rect(
				Rect2(
					Vector2(outer_right - foundation_strip - wall_thickness, top + 45.0),
					Vector2(wall_thickness, maxf(0.0, shell_height - 100.0))
				),
				RESTAURANT_WALL_COLOR,
				true
			)
			draw_rect(
				Rect2(Vector2(outer_right - foundation_strip, top), Vector2(foundation_strip, shell_height)),
				RESTAURANT_FOUNDATION_COLOR,
				true
			)

	# Repeating trim pillars follow the same indoor facade across adjoining zones.
	if draw_top_wall and not is_outdoor:
		var pillar_x: float = inner_left + 96.0
		while pillar_x < outer_right - 90.0:
			draw_rect(
				Rect2(Vector2(pillar_x, top + 45.0), Vector2(18.0, 28.0)),
				RESTAURANT_TRIM_COLOR,
				true
			)
			pillar_x += 230.0

	var interior_rect := floor_rect.grow(-24.0)
	if interior_rect.size.x > 0.0 and interior_rect.size.y > 0.0:
		_draw_attached_facility(interior_rect, facility_style)

	var title: String = _get_module_title(chunk_type, business_level)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var title_y: float = top + (28.0 if is_outdoor else 34.0)
		draw_string(
			font,
			Vector2(inner_left + 28.0, title_y),
			title.to_upper(),
			HORIZONTAL_ALIGNMENT_LEFT,
			minf(shell_width - 70.0, 540.0),
			17,
			LABEL_COLOR
		)


func _get_attached_floor_color(chunk_type: String, business_level: int) -> Color:
	if business_level in [17, 28, 47] or chunk_type == "parking":
		return Color("#777B78")
	if business_level in [14, 19, 26, 35, 37, 46] or chunk_type == "garden":
		return Color("#78945E")
	if business_level in [20, 30, 31, 50] or (chunk_type == "decorative_area" and business_level != 45):
		return Color("#C5B28F")
	if business_level in [32, 33, 34, 49] or chunk_type == "regional_pavilion":
		return Color("#B68D60")
	if business_level in [36, 38, 48]:
		return Color("#A98B69")
	if business_level in [39, 43, 44, 45]:
		return Color("#8A6756")
	if business_level == 41 or chunk_type == "kitchen":
		return Color("#A9A69A")
	if business_level == 42 or chunk_type == "warehouse":
		return Color("#9C866B")
	if chunk_type == "service_area":
		return Color("#B7A58B")
	return RESTAURANT_WING_FLOOR_COLOR


func _draw_attached_facility(rect: Rect2, facility_style: String) -> void:
	match facility_style:
		"kitchen":
			_draw_attached_kitchen(rect)
		"central_kitchen":
			_draw_attached_central_kitchen(rect)
		"warehouse":
			_draw_attached_warehouse(rect)
		"regional_pavilion":
			_draw_attached_pavilion(rect)
		"sumatra_pavilion", "kalimantan_pavilion", "sulawesi_pavilion":
			_draw_attached_regional_pavilion(rect, facility_style)
		"garden":
			_draw_attached_garden(rect, false)
		"spice_garden":
			_draw_attached_spice_garden(rect)
		"family_dining":
			_draw_attached_family_dining(rect)
		"family_dining_iii":
			_draw_attached_family_dining_iii(rect)
		"vip_dining":
			_draw_attached_vip_dining(rect)
		"parking":
			_draw_attached_parking(rect)
		"dropoff_parking":
			_draw_attached_dropoff_parking(rect)
		"service_area":
			_draw_attached_service_area(rect)
		"sanitation_service":
			_draw_attached_sanitation_service(rect)
		"themed_garden":
			_draw_attached_garden(rect, true)
		"plaza":
			_draw_attached_plaza(rect)
		"fountain_courtyard":
			_draw_attached_fountain_courtyard(rect)
		"festival_ground":
			_draw_attached_festival_ground(rect)
		"java_pavilion", "bali_nusa_pavilion", "maluku_papua_pavilion":
			_draw_attached_cultural_pavilion(rect, facility_style)
		"botanical_garden":
			_draw_attached_botanical_garden(rect)
		"rooftop_dining":
			_draw_attached_rooftop_dining(rect)
		"rooftop_garden":
			_draw_attached_rooftop_garden(rect)
		"sky_lounge":
			_draw_attached_sky_lounge(rect)
		"fine_dining":
			_draw_attached_fine_dining(rect)
		"chef_table_kitchen":
			_draw_attached_chef_table_kitchen(rect)
		"main_production_kitchen":
			_draw_attached_main_production_kitchen(rect)
		"logistics_hub":
			_draw_attached_logistics_hub(rect)
		"private_vip_dining":
			_draw_attached_private_vip_dining(rect)
		"grand_event_hall":
			_draw_attached_grand_event_hall(rect)
		"heritage_gallery":
			_draw_attached_heritage_gallery(rect)
		"poolside_garden":
			_draw_attached_poolside_garden(rect)
		"valet_parking":
			_draw_attached_valet_parking(rect)
		"outdoor_dining_pavilion":
			_draw_attached_outdoor_dining_pavilion(rect)
		"grand_nusantara_pavilion":
			_draw_attached_grand_nusantara_pavilion(rect)
		"grand_culinary_estate":
			_draw_attached_grand_culinary_estate(rect)
		_:
			_draw_attached_dining_tables(rect)


func _draw_attached_festival_ground(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect, Color("#CBB487"), true)
	var stage_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.34, rect.position.y + rect.size.y * 0.58),
		Vector2(rect.size.x * 0.32, rect.size.y * 0.28)
	)
	draw_rect(stage_rect, Color("#78513C"), true)
	draw_rect(stage_rect.grow(-8.0), Color("#D7AD6D"), true)
	var booth_count: int = maxi(2, floori((rect.size.x - 36.0) / 142.0))
	var booth_step: float = (rect.size.x - 24.0) / float(booth_count)
	for booth_index in range(booth_count):
		var booth_x: float = rect.position.x + 12.0 + float(booth_index) * booth_step
		var booth_rect := Rect2(
			Vector2(booth_x + 8.0, rect.position.y + 18.0),
			Vector2(minf(76.0, booth_step - 18.0), 48.0)
		)
		draw_rect(booth_rect, Color("#8A5034"), true)
		draw_rect(booth_rect.grow(-6.0), Color("#E2B96F"), true)
		draw_rect(Rect2(Vector2(booth_rect.position.x, booth_rect.position.y - 10.0), Vector2(booth_rect.size.x, 12.0)), Color("#B9523D" if booth_index % 2 == 0 else "#527D67"), true)
	for flag_index in range(5):
		var flag_x: float = rect.position.x + 24.0 + float(flag_index) * (rect.size.x - 48.0) / 4.0
		draw_line(Vector2(flag_x, rect.position.y + 82.0), Vector2(flag_x, rect.position.y + 112.0), Color("#77523A"), 3.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(flag_x, rect.position.y + 84.0),
			Vector2(flag_x + 24.0, rect.position.y + 92.0),
			Vector2(flag_x, rect.position.y + 102.0)
		]), Color("#D46A4D" if flag_index % 2 == 0 else "#D6B45F"))


func _draw_attached_cultural_pavilion(rect: Rect2, pavilion_style: String) -> void:
	if rect.size.x < 150.0 or rect.size.y < 130.0:
		return
	var deck_color: Color = Color("#B68D60")
	var roof_color: Color = Color("#8D4E35")
	var accent_color: Color = Color("#E5C58C")
	match pavilion_style:
		"java_pavilion":
			deck_color = Color("#B99367")
			roof_color = Color("#68452F")
			accent_color = Color("#DDBB7B")
		"bali_nusa_pavilion":
			deck_color = Color("#C39A70")
			roof_color = Color("#9A4938")
			accent_color = Color("#E7C27E")
		"maluku_papua_pavilion":
			deck_color = Color("#A9825D")
			roof_color = Color("#426D70")
			accent_color = Color("#D5B47C")
	var deck_rect := Rect2(rect.position + Vector2(12.0, 12.0), rect.size - Vector2(24.0, 24.0))
	draw_rect(deck_rect, deck_color, true)
	var roof_rect := Rect2(deck_rect.position + Vector2(34.0, 30.0), deck_rect.size - Vector2(68.0, 60.0))
	if pavilion_style == "java_pavilion":
		var center_x: float = roof_rect.get_center().x
		draw_colored_polygon(PackedVector2Array([
			Vector2(center_x, roof_rect.position.y - 16.0),
			Vector2(roof_rect.end.x + 12.0, roof_rect.position.y + 28.0),
			Vector2(roof_rect.end.x - 10.0, roof_rect.position.y + 40.0),
			Vector2(roof_rect.position.x + 10.0, roof_rect.position.y + 40.0),
			Vector2(roof_rect.position.x - 12.0, roof_rect.position.y + 28.0)
		]), roof_color)
		draw_rect(Rect2(Vector2(roof_rect.position.x + 12.0, roof_rect.position.y + 40.0), Vector2(roof_rect.size.x - 24.0, roof_rect.size.y - 44.0)), roof_color.darkened(0.08), true)
	elif pavilion_style == "bali_nusa_pavilion":
		draw_colored_polygon(PackedVector2Array([
			Vector2(roof_rect.position.x + 10.0, roof_rect.end.y),
			Vector2(roof_rect.position.x + 28.0, roof_rect.position.y + 12.0),
			Vector2(roof_rect.get_center().x, roof_rect.position.y - 10.0),
			Vector2(roof_rect.end.x - 28.0, roof_rect.position.y + 12.0),
			Vector2(roof_rect.end.x - 10.0, roof_rect.end.y)
		]), roof_color)
		draw_rect(Rect2(roof_rect.position + Vector2(12.0, 42.0), Vector2(roof_rect.size.x - 24.0, roof_rect.size.y - 42.0)), roof_color.darkened(0.12), true)
	else:
		draw_colored_polygon(PackedVector2Array([
			Vector2(roof_rect.position.x - 4.0, roof_rect.position.y + 22.0),
			Vector2(roof_rect.get_center().x, roof_rect.position.y - 12.0),
			Vector2(roof_rect.end.x + 4.0, roof_rect.position.y + 22.0),
			Vector2(roof_rect.end.x - 12.0, roof_rect.end.y - 8.0),
			Vector2(roof_rect.position.x + 12.0, roof_rect.end.y - 8.0)
		]), roof_color)
		draw_rect(Rect2(roof_rect.position + Vector2(18.0, 48.0), Vector2(roof_rect.size.x - 36.0, roof_rect.size.y - 58.0)), roof_color.darkened(0.12), true)
	draw_rect(roof_rect, OUTLINE, false, 3.0)
	for post_point in [
		deck_rect.position + Vector2(16.0, 18.0),
		Vector2(deck_rect.end.x - 32.0, deck_rect.position.y + 18.0),
		Vector2(deck_rect.position.x + 16.0, deck_rect.end.y - 34.0),
		deck_rect.end - Vector2(32.0, 34.0)
	]:
		draw_rect(Rect2(post_point, Vector2(16.0, 22.0)), accent_color, true)
	var table_center: Vector2 = roof_rect.get_center() + Vector2(0.0, 22.0)
	draw_rect(Rect2(table_center - Vector2(32.0, 18.0), Vector2(64.0, 36.0)), accent_color, true)


func _draw_attached_botanical_garden(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	_draw_attached_garden(rect, true)
	var bed_count: int = maxi(2, floori((rect.size.x - 40.0) / 150.0))
	var bed_step: float = rect.size.x / float(bed_count)
	for bed_index in range(bed_count):
		var bed_x: float = rect.position.x + float(bed_index) * bed_step + 14.0
		var bed_rect := Rect2(
			Vector2(bed_x, rect.position.y + rect.size.y * 0.28),
			Vector2(maxf(26.0, bed_step - 28.0), rect.size.y * 0.44)
		)
		draw_rect(bed_rect, Color("#76563B"), true)
		draw_rect(bed_rect.grow(-6.0), Color("#88A85C"), true)
		for plant_index in range(3):
			var plant_center: Vector2 = Vector2(
				bed_rect.position.x + bed_rect.size.x * (float(plant_index) + 0.5) / 3.0,
				bed_rect.get_center().y
			)
			draw_circle(plant_center, 8.0, Color("#386C43"))
			draw_circle(plant_center + Vector2(4.0, -4.0), 4.0, Color("#E4C16E"))


func _draw_attached_rooftop_dining(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var rail_color: Color = Color("#E0C18A")
	var plank_x: float = rect.position.x + 24.0
	while plank_x < rect.end.x:
		draw_line(Vector2(plank_x, rect.position.y + 8.0), Vector2(plank_x, rect.end.y - 8.0), Color(0.25, 0.17, 0.11, 0.16), 2.0)
		plank_x += 38.0
	for rail_y in [rect.position.y + 12.0, rect.end.y - 12.0]:
		draw_line(Vector2(rect.position.x + 12.0, rail_y), Vector2(rect.end.x - 12.0, rail_y), rail_color, 5.0)
	var table_count: int = maxi(2, floori((rect.size.x - 40.0) / 140.0))
	var table_step: float = rect.size.x / float(table_count)
	for table_index in range(table_count):
		var center: Vector2 = Vector2(rect.position.x + table_step * (float(table_index) + 0.5), rect.get_center().y)
		draw_circle(center, 22.0, Color("#80553A"))
		draw_circle(center, 16.0, Color("#F0D6A5"))
		draw_line(center + Vector2(0.0, -33.0), center + Vector2(0.0, -22.0), Color("#6F5038"), 3.0)
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-20.0, -34.0),
			center + Vector2(20.0, -34.0),
			center + Vector2(0.0, -53.0)
		]), Color("#C16A4F" if table_index % 2 == 0 else "#5F8562"))


func _draw_attached_rooftop_garden(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	_draw_attached_garden(rect, false)
	var pergola := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.30, rect.position.y + rect.size.y * 0.30),
		Vector2(rect.size.x * 0.40, rect.size.y * 0.40)
	)
	draw_rect(pergola, Color("#76553B"), true)
	draw_rect(pergola.grow(-8.0), Color("#B98A5A"), true)
	for beam_index in range(4):
		var beam_x: float = pergola.position.x + 12.0 + float(beam_index) * (pergola.size.x - 24.0) / 3.0
		draw_line(Vector2(beam_x, pergola.position.y + 5.0), Vector2(beam_x, pergola.end.y - 5.0), Color("#684A35"), 5.0)
	for planter_x in [rect.position.x + 22.0, rect.end.x - 52.0]:
		var planter := Rect2(Vector2(planter_x, rect.position.y + 24.0), Vector2(30.0, rect.size.y - 48.0))
		draw_rect(planter, Color("#76543B"), true)
		draw_rect(planter.grow(-5.0), Color("#79A05B"), true)


func _draw_attached_sky_lounge(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var sofa_color: Color = Color("#536D72")
	var cushion_color: Color = Color("#C9B18A")
	var sofa_width: float = minf(160.0, rect.size.x * 0.34)
	for sofa_y in [rect.position.y + rect.size.y * 0.30, rect.position.y + rect.size.y * 0.68]:
		var sofa_rect := Rect2(Vector2(rect.position.x + 28.0, sofa_y - 18.0), Vector2(sofa_width, 36.0))
		draw_rect(sofa_rect, sofa_color, true)
		draw_rect(sofa_rect.grow(-6.0), cushion_color, true)
		for cushion_index in range(3):
			var cushion_x: float = sofa_rect.position.x + 12.0 + float(cushion_index) * (sofa_rect.size.x - 24.0) / 3.0
			draw_rect(Rect2(Vector2(cushion_x, sofa_rect.position.y + 7.0), Vector2(30.0, 18.0)), Color("#E4D6B9"), true)
	var bar_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.58, rect.position.y + rect.size.y * 0.22),
		Vector2(rect.size.x * 0.34, rect.size.y * 0.56)
	)
	draw_rect(bar_rect, Color("#604436"), true)
	draw_rect(bar_rect.grow(-8.0), Color("#B78A61"), true)
	for lamp_index in range(3):
		var lamp_x: float = bar_rect.position.x + 24.0 + float(lamp_index) * (bar_rect.size.x - 48.0) / 2.0
		draw_circle(Vector2(lamp_x, bar_rect.get_center().y), 8.0, Color("#E7C47C"))


func _draw_attached_fine_dining(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var table_count: int = maxi(2, floori((rect.size.x - 50.0) / 150.0))
	var table_step: float = rect.size.x / float(table_count)
	for table_index in range(table_count):
		var center: Vector2 = Vector2(
			rect.position.x + table_step * (float(table_index) + 0.5),
			rect.get_center().y
		)
		var table_rect := Rect2(center - Vector2(38.0, 25.0), Vector2(76.0, 50.0))
		draw_rect(table_rect, Color("#684438"), true)
		draw_rect(table_rect.grow(-7.0), Color("#E6D4B4"), true)
		draw_line(center + Vector2(-20.0, 0.0), center + Vector2(20.0, 0.0), Color("#B88B5B"), 3.0)
		draw_circle(center, 5.0, Color("#789078"))
		for seat_offset in [Vector2(-43.0, -8.0), Vector2(31.0, -8.0), Vector2(-6.0, -33.0), Vector2(-6.0, 21.0)]:
			draw_rect(Rect2(center + seat_offset, Vector2(12.0, 12.0)), Color("#4D3729"), true)


func _draw_attached_chef_table_kitchen(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var counter_rect := Rect2(
		Vector2(rect.position.x + 26.0, rect.position.y + rect.size.y * 0.30),
		Vector2(rect.size.x - 52.0, rect.size.y * 0.40)
	)
	draw_rect(counter_rect, Color("#5F625D"), true)
	draw_rect(counter_rect.grow(-8.0), Color("#C7C8B9"), true)
	var burner_count: int = maxi(2, floori((counter_rect.size.x - 50.0) / 112.0))
	var burner_step: float = counter_rect.size.x / float(burner_count)
	for burner_index in range(burner_count):
		var burner_center: Vector2 = Vector2(
			counter_rect.position.x + burner_step * (float(burner_index) + 0.5),
			counter_rect.get_center().y
		)
		draw_circle(burner_center, 13.0, Color("#494C49"))
		draw_circle(burner_center, 7.0, Color("#C57B43"))
		var stool_rect := Rect2(Vector2(burner_center.x - 10.0, counter_rect.end.y + 14.0), Vector2(20.0, 18.0))
		draw_rect(stool_rect, Color("#76513A"), true)
	var chef_pass_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.34, rect.position.y + 14.0),
		Vector2(rect.size.x * 0.32, 22.0)
	)
	draw_rect(chef_pass_rect, Color("#B68D60"), true)


func _draw_attached_family_dining(rect: Rect2) -> void:
	if rect.size.x < 120.0 or rect.size.y < 100.0:
		return
	var row_count: int = 2 if rect.size.y >= 170.0 else 1
	var row_spacing: float = rect.size.y / float(row_count + 1)
	var x_step: float = 150.0
	var x: float = rect.position.x + 72.0
	while x <= rect.end.x - 48.0:
		for row in range(row_count):
			_draw_table(Vector2(x, rect.position.y + row_spacing * float(row + 1)))
		x += x_step


func _draw_attached_vip_dining(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 110.0:
		return
	draw_rect(
		Rect2(rect.position + Vector2(12.0, 10.0), rect.size - Vector2(24.0, 20.0)),
		Color("#79513E"),
		false,
		5.0
	)
	var table_y: float = rect.position.y + rect.size.y * 0.5
	var table_count: int = maxi(1, floori((rect.size.x - 80.0) / 150.0))
	var spacing: float = rect.size.x / float(table_count + 1)
	for index in range(table_count):
		var center := Vector2(rect.position.x + spacing * float(index + 1), table_y)
		draw_circle(center, 27.0, Color("#8B5A36"))
		draw_circle(center, 20.0, Color("#E7C98D"))
		for angle_index in range(4):
			var angle: float = float(angle_index) * PI * 0.5
			var seat_position: Vector2 = center + Vector2(cos(angle), sin(angle)) * 36.0
			draw_rect(Rect2(seat_position - Vector2(6.0, 6.0), Vector2(12.0, 12.0)), Color("#4D3729"), true)


func _draw_attached_central_kitchen(rect: Rect2) -> void:
	if rect.size.x < 180.0 or rect.size.y < 130.0:
		return
	var counter_color: Color = Color("#626A67")
	var steel_color: Color = Color("#C6C9BE")
	var counter_width: float = rect.size.x - 36.0
	draw_rect(
		Rect2(rect.position + Vector2(18.0, 18.0), Vector2(counter_width, 48.0)),
		counter_color,
		true
	)
	draw_rect(
		Rect2(rect.position + Vector2(18.0, 18.0), Vector2(counter_width, 9.0)),
		steel_color,
		true
	)
	var prep_count: int = maxi(2, floori(counter_width / 118.0))
	var prep_step: float = counter_width / float(prep_count)
	for index in range(prep_count):
		var prep_rect := Rect2(
			Vector2(rect.position.x + 20.0 + float(index) * prep_step, rect.position.y + 96.0),
			Vector2(minf(78.0, prep_step - 16.0), 60.0)
		)
		draw_rect(prep_rect, Color("#7D6049"), true)
		draw_rect(prep_rect.grow(-8.0), Color("#D6B47C"), true)
		draw_rect(prep_rect, OUTLINE, false, 2.0)
	var island_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.28, rect.position.y + rect.size.y * 0.66),
		Vector2(rect.size.x * 0.44, 42.0)
	)
	draw_rect(island_rect, Color("#77766D"), true)
	draw_rect(island_rect.grow(-7.0), steel_color, true)
	for burner_index in range(3):
		var burner_center: Vector2 = Vector2(
			island_rect.position.x + island_rect.size.x * (float(burner_index) + 0.5) / 3.0,
			island_rect.get_center().y
		)
		draw_circle(burner_center, 9.0, Color("#4B4F4C"))
		draw_circle(burner_center, 4.0, Color("#C27C42"))


func _draw_attached_warehouse(rect: Rect2) -> void:
	if rect.size.x < 140.0 or rect.size.y < 120.0:
		return
	var rack_count: int = maxi(2, floori((rect.size.x - 28.0) / 132.0))
	var rack_step: float = (rect.size.x - 28.0) / float(rack_count)
	for rack_index in range(rack_count):
		var rack_rect := Rect2(
			Vector2(rect.position.x + 14.0 + float(rack_index) * rack_step, rect.position.y + 26.0),
			Vector2(minf(86.0, rack_step - 12.0), rect.size.y - 52.0)
		)
		if rack_rect.size.x <= 0.0:
			continue
		draw_rect(rack_rect, Color("#74543B"), true)
		for shelf_row in range(2):
			var shelf_y: float = rack_rect.position.y + 28.0 + float(shelf_row) * (rack_rect.size.y * 0.48)
			draw_rect(
				Rect2(Vector2(rack_rect.position.x + 5.0, shelf_y), Vector2(rack_rect.size.x - 10.0, 7.0)),
				Color("#D3B17B"),
				true
			)
			var crate_rect := Rect2(
				Vector2(rack_rect.position.x + 10.0, shelf_y - 23.0),
				Vector2(rack_rect.size.x - 20.0, 22.0)
			)
			draw_rect(crate_rect, Color("#B9824B"), true)
			draw_rect(crate_rect, OUTLINE, false, 2.0)


func _draw_attached_regional_pavilion(rect: Rect2, region_style: String) -> void:
	if rect.size.x < 160.0 or rect.size.y < 140.0:
		return
	var roof_color: Color = Color("#9B4F35")
	var accent_color: Color = Color("#E3BB75")
	match region_style:
		"sumatra_pavilion":
			roof_color = Color("#A64E38")
			accent_color = Color("#E7C17B")
		"kalimantan_pavilion":
			roof_color = Color("#55764E")
			accent_color = Color("#D9B16C")
		"sulawesi_pavilion":
			roof_color = Color("#8B563B")
			accent_color = Color("#E4D0A0")
	var deck_rect := Rect2(rect.position + Vector2(12.0, 16.0), rect.size - Vector2(24.0, 32.0))
	draw_rect(deck_rect, Color("#B68D60"), true)
	var roof_rect := Rect2(
		deck_rect.position + Vector2(28.0, 28.0),
		deck_rect.size - Vector2(56.0, 56.0)
	)
	draw_rect(roof_rect, roof_color.darkened(0.22), true)
	draw_rect(roof_rect.grow(-12.0), roof_color, true)
	draw_rect(roof_rect, OUTLINE, false, 4.0)
	for post_position in [
		deck_rect.position + Vector2(12.0, 12.0),
		Vector2(deck_rect.end.x - 28.0, deck_rect.position.y + 12.0),
		Vector2(deck_rect.position.x + 12.0, deck_rect.end.y - 28.0),
		deck_rect.end - Vector2(28.0, 28.0)
	]:
		draw_rect(Rect2(post_position, Vector2(16.0, 16.0)), accent_color, true)
	var stripe_y: float = roof_rect.position.y + roof_rect.size.y * 0.35
	draw_rect(
		Rect2(Vector2(roof_rect.position.x + 18.0, stripe_y), Vector2(roof_rect.size.x - 36.0, 8.0)),
		accent_color,
		true
	)
	var table_center: Vector2 = roof_rect.get_center()
	draw_rect(Rect2(table_center - Vector2(42.0, 22.0), Vector2(84.0, 44.0)), Color("#D8B47B"), true)
	draw_rect(Rect2(table_center - Vector2(42.0, 22.0), Vector2(84.0, 44.0)), OUTLINE, false, 2.0)


func _draw_attached_spice_garden(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect, Color("#6F8B55"), true)
	var path_color: Color = Color("#D8C49A")
	draw_rect(
		Rect2(Vector2(rect.position.x, rect.get_center().y - 13.0), Vector2(rect.size.x, 26.0)),
		path_color,
		true
	)
	var bed_count: int = maxi(2, floori((rect.size.x - 36.0) / 142.0))
	var bed_step: float = (rect.size.x - 24.0) / float(bed_count)
	for bed_index in range(bed_count):
		for row_index in range(2):
			var bed_rect := Rect2(
				Vector2(
					rect.position.x + 12.0 + float(bed_index) * bed_step,
					rect.position.y + 24.0 + float(row_index) * (rect.size.y * 0.52)
				),
				Vector2(bed_step - 18.0, maxf(38.0, rect.size.y * 0.29))
			)
			draw_rect(bed_rect, Color("#79563A"), true)
			draw_rect(bed_rect.grow(-6.0), Color("#7FA45B"), true)
			var plant_step: float = maxf(24.0, bed_rect.size.x / 4.0)
			var plant_x: float = bed_rect.position.x + 16.0
			while plant_x < bed_rect.end.x - 8.0:
				var plant_center: Vector2 = Vector2(plant_x, bed_rect.get_center().y)
				draw_circle(plant_center, 7.0, Color("#3F7141"))
				draw_rect(Rect2(plant_center - Vector2(2.0, 8.0), Vector2(4.0, 16.0)), Color("#B4C76E"), true)
				plant_x += plant_step


func _draw_attached_family_dining_iii(rect: Rect2) -> void:
	if rect.size.x < 160.0 or rect.size.y < 130.0:
		return
	var table_count: int = maxi(2, floori((rect.size.x - 60.0) / 170.0))
	var table_step: float = rect.size.x / float(table_count + 1)
	for index in range(table_count):
		var table_center: Vector2 = Vector2(
			rect.position.x + table_step * float(index + 1),
			rect.position.y + rect.size.y * 0.38
		)
		var table_rect := Rect2(table_center - Vector2(44.0, 25.0), Vector2(88.0, 50.0))
		draw_rect(table_rect, Color("#815332"), true)
		draw_rect(table_rect.grow(-7.0), Color("#E0BD83"), true)
		for seat_offset in [Vector2(-42.0, -40.0), Vector2(30.0, -40.0), Vector2(-42.0, 28.0), Vector2(30.0, 28.0)]:
			draw_rect(Rect2(table_center + seat_offset, Vector2(16.0, 12.0)), Color("#4D3729"), true)
	var communal_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.18, rect.position.y + rect.size.y * 0.72),
		Vector2(rect.size.x * 0.64, 25.0)
	)
	draw_rect(communal_rect, Color("#815332"), true)
	draw_rect(communal_rect.grow(-5.0), Color("#E0BD83"), true)


func _draw_attached_dropoff_parking(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect, Color("#777B78"), true)
	var lane_y: float = rect.position.y + rect.size.y * 0.66
	draw_line(
		Vector2(rect.position.x + 10.0, lane_y),
		Vector2(rect.end.x - 10.0, lane_y),
		Color("#F0E2BD"),
		4.0
	)
	var canopy_rect := Rect2(
		Vector2(rect.position.x + 18.0, rect.position.y + 16.0),
		Vector2(rect.size.x - 36.0, rect.size.y * 0.28)
	)
	draw_rect(canopy_rect, Color("#6C503B"), true)
	draw_rect(canopy_rect.grow(-7.0), Color("#D4B078"), true)
	var bay_count: int = maxi(2, floori(rect.size.x / 126.0))
	var bay_step: float = rect.size.x / float(bay_count)
	for bay_index in range(bay_count):
		var bay_center: Vector2 = Vector2(
			rect.position.x + bay_step * (float(bay_index) + 0.5),
			rect.position.y + rect.size.y * 0.51
		)
		var vehicle_rect := Rect2(bay_center - Vector2(18.0, 24.0), Vector2(36.0, 48.0))
		var vehicle_color: Color = Color("#B95B45") if bay_index % 2 == 0 else Color("#527B8D")
		draw_rect(vehicle_rect, vehicle_color, true)
		draw_rect(vehicle_rect.grow(-7.0), Color("#B8D2D5"), true)
		draw_rect(vehicle_rect, OUTLINE, false, 2.0)


func _draw_attached_sanitation_service(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var counter_rect := Rect2(
		Vector2(rect.position.x + 14.0, rect.position.y + 18.0),
		Vector2(rect.size.x - 28.0, 48.0)
	)
	draw_rect(counter_rect, Color("#66716D"), true)
	draw_rect(counter_rect.grow(-7.0), Color("#D2CBB9"), true)
	var fixture_count: int = maxi(2, floori((rect.size.x - 40.0) / 116.0))
	var fixture_step: float = (rect.size.x - 28.0) / float(fixture_count)
	for fixture_index in range(fixture_count):
		var fixture_center: Vector2 = Vector2(
			rect.position.x + 14.0 + fixture_step * (float(fixture_index) + 0.5),
			rect.position.y + rect.size.y * 0.62
		)
		var fixture_rect := Rect2(fixture_center - Vector2(28.0, 26.0), Vector2(56.0, 52.0))
		draw_rect(fixture_rect, Color("#8F806B"), true)
		draw_rect(fixture_rect.grow(-7.0), Color("#DCE3DA"), true)
		draw_circle(fixture_center, 7.0, Color("#6C9C9B"))
		for side_offset in [Vector2(-34.0, -5.0), Vector2(22.0, -5.0)]:
			draw_rect(Rect2(fixture_center + side_offset, Vector2(12.0, 12.0)), Color("#5B5144"), true)


func _draw_attached_fountain_courtyard(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect, Color("#75915C"), true)
	var path_color: Color = Color("#D8C6A2")
	draw_rect(
		Rect2(Vector2(rect.position.x, rect.get_center().y - 18.0), Vector2(rect.size.x, 36.0)),
		path_color,
		true
	)
	draw_rect(
		Rect2(Vector2(rect.get_center().x - 18.0, rect.position.y), Vector2(36.0, rect.size.y)),
		path_color,
		true
	)
	var fountain_center: Vector2 = rect.get_center()
	var fountain_radius: float = minf(54.0, minf(rect.size.x, rect.size.y) * 0.24)
	draw_circle(fountain_center, fountain_radius + 12.0, Color("#9B8664"))
	draw_circle(fountain_center, fountain_radius, Color("#66999A"))
	draw_circle(fountain_center, fountain_radius * 0.48, Color("#C1E0D5"))
	draw_circle(fountain_center, fountain_radius * 0.18, Color("#E6F0DA"))
	var bench_positions: Array[Vector2] = [
		Vector2(rect.position.x + rect.size.x * 0.24, rect.position.y + rect.size.y * 0.25),
		Vector2(rect.position.x + rect.size.x * 0.76, rect.position.y + rect.size.y * 0.25),
		Vector2(rect.position.x + rect.size.x * 0.24, rect.position.y + rect.size.y * 0.78),
		Vector2(rect.position.x + rect.size.x * 0.76, rect.position.y + rect.size.y * 0.78)
	]
	for bench_center in bench_positions:
		draw_rect(Rect2(bench_center - Vector2(24.0, 7.0), Vector2(48.0, 14.0)), Color("#79563A"), true)
		draw_rect(Rect2(bench_center - Vector2(20.0, 4.0), Vector2(40.0, 8.0)), Color("#C99B60"), true)


func _draw_attached_garden(rect: Rect2, themed: bool) -> void:
	if rect.size.x < 120.0 or rect.size.y < 100.0:
		return
	draw_rect(rect, Color("#78945E"), true)
	var path_color: Color = Color("#D6C29B")
	draw_rect(
		Rect2(Vector2(rect.position.x, rect.get_center().y - 14.0), Vector2(rect.size.x, 28.0)),
		path_color,
		true
	)
	draw_rect(
		Rect2(Vector2(rect.get_center().x - 14.0, rect.position.y), Vector2(28.0, rect.size.y)),
		path_color,
		true
	)
	var tree_centers: Array[Vector2] = [
		Vector2(rect.position.x + rect.size.x * 0.22, rect.position.y + rect.size.y * 0.28),
		Vector2(rect.position.x + rect.size.x * 0.78, rect.position.y + rect.size.y * 0.28),
		Vector2(rect.position.x + rect.size.x * 0.22, rect.position.y + rect.size.y * 0.76),
		Vector2(rect.position.x + rect.size.x * 0.78, rect.position.y + rect.size.y * 0.76)
	]
	for center in tree_centers:
		draw_rect(Rect2(center + Vector2(-5.0, 8.0), Vector2(10.0, 18.0)), Color("#704A2E"), true)
		draw_circle(center, 20.0, Color("#376A3D"))
		draw_rect(Rect2(center - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), Color("#78A85D"), true)
	if themed:
		var feature_center: Vector2 = rect.get_center()
		draw_rect(
			Rect2(feature_center - Vector2(34.0, 26.0), Vector2(68.0, 52.0)),
			Color("#9C7951"),
			true
		)
		draw_circle(feature_center, 18.0, Color("#5E9A9A"))
		draw_circle(feature_center, 9.0, Color("#B9E1D3"))
		for offset in [Vector2(-58.0, -42.0), Vector2(58.0, -42.0), Vector2(-58.0, 42.0), Vector2(58.0, 42.0)]:
			draw_rect(Rect2(feature_center + offset - Vector2(5.0, 5.0), Vector2(10.0, 10.0)), Color("#D7A65A"), true)


func _draw_attached_parking(rect: Rect2) -> void:
	if rect.size.x < 140.0 or rect.size.y < 100.0:
		return
	draw_rect(rect, Color("#777B78"), true)
	var lane_y: float = rect.position.y + rect.size.y * 0.5
	draw_line(Vector2(rect.position.x + 10.0, lane_y), Vector2(rect.end.x - 10.0, lane_y), Color("#E5D8B7"), 3.0)
	var bay_count: int = maxi(2, floori(rect.size.x / 112.0))
	var bay_width: float = rect.size.x / float(bay_count)
	for index in range(bay_count + 1):
		var bay_x: float = rect.position.x + float(index) * bay_width
		draw_line(Vector2(bay_x, rect.position.y + 8.0), Vector2(bay_x, lane_y - 8.0), Color("#E8D88A"), 2.0)
		draw_line(Vector2(bay_x, lane_y + 8.0), Vector2(bay_x, rect.end.y - 8.0), Color("#E8D88A"), 2.0)
	var car_colors: Array[Color] = [Color("#B95B45"), Color("#527B8D"), Color("#D8C08A"), Color("#55734F")]
	for index in range(mini(4, bay_count)):
		var car_width: float = minf(42.0, bay_width - 18.0)
		var car_height: float = minf(58.0, rect.size.y * 0.32)
		var car_rect := Rect2(
			Vector2(
				rect.position.x + float(index) * bay_width + (bay_width - car_width) * 0.5,
				rect.position.y + rect.size.y * 0.13
			),
			Vector2(car_width, car_height)
		)
		draw_rect(car_rect, car_colors[index], true)
		draw_rect(car_rect.grow(-7.0), Color("#B8D2D5"), true)
		draw_rect(car_rect, OUTLINE, false, 2.0)


func _draw_attached_service_area(rect: Rect2) -> void:
	if rect.size.x < 130.0 or rect.size.y < 100.0:
		return
	var counter_height: float = minf(48.0, rect.size.y * 0.25)
	draw_rect(
		Rect2(Vector2(rect.position.x + 12.0, rect.position.y + 12.0), Vector2(rect.size.x - 24.0, counter_height)),
		Color("#6F5140"),
		true
	)
	draw_rect(
		Rect2(Vector2(rect.position.x + 20.0, rect.position.y + 20.0), Vector2(rect.size.x - 40.0, maxf(10.0, counter_height - 16.0))),
		Color("#D6B27B"),
		true
	)
	var station_count: int = maxi(2, floori((rect.size.x - 32.0) / 100.0))
	var station_step: float = rect.size.x / float(station_count)
	for index in range(station_count):
		var station_rect := Rect2(
			Vector2(rect.position.x + float(index) * station_step + 12.0, rect.position.y + counter_height + 42.0),
			Vector2(minf(58.0, station_step - 20.0), minf(42.0, rect.size.y * 0.28))
		)
		if station_rect.size.x > 8.0 and station_rect.size.y > 8.0:
			draw_rect(station_rect, Color("#8D7358"), true)
			draw_rect(station_rect.grow(-6.0), Color("#E0C99A"), true)


func _draw_attached_plaza(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect, Color("#C5B28F"), true)
	var tile_step: float = 48.0
	var x: float = rect.position.x + tile_step
	while x < rect.end.x:
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), Color(0.31, 0.25, 0.18, 0.12), 1.0)
		x += tile_step
	var y: float = rect.position.y + tile_step
	while y < rect.end.y:
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color(0.31, 0.25, 0.18, 0.12), 1.0)
		y += tile_step
	var center: Vector2 = rect.get_center()
	var fountain_size: float = minf(74.0, minf(rect.size.x, rect.size.y) * 0.28)
	draw_rect(
		Rect2(
			center - Vector2(fountain_size, fountain_size),
			Vector2(fountain_size * 2.0, fountain_size * 2.0)
		),
		Color("#9D8A69"),
		true
	)
	draw_circle(center, fountain_size * 0.68, Color("#6E9FA0"))
	draw_circle(center, fountain_size * 0.34, Color("#B8DFD6"))
	for offset in [Vector2(-1.0, -1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(1.0, 1.0)]:
		var booth_center: Vector2 = center + Vector2(offset.x * rect.size.x * 0.31, offset.y * rect.size.y * 0.27)
		draw_rect(Rect2(booth_center - Vector2(24.0, 18.0), Vector2(48.0, 36.0)), Color("#8B5032"), true)
		draw_rect(Rect2(booth_center - Vector2(18.0, 12.0), Vector2(36.0, 24.0)), Color("#D6A45F"), true)


func _draw_attached_main_production_kitchen(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var steel_color: Color = Color("#C9CEC8")
	var counter_color: Color = Color("#5F6764")
	var counter_rect := Rect2(
		Vector2(rect.position.x + 18.0, rect.position.y + 22.0),
		Vector2(rect.size.x - 36.0, 54.0)
	)
	draw_rect(counter_rect, counter_color, true)
	draw_rect(Rect2(counter_rect.position, Vector2(counter_rect.size.x, 9.0)), steel_color, true)
	var station_count: int = maxi(3, floori((rect.size.x - 48.0) / 112.0))
	var station_step: float = (rect.size.x - 36.0) / float(station_count)
	for index in range(station_count):
		var station_x: float = rect.position.x + 18.0 + float(index) * station_step
		var station_rect := Rect2(
			Vector2(station_x + 6.0, rect.position.y + 116.0),
			Vector2(minf(78.0, station_step - 14.0), 74.0)
		)
		if station_rect.size.x <= 8.0:
			continue
		draw_rect(station_rect, Color("#6E5846"), true)
		draw_rect(station_rect.grow(-7.0), Color("#D5B77D"), true)
		draw_rect(station_rect, OUTLINE, false, 2.0)
		var burner_center: Vector2 = station_rect.get_center()
		draw_circle(burner_center, 13.0, Color("#414947"))
		draw_circle(burner_center, 6.0, Color("#D77D42"))
	var wash_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.27, rect.position.y + rect.size.y * 0.73),
		Vector2(rect.size.x * 0.46, 28.0)
	)
	draw_rect(wash_rect, Color("#777F79"), true)
	draw_rect(wash_rect.grow(-6.0), Color("#BFD0C9"), true)
	for sink_index in range(3):
		var sink_center := Vector2(
			wash_rect.position.x + wash_rect.size.x * (float(sink_index) + 0.5) / 3.0,
			wash_rect.get_center().y
		)
		draw_circle(sink_center, 7.0, Color("#658D91"))


func _draw_attached_logistics_hub(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var aisle_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.40, rect.position.y + 18.0),
		Vector2(rect.size.x * 0.20, rect.size.y - 36.0)
	)
	draw_rect(aisle_rect, Color("#C7B18A"), true)
	for side_index in range(2):
		var rack_x: float = rect.position.x + 18.0 if side_index == 0 else rect.end.x - rect.size.x * 0.34
		var rack_rect := Rect2(Vector2(rack_x, rect.position.y + 20.0), Vector2(rect.size.x * 0.30, rect.size.y - 40.0))
		draw_rect(rack_rect, Color("#76563C"), true)
		for shelf_index in range(3):
			var shelf_y: float = rack_rect.position.y + 18.0 + float(shelf_index) * (rack_rect.size.y - 42.0) / 2.0
			draw_rect(
				Rect2(Vector2(rack_rect.position.x + 8.0, shelf_y), Vector2(rack_rect.size.x - 16.0, 8.0)),
				Color("#D6B77E"),
				true
			)
			var crate_width: float = minf(42.0, (rack_rect.size.x - 28.0) * 0.42)
			for crate_index in range(2):
				var crate_x: float = rack_rect.position.x + 12.0 + float(crate_index) * (rack_rect.size.x * 0.48)
				var crate_rect := Rect2(Vector2(crate_x, shelf_y - 25.0), Vector2(crate_width, 22.0))
				draw_rect(crate_rect, Color("#B7834E" if (shelf_index + crate_index) % 2 == 0 else "#8A6949"), true)
				draw_rect(crate_rect, OUTLINE, false, 2.0)
	var dispatch_rect := Rect2(
		Vector2(aisle_rect.position.x + 8.0, rect.end.y - 66.0),
		Vector2(maxf(30.0, aisle_rect.size.x - 16.0), 30.0)
	)
	draw_rect(dispatch_rect, Color("#68716D"), true)
	draw_rect(dispatch_rect.grow(-6.0), Color("#D4D3C2"), true)


func _draw_attached_private_vip_dining(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect.grow(-12.0), Color("#795A50"), true)
	draw_rect(rect.grow(-24.0), Color("#9D7963"), true)
	var room_count: int = 3
	var room_width: float = (rect.size.x - 48.0) / float(room_count)
	for room_index in range(room_count):
		var room_rect := Rect2(
			Vector2(rect.position.x + 12.0 + float(room_index) * room_width, rect.position.y + 24.0),
			Vector2(room_width - 12.0, rect.size.y - 48.0)
		)
		draw_rect(room_rect, Color("#6F5146"), false, 4.0)
		var table_center: Vector2 = room_rect.get_center()
		draw_circle(table_center, 28.0, Color("#69432F"))
		draw_circle(table_center, 21.0, Color("#E5C58A"))
		for seat_offset in [Vector2(-38.0, 0.0), Vector2(30.0, 0.0), Vector2(0.0, -38.0), Vector2(0.0, 30.0)]:
			draw_rect(Rect2(table_center + seat_offset - Vector2(7.0, 7.0), Vector2(14.0, 14.0)), Color("#D5B078"), true)
		var divider_x: float = room_rect.end.x - 4.0
		if room_index < room_count - 1:
			draw_line(Vector2(divider_x, room_rect.position.y + 10.0), Vector2(divider_x, room_rect.end.y - 10.0), Color("#D9B77A"), 5.0)


func _draw_attached_grand_event_hall(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var stage_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.30, rect.position.y + 14.0),
		Vector2(rect.size.x * 0.40, 62.0)
	)
	draw_rect(stage_rect, Color("#62453C"), true)
	draw_rect(stage_rect.grow(-7.0), Color("#A96B50"), true)
	var aisle := Rect2(
		Vector2(rect.get_center().x - 22.0, stage_rect.end.y + 10.0),
		Vector2(44.0, rect.size.y - stage_rect.size.y - 30.0)
	)
	draw_rect(aisle, Color("#D8C29B"), true)
	for row_index in range(2):
		var table_y: float = rect.position.y + rect.size.y * (0.42 if row_index == 0 else 0.76)
		for column_index in range(3):
			var table_x: float = rect.position.x + rect.size.x * (0.18 + float(column_index) * 0.32)
			if absf(table_x - rect.get_center().x) < 34.0:
				continue
			var table_rect := Rect2(Vector2(table_x - 36.0, table_y - 20.0), Vector2(72.0, 40.0))
			draw_rect(table_rect, Color("#79523A"), true)
			draw_rect(table_rect.grow(-6.0), Color("#E1C48B"), true)
			for seat_offset in [Vector2(-26.0, -30.0), Vector2(18.0, -30.0), Vector2(-26.0, 21.0), Vector2(18.0, 21.0)]:
				draw_rect(Rect2(table_rect.position + seat_offset, Vector2(12.0, 10.0)), Color("#4D3729"), true)
	for light_index in range(5):
		var light_x: float = rect.position.x + 42.0 + float(light_index) * (rect.size.x - 84.0) / 4.0
		draw_circle(Vector2(light_x, rect.position.y + 106.0), 7.0, Color("#E8C77D"))


func _draw_attached_heritage_gallery(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var center_path := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.43, rect.position.y + 12.0),
		Vector2(rect.size.x * 0.14, rect.size.y - 24.0)
	)
	draw_rect(center_path, Color("#D7C4A0"), true)
	var exhibit_count: int = maxi(3, floori((rect.size.x - 48.0) / 118.0))
	var exhibit_step: float = (rect.size.x - 24.0) / float(exhibit_count)
	for exhibit_index in range(exhibit_count):
		for row_index in range(2):
			var exhibit_rect := Rect2(
				Vector2(
					rect.position.x + 12.0 + float(exhibit_index) * exhibit_step,
					rect.position.y + 28.0 + float(row_index) * (rect.size.y * 0.53)
				),
				Vector2(exhibit_step - 16.0, rect.size.y * 0.25)
			)
			draw_rect(exhibit_rect, Color("#79563D"), true)
			draw_rect(exhibit_rect.grow(-6.0), Color("#D8BD8C"), true)
			var artifact_center: Vector2 = exhibit_rect.get_center()
			var artifact_color: Color = [Color("#B45E43"), Color("#5B8580"), Color("#C59A4D")][(exhibit_index + row_index) % 3]
			draw_circle(artifact_center, 12.0, artifact_color)
			draw_rect(Rect2(artifact_center - Vector2(3.0, 18.0), Vector2(6.0, 36.0)), Color("#6B4B34"), true)
			draw_rect(exhibit_rect, OUTLINE, false, 2.0)


func _draw_attached_poolside_garden(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect, Color("#77935D"), true)
	var pool_rect := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.23, rect.position.y + rect.size.y * 0.25),
		Vector2(rect.size.x * 0.54, rect.size.y * 0.48)
	)
	draw_rect(pool_rect.grow(12.0), Color("#D5BD91"), true)
	draw_rect(pool_rect, Color("#5D969C"), true)
	draw_rect(pool_rect.grow(-8.0), Color("#8AC2BD"), false, 3.0)
	for ripple_index in range(4):
		var ripple_x: float = pool_rect.position.x + 24.0 + float(ripple_index) * (pool_rect.size.x - 48.0) / 3.0
		draw_line(Vector2(ripple_x, pool_rect.position.y + 24.0), Vector2(ripple_x + 18.0, pool_rect.position.y + 24.0), Color("#D1E7DA"), 3.0)
		draw_line(Vector2(ripple_x, pool_rect.end.y - 24.0), Vector2(ripple_x + 18.0, pool_rect.end.y - 24.0), Color("#D1E7DA"), 3.0)
	for lounger_index in range(3):
		var lounger_y: float = rect.position.y + 42.0 + float(lounger_index) * (rect.size.y - 84.0) / 2.0
		var lounger_rect := Rect2(Vector2(rect.position.x + 18.0, lounger_y), Vector2(34.0, 22.0))
		draw_rect(lounger_rect, Color("#E0C18A"), true)
		draw_rect(lounger_rect.grow(-5.0), Color("#A95D45"), true)
		var right_lounger := Rect2(Vector2(rect.end.x - 52.0, lounger_y), Vector2(34.0, 22.0))
		draw_rect(right_lounger, Color("#E0C18A"), true)
		draw_rect(right_lounger.grow(-5.0), Color("#547C78"), true)


func _draw_attached_valet_parking(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect, Color("#737977"), true)
	var drive_lane := Rect2(
		Vector2(rect.position.x + 10.0, rect.position.y + rect.size.y * 0.67),
		Vector2(rect.size.x - 20.0, rect.size.y * 0.20)
	)
	draw_rect(drive_lane, Color("#585D5C"), true)
	draw_line(Vector2(drive_lane.position.x + 8.0, drive_lane.get_center().y), Vector2(drive_lane.end.x - 8.0, drive_lane.get_center().y), Color("#E7DDBF"), 3.0)
	var canopy := Rect2(
		Vector2(rect.position.x + rect.size.x * 0.28, rect.position.y + 16.0),
		Vector2(rect.size.x * 0.44, rect.size.y * 0.26)
	)
	draw_rect(canopy, Color("#614735"), true)
	draw_rect(canopy.grow(-7.0), Color("#D7B77D"), true)
	for car_index in range(3):
		var car_center := Vector2(
			rect.position.x + rect.size.x * (0.20 + float(car_index) * 0.30),
			rect.position.y + rect.size.y * 0.52
		)
		var car_rect := Rect2(car_center - Vector2(20.0, 26.0), Vector2(40.0, 52.0))
		draw_rect(car_rect, [Color("#A64F43"), Color("#526F7D"), Color("#D1B16F")][car_index], true)
		draw_rect(car_rect.grow(-8.0), Color("#B8D2D5"), true)
		draw_rect(car_rect, OUTLINE, false, 2.0)
	var valet_booth := Rect2(Vector2(rect.position.x + rect.size.x * 0.78, rect.position.y + 22.0), Vector2(54.0, 42.0))
	draw_rect(valet_booth, Color("#73523A"), true)
	draw_rect(valet_booth.grow(-6.0), Color("#E0C18A"), true)


func _draw_attached_outdoor_dining_pavilion(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var deck_rect := rect.grow(-12.0)
	draw_rect(deck_rect, Color("#B99065"), true)
	var roof_rect := Rect2(
		deck_rect.position + Vector2(34.0, 30.0),
		deck_rect.size - Vector2(68.0, 60.0)
	)
	draw_rect(roof_rect, Color("#64452F"), true)
	draw_rect(roof_rect.grow(-10.0), Color("#9B5A3C"), true)
	draw_rect(roof_rect, OUTLINE, false, 3.0)
	for post_point in [
		deck_rect.position + Vector2(12.0, 12.0),
		Vector2(deck_rect.end.x - 28.0, deck_rect.position.y + 12.0),
		Vector2(deck_rect.position.x + 12.0, deck_rect.end.y - 28.0),
		deck_rect.end - Vector2(28.0, 28.0)
	]:
		draw_rect(Rect2(post_point, Vector2(16.0, 18.0)), Color("#E3C58A"), true)
	var table_count: int = maxi(2, floori((roof_rect.size.x - 36.0) / 145.0))
	var table_step: float = roof_rect.size.x / float(table_count)
	for table_index in range(table_count):
		var table_center := Vector2(
			roof_rect.position.x + table_step * (float(table_index) + 0.5),
			roof_rect.get_center().y
		)
		_draw_table(table_center)


func _draw_attached_grand_nusantara_pavilion(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	var deck_rect := rect.grow(-14.0)
	draw_rect(deck_rect, Color("#C09A6B"), true)
	var roof_rect := Rect2(
		deck_rect.position + Vector2(38.0, 38.0),
		deck_rect.size - Vector2(76.0, 76.0)
	)
	var roof_center: Vector2 = roof_rect.get_center()
	draw_colored_polygon(PackedVector2Array([
		Vector2(roof_rect.position.x, roof_rect.position.y + 30.0),
		Vector2(roof_center.x, roof_rect.position.y - 16.0),
		Vector2(roof_rect.end.x, roof_rect.position.y + 30.0),
		Vector2(roof_rect.end.x - 14.0, roof_rect.end.y - 12.0),
		Vector2(roof_rect.position.x + 14.0, roof_rect.end.y - 12.0)
	]), Color("#71432F"))
	draw_rect(Rect2(roof_rect.position + Vector2(24.0, 54.0), roof_rect.size - Vector2(48.0, 66.0)), Color("#9B563A"), true)
	draw_rect(roof_rect, OUTLINE, false, 4.0)
	for accent_index in range(4):
		var accent_x: float = deck_rect.position.x + 22.0 + float(accent_index) * (deck_rect.size.x - 44.0) / 3.0
		draw_rect(Rect2(Vector2(accent_x, deck_rect.position.y + 12.0), Vector2(14.0, 22.0)), Color("#E6C47F"), true)
		draw_rect(Rect2(Vector2(accent_x, deck_rect.end.y - 34.0), Vector2(14.0, 22.0)), Color("#E6C47F"), true)
	draw_circle(roof_center + Vector2(0.0, 18.0), 28.0, Color("#D8B878"))
	draw_circle(roof_center + Vector2(0.0, 18.0), 14.0, Color("#8A5940"))


func _draw_attached_grand_culinary_estate(rect: Rect2) -> void:
	if rect.size.x < 150.0 or rect.size.y < 120.0:
		return
	draw_rect(rect.grow(-10.0), Color("#D3BE91"), true)
	var border_rect := rect.grow(-24.0)
	draw_rect(border_rect, Color("#A88A5D"), false, 7.0)
	var horizontal_path := Rect2(
		Vector2(rect.position.x + 12.0, rect.get_center().y - 18.0),
		Vector2(rect.size.x - 24.0, 36.0)
	)
	var vertical_path := Rect2(
		Vector2(rect.get_center().x - 18.0, rect.position.y + 12.0),
		Vector2(36.0, rect.size.y - 24.0)
	)
	draw_rect(horizontal_path, Color("#E8D7B5"), true)
	draw_rect(vertical_path, Color("#E8D7B5"), true)
	var estate_center: Vector2 = rect.get_center()
	var seal_radius: float = minf(64.0, minf(rect.size.x, rect.size.y) * 0.22)
	draw_circle(estate_center, seal_radius + 17.0, Color("#8E6B45"))
	draw_circle(estate_center, seal_radius + 8.0, Color("#E0C17F"))
	draw_circle(estate_center, seal_radius, Color("#7B5540"))
	draw_circle(estate_center, seal_radius * 0.68, Color("#D7B66E"))
	draw_circle(estate_center, seal_radius * 0.42, Color("#8E6847"))
	var star_points := PackedVector2Array()
	for point_index in range(10):
		var angle: float = -PI * 0.5 + float(point_index) * PI / 5.0
		var radius: float = seal_radius * (0.55 if point_index % 2 == 0 else 0.25)
		star_points.append(estate_center + Vector2(cos(angle), sin(angle)) * radius)
	draw_colored_polygon(star_points, Color("#F1D99A"))
	for garden_offset in [
		Vector2(-1.0, -1.0), Vector2(1.0, -1.0),
		Vector2(-1.0, 1.0), Vector2(1.0, 1.0)
	]:
		var garden_center := estate_center + Vector2(garden_offset.x * rect.size.x * 0.34, garden_offset.y * rect.size.y * 0.32)
		draw_circle(garden_center, 24.0, Color("#47774B"))
		draw_circle(garden_center + Vector2(-8.0, -4.0), 10.0, Color("#7FA65E"))
		draw_circle(garden_center + Vector2(8.0, 4.0), 10.0, Color("#6D9552"))


func _draw_restaurant_floor_details(rect: Rect2) -> void:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	# Low-contrast tile seams continue the existing pixel-art floor without
	# introducing the prominent grid/border seen on standalone modules.
	var step: float = 64.0
	var x: float = rect.position.x + step
	while x < rect.end.x:
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), RESTAURANT_FLOOR_DETAIL_COLOR, 1.0)
		x += step
	var y: float = rect.position.y + step
	while y < rect.end.y:
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), RESTAURANT_FLOOR_DETAIL_COLOR, 1.0)
		y += step


func _draw_attached_dining_tables(rect: Rect2) -> void:
	if rect.size.x < 120.0 or rect.size.y < 120.0:
		return
	var row_positions: Array[float] = [rect.position.y + rect.size.y * 0.32, rect.position.y + rect.size.y * 0.72]
	var x: float = rect.position.x + 76.0
	while x <= rect.end.x - 48.0:
		for row_y in row_positions:
			_draw_table(Vector2(x, row_y))
		x += 148.0


func _draw_attached_kitchen(rect: Rect2) -> void:
	if rect.size.x < 120.0 or rect.size.y < 120.0:
		return
	draw_rect(Rect2(Vector2(rect.position.x, rect.position.y + 18.0), Vector2(rect.size.x, 60.0)), Color("#77766D"), true)
	var station_count: int = maxi(1, floori((rect.size.x - 40.0) / 110.0))
	var step: float = (rect.size.x - 40.0) / float(station_count)
	for index in range(station_count):
		var station_rect := Rect2(
			Vector2(rect.position.x + 20.0 + float(index) * step, rect.position.y + 115.0),
			Vector2(70.0, 72.0)
		)
		draw_rect(station_rect, Color("#6F5140"), true)
		draw_rect(station_rect.grow(-9.0), Color("#D9A45C"), true)
		draw_rect(station_rect, OUTLINE, false, 3.0)


func _draw_attached_pavilion(rect: Rect2) -> void:
	if rect.size.x < 180.0 or rect.size.y < 180.0:
		return
	var deck_rect := Rect2(
		rect.position + Vector2(10.0, 12.0),
		rect.size - Vector2(20.0, 24.0)
	)
	draw_rect(deck_rect, Color("#B68D60"), true)
	var roof_rect := Rect2(
		deck_rect.position + Vector2(34.0, 28.0),
		deck_rect.size - Vector2(68.0, 56.0)
	)
	draw_rect(roof_rect, Color("#5E3928"), true)
	draw_rect(roof_rect.grow(-12.0), Color("#8B5131"), true)
	draw_rect(roof_rect, OUTLINE, false, 4.0)
	for post_position in [
		deck_rect.position + Vector2(18.0, 18.0),
		Vector2(deck_rect.end.x - 34.0, deck_rect.position.y + 18.0),
		Vector2(deck_rect.position.x + 18.0, deck_rect.end.y - 34.0),
		deck_rect.end - Vector2(34.0, 34.0)
	]:
		draw_rect(Rect2(post_position, Vector2(18.0, 18.0)), Color("#E1BC7D"), true)
	var table_center: Vector2 = roof_rect.get_center()
	draw_rect(
		Rect2(table_center - Vector2(34.0, 20.0), Vector2(68.0, 40.0)),
		Color("#D8B47B"),
		true
	)


func _draw_module(rect: Rect2, chunk_type: String, business_level: int) -> void:
	var base_color: Color = _get_base_color(chunk_type)
	draw_rect(rect, base_color, true)
	_draw_tile_grid(rect)
	draw_rect(rect, OUTLINE, false, 5.0)

	var inner_rect := Rect2(
		rect.position + Vector2(54.0, 68.0),
		rect.size - Vector2(108.0, 130.0)
	)
	if inner_rect.size.x <= 0.0 or inner_rect.size.y <= 0.0:
		return
	match chunk_type:
		"garden":
			_draw_garden(inner_rect)
		"parking":
			_draw_parking(inner_rect)
		"kitchen":
			_draw_kitchen(inner_rect)
		"warehouse":
			_draw_warehouse(inner_rect)
		"regional_pavilion":
			_draw_pavilion(inner_rect, Color("#8A4D2C"))
		"service_area":
			_draw_service_building(inner_rect)
		"decorative_area":
			_draw_plaza(inner_rect)
		_:
			_draw_dining_area(inner_rect)

	var title: String = _get_module_title(chunk_type, business_level)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		draw_string(
			font,
			Vector2(rect.position.x + 18.0, rect.position.y + 34.0),
			"LEVEL %02d  ·  %s" % [business_level, title],
			HORIZONTAL_ALIGNMENT_LEFT,
			rect.size.x - 36.0,
			18,
			LABEL_COLOR
		)


func _draw_tile_grid(rect: Rect2) -> void:
	var tile_size: float = 32.0
	var x: float = rect.position.x + tile_size
	while x < rect.end.x:
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), TILE_LINE, 1.0)
		x += tile_size
	var y: float = rect.position.y + tile_size
	while y < rect.end.y:
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), TILE_LINE, 1.0)
		y += tile_size


func _draw_dining_area(rect: Rect2) -> void:
	draw_rect(rect, Color("#B98B58"), true)
	_draw_pavilion(Rect2(rect.position + Vector2(22, 24), rect.size - Vector2(44, 48)), Color("#754126"))
	var column_spacing: float = 138.0
	var row_positions: Array[float] = [rect.size.y * 0.32, rect.size.y * 0.70]
	var x: float = 78.0
	while x <= rect.size.x - 48.0:
		for row_y in row_positions:
			_draw_table(rect.position + Vector2(x, row_y))
		x += column_spacing


func _draw_kitchen(rect: Rect2) -> void:
	draw_rect(rect, Color("#A9A69A"), true)
	draw_rect(Rect2(rect.position + Vector2(24, 24), Vector2(rect.size.x - 48, 76)), Color("#5A5D58"), true)
	var station_count: int = maxi(1, floori((rect.size.x - 76.0) / 88.0))
	var usable_width: float = rect.size.x - 76.0
	var step: float = usable_width / float(station_count)
	for index in range(station_count):
		var station_rect := Rect2(
			rect.position + Vector2(38.0 + float(index) * step, 150.0),
			Vector2(64, 76)
		)
		draw_rect(station_rect, Color("#6F5140"), true)
		draw_rect(station_rect.grow(-9), Color("#D9A45C"), true)
		draw_rect(station_rect, OUTLINE, false, 3.0)


func _draw_warehouse(rect: Rect2) -> void:
	draw_rect(rect, Color("#9C866B"), true)
	var columns: int = maxi(2, floori((rect.size.x - 32.0) / 92.0))
	var column_step: float = (rect.size.x - 32.0) / float(columns)
	for row in range(2):
		for column in range(columns):
			var crate_rect := Rect2(
				rect.position + Vector2(16.0 + column * column_step, 42 + row * 112),
				Vector2(minf(68.0, column_step - 8.0), 76)
			)
			draw_rect(crate_rect, Color("#A66F43"), true)
			draw_rect(crate_rect.grow(-8), Color("#C8945F"), true)
			draw_rect(crate_rect, OUTLINE, false, 3.0)
			draw_line(crate_rect.position + Vector2(10, 38), crate_rect.position + Vector2(crate_rect.size.x - 10, 38), OUTLINE, 3.0)


func _draw_pavilion(rect: Rect2, roof_color: Color) -> void:
	draw_rect(rect, Color("#C5A06A"), true)
	var roof := Rect2(rect.position + Vector2(38, 34), rect.size - Vector2(76, 78))
	draw_rect(roof, roof_color.darkened(0.18), true)
	draw_rect(roof.grow(-12), roof_color, true)
	draw_rect(roof, OUTLINE, false, 5.0)
	for x_offset in [54.0, rect.size.x - 72.0]:
		for y_offset in [50.0, rect.size.y - 68.0]:
			draw_rect(Rect2(rect.position + Vector2(x_offset, y_offset), Vector2(18, 18)), Color("#E8D3A4"), true)


func _draw_garden(rect: Rect2) -> void:
	draw_rect(rect, Color("#477B48"), true)
	draw_rect(Rect2(rect.position + Vector2(0, rect.size.y * 0.43), Vector2(rect.size.x, 44)), Color("#C5A77B"), true)
	draw_rect(Rect2(rect.position + Vector2(rect.size.x * 0.45, 0), Vector2(42, rect.size.y)), Color("#C5A77B"), true)
	var tree_points: Array[Vector2] = [
		Vector2(86, 80), Vector2(340, 80), Vector2(86, 286), Vector2(340, 286),
		Vector2(214, 80), Vector2(214, 286)
	]
	for point in tree_points:
		var center: Vector2 = rect.position + point
		draw_rect(Rect2(center + Vector2(-15, 18), Vector2(30, 26)), Color("#69472D"), true)
		draw_circle(center, 29.0, Color("#2F6339"))
		draw_rect(Rect2(center + Vector2(-12, -12), Vector2(24, 24)), Color("#75A85D"), true)


func _draw_parking(rect: Rect2) -> void:
	draw_rect(rect, Color("#696B69"), true)
	for index in range(1, 6):
		var x: float = rect.position.x + float(index) * rect.size.x / 6.0
		draw_line(Vector2(x, rect.position.y + 32), Vector2(x, rect.end.y - 32), Color("#F2D77A"), 5.0)
	var car_colors: Array[Color] = [
		Color("#B95B45"), Color("#527B8D"), Color("#D8C08A"), Color("#55734F")
	]
	for index in range(car_colors.size()):
		var car_rect := Rect2(rect.position + Vector2(60 + index * 96, 118), Vector2(48, 96))
		draw_rect(car_rect, car_colors[index], true)
		draw_rect(car_rect.grow(-10), Color("#B8D2D5"), true)
		draw_rect(car_rect, OUTLINE, false, 3.0)


func _draw_service_building(rect: Rect2) -> void:
	draw_rect(rect, Color("#B7A58B"), true)
	var building_rect := Rect2(rect.position + Vector2(84, 66), rect.size - Vector2(168, 132))
	draw_rect(building_rect, Color("#82664B"), true)
	draw_rect(building_rect.grow(-14), Color("#D5B98B"), true)
	draw_rect(building_rect, OUTLINE, false, 5.0)
	var window_step: float = (building_rect.size.x - 60.0) / 3.0
	for index in range(3):
		draw_rect(Rect2(building_rect.position + Vector2(30.0 + index * window_step, 76), Vector2(46, 42)), Color("#587A83"), true)


func _draw_plaza(rect: Rect2) -> void:
	draw_rect(rect, Color("#C7B28D"), true)
	draw_rect(rect.grow(-54), Color("#D7C7A8"), true)
	draw_rect(Rect2(rect.get_center() - Vector2(76, 76), Vector2(152, 152)), Color("#9D8A69"), true)
	draw_circle(rect.get_center(), 48.0, Color("#6E9FA0"))
	draw_circle(rect.get_center(), 24.0, Color("#A8D4CF"))
	for point in [Vector2(86, 86), Vector2(rect.size.x - 86, 86), Vector2(86, rect.size.y - 86), Vector2(rect.size.x - 86, rect.size.y - 86)]:
		draw_rect(Rect2(rect.position + point - Vector2(14, 14), Vector2(28, 28)), Color("#6E8A56"), true)


func _draw_table(table_position: Vector2) -> void:
	draw_rect(Rect2(table_position - Vector2(23, 18), Vector2(46, 36)), Color("#815332"), true)
	draw_rect(Rect2(table_position - Vector2(16, 11), Vector2(32, 22)), Color("#D9B47B"), true)
	for offset in [Vector2(-30, -4), Vector2(24, -4), Vector2(-5, -27), Vector2(-5, 20)]:
		draw_rect(Rect2(table_position + offset, Vector2(12, 12)), Color("#4D3729"), true)


func _get_base_color(chunk_type: String) -> Color:
	match chunk_type:
		"garden": return Color("#477B48")
		"parking": return Color("#696B69")
		"kitchen": return Color("#A9A69A")
		"warehouse": return Color("#9C866B")
		"regional_pavilion": return Color("#B68D60")
		"service_area": return Color("#A99A83")
		"decorative_area": return Color("#C7B28D")
		_: return Color("#B98B58")


func _get_module_title(chunk_type: String, business_level: int) -> String:
	var blueprint: Dictionary = _automatic_system.get_blueprint_for_level(business_level)
	if not blueprint.is_empty():
		return str(blueprint.get("display_name", "Area Restoran"))
	match chunk_type:
		"garden": return "Taman Restoran"
		"parking": return "Area Parkir"
		"kitchen": return "Dapur Tambahan"
		"warehouse": return "Gudang Restoran"
		"regional_pavilion": return "Paviliun Kuliner"
		"service_area": return "Area Layanan"
		"decorative_area": return "Plaza Restoran"
		_: return "Ruang Makan"


func _on_expansion_changed(
	_chunk_coordinate: Vector2i,
	_chunk_id: String,
	_chunk_type: String
) -> void:
	queue_redraw()


func _on_expansion_snapshot_restored(_chunk_count: int) -> void:
	queue_redraw()


func _on_automatic_expansion_completed(
	_business_level: int,
	_chunk_coordinate: Vector2i,
	_chunk_type: String,
	_display_name: String
) -> void:
	queue_redraw()


func _on_visual_stage_changed(
	_business_level: int,
	_visual_stage_id: String,
	_display_name: String
) -> void:
	queue_redraw()
