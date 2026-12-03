class_name ProtoLayout
extends RefCounted

const NUM_COLS: int = 62
const HOLE_SPACING: float = 24.0
const BOARD_MARGIN_X: float = 44.0
const BOARD_WIDTH: float = 1552.0
const BOARD_HEIGHT: float = 416.0

const RAIL_TOP_POS_Y: float = 32.0
const RAIL_TOP_NEG_Y: float = 56.0
const STRIP_TOP_ROWS: Array[String] = ["A", "B", "C", "D", "E"]
const STRIP_TOP_Y: Array[float] = [92.0, 116.0, 140.0, 164.0, 188.0]
const TRENCH_TOP_Y: float = 200.0
const TRENCH_BOT_Y: float = 216.0
const STRIP_BOT_ROWS: Array[String] = ["F", "G", "H", "I", "J"]
const STRIP_BOT_Y: Array[float] = [228.0, 252.0, 276.0, 300.0, 324.0]
const RAIL_BOT_POS_Y: float = 360.0
const RAIL_BOT_NEG_Y: float = 384.0

static var _hole_pos_cache: Dictionary = {}
static var _bus_holes_cache: Dictionary = {}
static var _all_holes_cache: Array[String] = []


static func _ensure_cache() -> void:
	if not _hole_pos_cache.is_empty():
		return
	for col in range(1, NUM_COLS + 1):
		var x: float = BOARD_MARGIN_X + float(col - 1) * HOLE_SPACING
		var col_str := "%02d" % col

		# Power rails
		var rails := [
			["rail_top_pos", RAIL_TOP_POS_Y],
			["rail_top_neg", RAIL_TOP_NEG_Y],
			["rail_bot_pos", RAIL_BOT_POS_Y],
			["rail_bot_neg", RAIL_BOT_NEG_Y],
		]
		for r in rails:
			var bus_id: String = r[0]
			var y: float = r[1]
			var hid := "%s_%s" % [bus_id, col_str]
			_hole_pos_cache[hid] = Vector2(x, y)
			_all_holes_cache.append(hid)
			if not _bus_holes_cache.has(bus_id):
				_bus_holes_cache[bus_id] = [] as Array[String]
			_bus_holes_cache[bus_id].append(hid)

		# Top 5-pin comb
		var top_bus := "col_%s_top" % col_str
		_bus_holes_cache[top_bus] = [] as Array[String]
		for i in range(STRIP_TOP_ROWS.size()):
			var hid := "col_%s_%s" % [col_str, STRIP_TOP_ROWS[i]]
			_hole_pos_cache[hid] = Vector2(x, STRIP_TOP_Y[i])
			_all_holes_cache.append(hid)
			_bus_holes_cache[top_bus].append(hid)

		# Bottom 5-pin comb
		var bot_bus := "col_%s_bot" % col_str
		_bus_holes_cache[bot_bus] = [] as Array[String]
		for i in range(STRIP_BOT_ROWS.size()):
			var hid := "col_%s_%s" % [col_str, STRIP_BOT_ROWS[i]]
			_hole_pos_cache[hid] = Vector2(x, STRIP_BOT_Y[i])
			_all_holes_cache.append(hid)
			_bus_holes_cache[bot_bus].append(hid)


static func get_all_hole_ids() -> Array[String]:
	_ensure_cache()
	return _all_holes_cache


static func get_all_bus_ids() -> Array:
	_ensure_cache()
	return _bus_holes_cache.keys()


static func has_hole(hole_id: String) -> bool:
	_ensure_cache()
	return _hole_pos_cache.has(hole_id)


static func get_hole_pos(hole_id: String) -> Vector2:
	_ensure_cache()
	return _hole_pos_cache.get(hole_id, Vector2.ZERO)


static func get_bus_id(hole_id: String) -> String:
	if hole_id.begins_with("rail_"):
		var parts := hole_id.split("_")
		if parts.size() >= 3:
			return "%s_%s_%s" % [parts[0], parts[1], parts[2]]
	elif hole_id.begins_with("col_"):
		var parts := hole_id.split("_")
		if parts.size() == 3:
			var row: String = parts[2]
			var half := "top" if row in STRIP_TOP_ROWS else "bot"
			return "col_%s_%s" % [parts[1], half]
	return ""


static func get_holes_in_bus(bus_id: String) -> Array[String]:
	_ensure_cache()
	if _bus_holes_cache.has(bus_id):
		return _bus_holes_cache[bus_id]
	return []


static func parse_hole(hole_id: String) -> Dictionary:
	if hole_id.begins_with("rail_"):
		var parts := hole_id.split("_")
		if parts.size() == 4:
			return {
				"kind": "rail",
				"half": parts[1],
				"polarity": parts[2],
				"col": int(parts[3]),
				"bus_id": "%s_%s_%s" % [parts[0], parts[1], parts[2]],
			}
	elif hole_id.begins_with("col_"):
		var parts := hole_id.split("_")
		if parts.size() == 3:
			var row: String = parts[2]
			var half := "top" if row in STRIP_TOP_ROWS else "bot"
			return {
				"kind": "strip",
				"col": int(parts[1]),
				"row": row,
				"half": half,
				"bus_id": "col_%s_%s" % [parts[1], half],
			}
	return {}


static func make_strip_hole(col: int, row: String) -> String:
	var c: int = clampi(col, 1, NUM_COLS)
	return "col_%02d_%s" % [c, row]


static func make_rail_hole(rail_bus: String, col: int) -> String:
	var c: int = clampi(col, 1, NUM_COLS)
	return "%s_%02d" % [rail_bus, c]


static func find_nearest_hole(local_pos: Vector2, max_dist: float = 13.0) -> String:
	_ensure_cache()
	var best_id := ""
	var best_d2 := max_dist * max_dist
	for hid in _all_holes_cache:
		var pos: Vector2 = _hole_pos_cache[hid]
		var d2: float = pos.distance_squared_to(local_pos)
		if d2 <= best_d2:
			best_d2 = d2
			best_id = hid
	return best_id


static func get_bus_rect(bus_id: String) -> Rect2:
	var holes := get_holes_in_bus(bus_id)
	if holes.is_empty():
		return Rect2()
	var p0 := get_hole_pos(holes[0])
	var p1 := get_hole_pos(holes[holes.size() - 1])
	var min_x := minf(p0.x, p1.x) - 8.0
	var min_y := minf(p0.y, p1.y) - 8.0
	var max_x := maxf(p0.x, p1.x) + 8.0
	var max_y := maxf(p0.y, p1.y) + 8.0
	return Rect2(min_x, min_y, max_x - min_x, max_y - min_y)


static func format_hole_label(hole_id: String) -> String:
	var info := parse_hole(hole_id)
	if info.is_empty():
		return hole_id
	if info["kind"] == "rail":
		var side := "Sup." if info["half"] == "top" else "Inf."
		var sign_txt := "+ (VCC)" if info["polarity"] == "pos" else "- (GND)"
		return "Riel %s %s Col %d" % [side, sign_txt, info["col"]]
	return "Col %d, Fila %s" % [info["col"], info["row"]]


static func compute_manhattan_path(from_pos: Vector2, to_pos: Vector2, elbow_mode: int = 0, lane_offset: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(from_pos)
	var dx := absf(to_pos.x - from_pos.x)
	var dy := absf(to_pos.y - from_pos.y)
	if dx < 1.0 or dy < 1.0:
		if absf(lane_offset) > 0.5:
			if dy < 1.0:
				# Detour cleanly above or below horizontal line so wire doesn't cover row holes
				var mid_y := from_pos.y + lane_offset
				pts.append(Vector2(from_pos.x, mid_y))
				pts.append(Vector2(to_pos.x, mid_y))
			else:
				var mid_x := from_pos.x + lane_offset
				pts.append(Vector2(mid_x, from_pos.y))
				pts.append(Vector2(mid_x, to_pos.y))
		pts.append(to_pos)
		return pts

	if elbow_mode == 0:
		# Horizontal then vertical (with optional small vertical offset before running horizontal)
		if absf(lane_offset) > 0.5:
			var y_lane := from_pos.y + lane_offset
			pts.append(Vector2(from_pos.x, y_lane))
			pts.append(Vector2(to_pos.x, y_lane))
		else:
			pts.append(Vector2(to_pos.x, from_pos.y))
	elif elbow_mode == 1:
		# Vertical then horizontal
		if absf(lane_offset) > 0.5:
			var x_lane := from_pos.x + lane_offset
			pts.append(Vector2(x_lane, from_pos.y))
			pts.append(Vector2(x_lane, to_pos.y))
		else:
			pts.append(Vector2(from_pos.x, to_pos.y))
	else:
		# Clean Z-shape midpoint routing
		var mid_y := (from_pos.y + to_pos.y) * 0.5 + lane_offset
		pts.append(Vector2(from_pos.x, mid_y))
		pts.append(Vector2(to_pos.x, mid_y))

	pts.append(to_pos)
	return pts
