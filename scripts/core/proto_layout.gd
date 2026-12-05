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
const ALL_STRIP_ROWS: Array[String] = ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"]
const H_CHANNELS: Array[float] = [18.0, 44.0, 74.0, 104.0, 128.0, 152.0, 176.0, 208.0, 240.0, 264.0, 288.0, 312.0, 342.0, 372.0, 398.0]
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


static func _pick_adjacent_h_channel(y_from: float, y_to: float) -> float:
	if absf(y_from - y_to) < 1.0:
		# Same row: pick nearest channel away from center (up on top half, down on bottom half)
		var best := H_CHANNELS[0]
		var best_dist := INF
		var toward := -1.0 if y_from < 208.0 else 1.0
		for ch in H_CHANNELS:
			var d := (ch - y_from) * toward
			if d > 2.0 and d < best_dist:
				best_dist = d
				best = ch
		if best_dist == INF:
			for ch in H_CHANNELS:
				var d := absf(ch - y_from)
				if d > 2.0 and d < best_dist:
					best_dist = d
					best = ch
		return best

	var dir := signf(y_to - y_from)
	var best := H_CHANNELS[0]
	var best_dist := INF
	for ch in H_CHANNELS:
		var d := (ch - y_from) * dir
		if d > 2.0 and d < best_dist:
			best_dist = d
			best = ch
	return best if best_dist < INF else (y_from + dir * 12.0)


static func _pick_opposite_h_channel(y_from: float, primary_ch: float) -> float:
	var primary_dir := signf(primary_ch - y_from)
	if absf(primary_dir) < 0.5:
		return primary_ch
	var best := primary_ch
	var best_dist := INF
	for ch in H_CHANNELS:
		var d := (ch - y_from) * (-primary_dir)
		if d > 2.0 and d < best_dist:
			best_dist = d
			best = ch
	return best


static func _has_hole_y_between(y1: float, y2: float) -> bool:
	var lo := minf(y1, y2) + 2.0
	var hi := maxf(y1, y2) - 2.0
	var all_y := [RAIL_TOP_POS_Y, RAIL_TOP_NEG_Y] + STRIP_TOP_Y + STRIP_BOT_Y + [RAIL_BOT_POS_Y, RAIL_BOT_NEG_Y]
	for hy in all_y:
		if float(hy) > lo and float(hy) < hi:
			return true
	return false


static func append_polyline_segments(pts: PackedVector2Array, occupied_segments: Array) -> void:
	for i in range(pts.size() - 1):
		if pts[i].distance_squared_to(pts[i + 1]) > 0.25:
			occupied_segments.append({"a": pts[i], "b": pts[i + 1]})


static func _score_proto_candidate(pts: PackedVector2Array, occupied_segments: Array) -> float:
	var score := 0.0
	for i in range(pts.size() - 1):
		var a1 := pts[i]
		var b1 := pts[i + 1]
		if a1.distance_squared_to(b1) <= 0.25:
			continue
		var h1 := absf(a1.y - b1.y) < 0.5
		var v1 := absf(a1.x - b1.x) < 0.5
		if not h1 and not v1:
			continue
		var x1_min := minf(a1.x, b1.x)
		var x1_max := maxf(a1.x, b1.x)
		var y1_min := minf(a1.y, b1.y)
		var y1_max := maxf(a1.y, b1.y)

		for seg in occupied_segments:
			var a2: Vector2 = seg["a"]
			var b2: Vector2 = seg["b"]
			var h2 := absf(a2.y - b2.y) < 0.5
			var v2 := absf(a2.x - b2.x) < 0.5
			var x2_min := minf(a2.x, b2.x)
			var x2_max := maxf(a2.x, b2.x)
			var y2_min := minf(a2.y, b2.y)
			var y2_max := maxf(a2.y, b2.y)

			if h1 and h2:
				if absf(a1.y - a2.y) < 4.8:
					var overlap := minf(x1_max, x2_max) - maxf(x1_min, x2_min)
					if overlap > 1.5:
						score += 1000.0 + overlap * 0.1
			elif v1 and v2:
				if absf(a1.x - a2.x) < 4.8:
					var overlap := minf(y1_max, y2_max) - maxf(y1_min, y2_min)
					if overlap > 1.5:
						score += 1000.0 + overlap * 0.1
			elif h1 and v2:
				if a2.x > x1_min + 2.0 and a2.x < x1_max - 2.0 and a1.y > y2_min + 2.0 and a1.y < y2_max - 2.0:
					score += 10.0
			elif v1 and h2:
				if a1.x > x2_min + 2.0 and a1.x < x2_max - 2.0 and a2.y > y1_min + 2.0 and a2.y < y1_max - 2.0:
					score += 10.0
	return score


static func _pick_best_candidate(candidates: Array, occupied_segments: Array) -> PackedVector2Array:
	if candidates.is_empty():
		return PackedVector2Array()
	if occupied_segments.is_empty():
		return candidates[0]["pts"]
	var best_pts: PackedVector2Array = candidates[0]["pts"]
	var best_score := INF
	for cand in candidates:
		var pts: PackedVector2Array = cand["pts"]
		var bias: float = float(cand.get("bias", 0.0))
		var s := _score_proto_candidate(pts, occupied_segments) + bias
		if s < best_score:
			best_score = s
			best_pts = pts
			if best_score <= 0.01:
				break
	return best_pts


static func compute_smart_proto_path(from_hole: String, to_hole: String, wire_idx: int = 0, elbow_mode: int = 0, occupied_segments: Array = []) -> PackedVector2Array:
	var p1 := get_hole_pos(from_hole)
	var p2 := get_hole_pos(to_hole)
	var default_jitter := float((wire_idx % 3) - 1) * 2.5 if occupied_segments.is_empty() else 0.0
	var lane_offsets: Array[float] = [0.0, -5.0, 5.0]
	if occupied_segments.is_empty():
		lane_offsets = [default_jitter]

	# Same column
	if absf(p1.x - p2.x) < 1.0:
		if not _has_hole_y_between(p1.y, p2.y):
			return PackedVector2Array([p1, p2])
		var default_side := -12.0 if p1.x < BOARD_WIDTH * 0.5 else 12.0
		var side := default_side if elbow_mode % 2 == 0 else -default_side
		var candidates: Array = []
		for i in range(lane_offsets.size()):
			var ch_x := p1.x + side + lane_offsets[i]
			candidates.append({"pts": PackedVector2Array([p1, Vector2(ch_x, p1.y), Vector2(ch_x, p2.y), p2]), "bias": float(i) * 0.2})
		if not occupied_segments.is_empty():
			for i in range(lane_offsets.size()):
				var ch_x := p1.x - side + lane_offsets[i]
				candidates.append({"pts": PackedVector2Array([p1, Vector2(ch_x, p1.y), Vector2(ch_x, p2.y), p2]), "bias": 2.0 + float(i) * 0.2})
			for off in [-2.5, 2.5]:
				var ch_x: float = p1.x + side + float(off)
				candidates.append({"pts": PackedVector2Array([p1, Vector2(ch_x, p1.y), Vector2(ch_x, p2.y), p2]), "bias": 5.0})
		return _pick_best_candidate(candidates, occupied_segments)

	# Same row
	if absf(p1.y - p2.y) < 1.0:
		if absf(p1.x - p2.x) <= HOLE_SPACING + 1.0:
			return PackedVector2Array([p1, p2])
		var ch_primary := _pick_adjacent_h_channel(p1.y, p2.y)
		var ch_opposite := _pick_opposite_h_channel(p1.y, ch_primary)
		if elbow_mode % 2 == 1 and absf(ch_opposite - ch_primary) > 1.0:
			var tmp := ch_primary
			ch_primary = ch_opposite
			ch_opposite = tmp
		var candidates: Array = []
		for i in range(lane_offsets.size()):
			var ch_y := ch_primary + lane_offsets[i]
			candidates.append({"pts": PackedVector2Array([p1, Vector2(p1.x, ch_y), Vector2(p2.x, ch_y), p2]), "bias": float(i) * 0.2})
		if not occupied_segments.is_empty():
			if absf(ch_opposite - ch_primary) > 1.0:
				for i in range(lane_offsets.size()):
					var ch_y := ch_opposite + lane_offsets[i]
					candidates.append({"pts": PackedVector2Array([p1, Vector2(p1.x, ch_y), Vector2(p2.x, ch_y), p2]), "bias": 2.0 + float(i) * 0.2})
			for off in [-2.5, 2.5]:
				var ch_y: float = ch_primary + float(off)
				candidates.append({"pts": PackedVector2Array([p1, Vector2(p1.x, ch_y), Vector2(p2.x, ch_y), p2]), "bias": 5.0})
		return _pick_best_candidate(candidates, occupied_segments)

	# Different X and Y: check if 2-bend channel path is completely hole-free
	var ch_y1 := _pick_adjacent_h_channel(p1.y, p2.y)
	var ch_y2 := _pick_adjacent_h_channel(p2.y, p1.y)
	var dir_x := signf(p2.x - p1.x)
	var ch_x1 := p1.x + dir_x * 12.0
	var ch_x2 := p2.x - dir_x * 12.0
	var candidates: Array = []

	if not _has_hole_y_between(ch_y1, p2.y) and elbow_mode != 1:
		for i in range(lane_offsets.size()):
			var cy := ch_y1 + lane_offsets[i]
			candidates.append({"pts": PackedVector2Array([p1, Vector2(p1.x, cy), Vector2(p2.x, cy), p2]), "bias": float(i) * 0.2})
		if occupied_segments.is_empty():
			return candidates[0]["pts"]

	if absf(p2.x - p1.x) <= HOLE_SPACING + 1.0:
		var mid_x := (p1.x + p2.x) * 0.5
		for i in range(lane_offsets.size()):
			var cx := mid_x + lane_offsets[i]
			candidates.append({"pts": PackedVector2Array([p1, Vector2(cx, p1.y), Vector2(cx, p2.y), p2]), "bias": 0.5 + float(i) * 0.2})
		if occupied_segments.is_empty():
			return candidates[0]["pts"]

	# 3-bend channel paths: try primary orientation first, then alternate orientation if colliding
	var offset_pairs: Array = [[0.0, 0.0]] if occupied_segments.is_empty() else [
		[0.0, 0.0], [-5.0, -5.0], [5.0, 5.0], [-5.0, 5.0], [5.0, -5.0],
		[-5.0, 0.0], [5.0, 0.0], [0.0, -5.0], [0.0, 5.0]
	]
	var mode_order: Array[int] = [0, 1]
	if elbow_mode == 1:
		mode_order = [1, 0]
	for m_idx in range(mode_order.size()):
		var mode: int = mode_order[m_idx]
		var base_bias := float(m_idx) * 2.0
		for p_idx in range(offset_pairs.size()):
			var ox: float = offset_pairs[p_idx][0] + default_jitter
			var oy: float = offset_pairs[p_idx][1] + default_jitter
			var pts: PackedVector2Array
			if mode == 1:
				var cx := ch_x1 + ox
				var cy := ch_y2 + oy
				pts = PackedVector2Array([p1, Vector2(cx, p1.y), Vector2(cx, cy), Vector2(p2.x, cy), p2])
			else:
				var cy := ch_y1 + oy
				var cx := ch_x2 + ox
				pts = PackedVector2Array([p1, Vector2(p1.x, cy), Vector2(cx, cy), Vector2(cx, p2.y), p2])
			candidates.append({"pts": pts, "bias": base_bias + float(p_idx) * 0.15})
		if occupied_segments.is_empty():
			break

	return _pick_best_candidate(candidates, occupied_segments)
