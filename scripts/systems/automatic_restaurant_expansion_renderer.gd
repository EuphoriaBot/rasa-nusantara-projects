class_name AutomaticRestaurantExpansionRenderer
extends Node2D

const OUTLINE: Color = Color("#3B2A20")
const LABEL_COLOR: Color = Color("#FFF2D5")
const TILE_LINE: Color = Color(0.18, 0.14, 0.10, 0.18)
const FIRST_EXPANSION_LEVEL: int = 11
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
	for record in _automatic_system.get_automatic_expansion_chunks():
		var rect: Rect2 = get_display_rect(record)
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		if _is_primary_east_restaurant_expansion(record):
			_draw_attached_restaurant_wing(
				rect,
				str(record.get("chunk_type", "dining_area")),
				int(record.get("business_level", 0))
			)
		else:
			_draw_module(
				rect,
				str(record.get("chunk_type", "")),
				int(record.get("business_level", 0))
			)


func _is_primary_east_restaurant_expansion(record: Dictionary) -> bool:
	if not is_initialized():
		return false
	if int(record.get("business_level", 0)) < FIRST_EXPANSION_LEVEL:
		return false
	var grid_data: RestaurantExpansionGridData = _expansion_system.get_grid_data()
	if grid_data == null:
		return false
	var core_rect: Rect2i = grid_data.get_core_chunk_rect()
	var core_right: int = core_rect.position.x + core_rect.size.x
	var coordinate := Vector2i(
		int(record.get("chunk_x", 0)),
		int(record.get("chunk_y", 0))
	)
	# Only the first free chunk directly east of the core may merge into the
	# restaurant shell. If manually owned land blocks this edge, never paint over it.
	return coordinate == Vector2i(core_right, core_rect.position.y)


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
	if not _is_primary_east_restaurant_expansion(record):
		return logical_rect

	var active_stage: BusinessVisualStage = (
		_visual_stage_controller.get_active_stage()
		as BusinessVisualStage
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
	var attached_rect := Rect2(
		Vector2(shell_top.x, shell_top.y),
		Vector2(logical_rect.end.x - shell_top.x, shell_bottom.y - shell_top.y)
	)
	if attached_rect.size.x <= 0.0 or attached_rect.size.y <= 0.0:
		return logical_rect
	return attached_rect


func _draw_attached_restaurant_wing(
	rect: Rect2,
	chunk_type: String,
	business_level: int
) -> void:
	# Redraw the existing right edge as one larger restaurant envelope. The
	# overlap deliberately covers the old right wall, so no internal border
	# remains between the original building and its new dining wing.
	var outer_right: float = rect.end.x
	var inner_left: float = rect.position.x
	var top: float = rect.position.y
	var bottom: float = rect.end.y
	var shell_width: float = rect.size.x
	var shell_height: float = rect.size.y
	var foundation_strip: float = 20.0
	var wall_thickness: float = 42.0
	var floor_top: float = top + 55.0
	var floor_bottom: float = bottom - 55.0
	var floor_right: float = outer_right - foundation_strip - wall_thickness

	# One continuous foundation and one continuous interior floor.
	draw_rect(rect, RESTAURANT_FOUNDATION_COLOR, true)
	draw_rect(
		Rect2(
			Vector2(inner_left, floor_top),
			Vector2(maxf(0.0, floor_right - inner_left), floor_bottom - floor_top)
		),
		RESTAURANT_WING_FLOOR_COLOR,
		true
	)
	_draw_restaurant_floor_details(
		Rect2(
			Vector2(inner_left, floor_top),
			Vector2(maxf(0.0, floor_right - inner_left), floor_bottom - floor_top)
		)
	)

	# Extend the back and front walls across the new width. The left edge is
	# intentionally open and has no outline or divider.
	var wall_run_width: float = maxf(0.0, outer_right - inner_left - foundation_strip)
	draw_rect(Rect2(Vector2(inner_left, top), Vector2(wall_run_width, 45.0)), RESTAURANT_WALL_COLOR, true)
	draw_rect(Rect2(Vector2(inner_left, top), Vector2(wall_run_width, 18.0)), RESTAURANT_TRIM_COLOR, true)
	draw_rect(
		Rect2(Vector2(inner_left, bottom - 55.0), Vector2(wall_run_width, 35.0)),
		RESTAURANT_WALL_COLOR,
		true
	)

	# The only new vertical wall is the exterior wall at the far-right edge.
	draw_rect(
		Rect2(
			Vector2(outer_right - foundation_strip - wall_thickness, top + 45.0),
			Vector2(wall_thickness, shell_height - 100.0)
		),
		RESTAURANT_WALL_COLOR,
		true
	)
	draw_rect(
		Rect2(Vector2(outer_right - foundation_strip, top), Vector2(foundation_strip, shell_height)),
		RESTAURANT_FOUNDATION_COLOR,
		true
	)

	# Repeating pillars make the extension read as the same facade, not a second building.
	var pillar_x: float = inner_left + 96.0
	while pillar_x < outer_right - 90.0:
		draw_rect(
			Rect2(Vector2(pillar_x, top + 45.0), Vector2(18.0, 28.0)),
			RESTAURANT_TRIM_COLOR,
			true
		)
		pillar_x += 230.0

	var interior_rect := Rect2(
		Vector2(inner_left + 45.0, floor_top + 24.0),
		Vector2(maxf(0.0, floor_right - inner_left - 90.0), floor_bottom - floor_top - 48.0)
	)
	match chunk_type:
		"kitchen":
			_draw_attached_kitchen(interior_rect)
		"regional_pavilion":
			_draw_attached_pavilion(interior_rect)
		_:
			_draw_attached_dining_tables(interior_rect)

	var title: String = _get_module_title(chunk_type, business_level)
	var font: Font = ThemeDB.fallback_font
	if font != null:
		draw_string(
			font,
			Vector2(inner_left + 28.0, top + 34.0),
			title.to_upper(),
			HORIZONTAL_ALIGNMENT_LEFT,
			minf(shell_width - 70.0, 540.0),
			17,
			LABEL_COLOR
		)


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
	var roof_rect := Rect2(
		rect.position + Vector2(28.0, 30.0),
		rect.size - Vector2(56.0, 60.0)
	)
	draw_rect(roof_rect, Color("#754126"), true)
	draw_rect(roof_rect.grow(-14.0), Color("#98623A"), true)
	draw_rect(roof_rect, OUTLINE, false, 4.0)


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
