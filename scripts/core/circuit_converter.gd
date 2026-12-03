class_name CircuitConverter
extends RefCounted

const JUMPER_PALETTE := [
	Color(0.22, 0.71, 1.0, 1.0),  # Azul Fiechan
	Color(0.92, 0.56, 0.14, 1.0), # Naranja
	Color(0.20, 0.72, 0.42, 1.0), # Verde
	Color(0.62, 0.36, 0.88, 1.0), # Violeta
	Color(0.85, 0.72, 0.16, 1.0), # Amarillo
]


static func _is_row_span_free(occupied_span_cells: Dictionary, row_name: String, c_start: int, c_end: int) -> bool:
	var lo := mini(c_start, c_end)
	var hi := maxi(c_start, c_end)
	for c in range(lo, hi + 1):
		if occupied_span_cells.has("%s_%d" % [row_name, c]):
			return false
	return true


static func _mark_row_span(occupied_span_cells: Dictionary, row_name: String, c_start: int, c_end: int) -> void:
	var lo := mini(c_start, c_end)
	var hi := maxi(c_start, c_end)
	for c in range(lo, hi + 1):
		occupied_span_cells["%s_%d" % [row_name, c]] = true


## Finds an aligned pair of holes on columns c1 and c2 without body overlap.
## Reserves row A (top) and row F (bottom) for jumpers unless fallback is needed.
static func _try_place_aligned_pair(
	c1: int,
	c2: int,
	occupied_holes: Dictionary,
	occupied_span_cells: Dictionary,
	allow_jumper_rows: bool = false
) -> Dictionary:
	var top_rows: Array[String] = ["C", "B", "D", "E"]
	var bot_rows: Array[String] = ["G", "H", "I", "F"]
	if allow_jumper_rows:
		top_rows.append("A")
		bot_rows.append("J")

	for row_pref in top_rows:
		var cand1 := ProtoLayout.make_strip_hole(c1, row_pref)
		var cand2 := ProtoLayout.make_strip_hole(c2, row_pref)
		if not occupied_holes.has(cand1) and not occupied_holes.has(cand2) and _is_row_span_free(occupied_span_cells, row_pref, c1, c2):
			occupied_holes[cand1] = true
			occupied_holes[cand2] = true
			_mark_row_span(occupied_span_cells, row_pref, c1, c2)
			return {"h1": cand1, "h2": cand2, "section": "top"}

	for row_pref in bot_rows:
		var cand1 := ProtoLayout.make_strip_hole(c1, row_pref)
		var cand2 := ProtoLayout.make_strip_hole(c2, row_pref)
		if not occupied_holes.has(cand1) and not occupied_holes.has(cand2) and _is_row_span_free(occupied_span_cells, row_pref, c1, c2):
			occupied_holes[cand1] = true
			occupied_holes[cand2] = true
			_mark_row_span(occupied_span_cells, row_pref, c1, c2)
			return {"h1": cand1, "h2": cand2, "section": "bot"}

	return {}


static func _count_free_holes_in_bus(bus_id: String, occupied_holes: Dictionary) -> int:
	var count := 0
	for h in ProtoLayout.get_holes_in_bus(bus_id):
		if not occupied_holes.has(h):
			count += 1
	return count


static func schematic_to_proto(circuit: CircuitData) -> void:
	# Always rebuild nets from schematic first so floating / deleted connections are current
	circuit.rebuild_nets_from_schematic()

	circuit.proto_wires.clear()
	for cid in circuit.components:
		circuit.components[cid]["meta"]["proto_pins"] = {}
		circuit.components[cid]["meta"].erase("proto_bench_pos")

	var occupied_holes: Dictionary = {} # hole_id -> true
	var occupied_cols_top: Dictionary = {} # col -> true
	var occupied_span_cells: Dictionary = {} # "row_col" -> true (prevents body overlap along a row)
	var net_buses: Dictionary = {} # net_id -> Array[String] of strip buses

	var take_hole := func(bus_id: String, preferred_rows: Array = []) -> String:
		var holes := ProtoLayout.get_holes_in_bus(bus_id)
		for row_name in preferred_rows:
			for h in holes:
				if h.ends_with("_" + row_name) and not occupied_holes.has(h):
					occupied_holes[h] = true
					return h
		for h in holes:
			if not occupied_holes.has(h):
				occupied_holes[h] = true
				return h
		return ""

	var record_net_bus := func(net_id: String, bus_id: String) -> void:
		if net_id.is_empty() or bus_id.is_empty():
			return
		if not net_buses.has(net_id):
			net_buses[net_id] = []
		if not (bus_id in net_buses[net_id]):
			net_buses[net_id].append(bus_id)

	var sorted_cids := circuit.components.keys()
	sorted_cids.sort()

	var bench_cids: Array[String] = []

	# 1. Map batteries onto the top power rails (+ and -)
	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] == "battery":
			var h_pos: String = take_hole.call("rail_top_pos")
			var h_neg: String = take_hole.call("rail_top_neg")
			comp["meta"]["proto_pins"] = {"pos": h_pos, "neg": h_neg}

	# 2. Anchor 7-segment displays (and multi-pin DIP ICs) straddling the central trench (rows E & F)
	var ic_col_cursor := 10
	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] == "seven_seg":
			if circuit.is_component_floating(cid):
				bench_cids.append(cid)
				continue
			if ic_col_cursor + 4 > 28:
				ic_col_cursor = 4
			var top_order := ["g", "f", "com_top", "a", "b"]
			var bot_order := ["e", "d", "com_bot", "c", "dp"]
			var pp: Dictionary = {}
			for idx in range(5):
				var c := ic_col_cursor + idx
				occupied_cols_top[c] = true
				var ht := ProtoLayout.make_strip_hole(c, "E")
				var hb := ProtoLayout.make_strip_hole(c, "F")
				occupied_holes[ht] = true
				occupied_holes[hb] = true
				_mark_row_span(occupied_span_cells, "E", c, c)
				_mark_row_span(occupied_span_cells, "F", c, c)
				var p_top: String = top_order[idx]
				var p_bot: String = bot_order[idx]
				pp[p_top] = ht
				pp[p_bot] = hb
				record_net_bus.call(circuit.get_pin_net(cid, p_top), ProtoLayout.get_bus_id(ht))
				record_net_bus.call(circuit.get_pin_net(cid, p_bot), ProtoLayout.get_bus_id(hb))
			comp["meta"]["proto_pins"] = pp
			ic_col_cursor += 8

	# 3. Order 2-pin components topologically from VCC outward so sequential stages go left-to-right
	var two_pin_cids := _order_components_bfs(circuit)
	var col_cursor := 3

	var find_free_col := func(min_col: int) -> int:
		var c := maxi(min_col, 2)
		while c <= ProtoLayout.NUM_COLS - 1 and occupied_cols_top.has(c):
			c += 1
		if c > ProtoLayout.NUM_COLS:
			c = ProtoLayout.NUM_COLS
		return c

	var choose_pair_cols := func(na: String, nb: String) -> Array:
		var col_a := -1
		var col_b := -1
		if not na.is_empty() and na != "VCC" and na != "GND" and net_buses.has(na):
			for b in net_buses[na]:
				if b.begins_with("col_") and b.ends_with("_top"):
					if _count_free_holes_in_bus(b, occupied_holes) >= 2:
						col_a = int(b.split("_")[1])
						break
		if not nb.is_empty() and nb != "VCC" and nb != "GND" and net_buses.has(nb):
			for b in net_buses[nb]:
				if b.begins_with("col_") and b.ends_with("_top"):
					var candidate := int(b.split("_")[1])
					if candidate != col_a and _count_free_holes_in_bus(b, occupied_holes) >= 2:
						col_b = candidate
						break

		if col_a == -1 and col_b == -1:
			col_a = find_free_col.call(col_cursor)
			col_b = find_free_col.call(col_a + 4)
			if col_b == col_a:
				col_b = clampi(col_a + 3, 2, ProtoLayout.NUM_COLS)
			col_cursor = maxi(col_cursor, col_b + 1)
		elif col_a != -1 and col_b == -1:
			col_b = find_free_col.call(maxi(col_cursor, col_a + 4))
			if col_b == col_a or occupied_cols_top.has(col_b):
				col_b = find_free_col.call(col_a + 3)
			if col_b == col_a:
				col_b = clampi(col_a + 3, 2, ProtoLayout.NUM_COLS)
			col_cursor = maxi(col_cursor, col_b + 1)
		elif col_a == -1 and col_b != -1:
			col_a = find_free_col.call(maxi(2, col_b - 4))
			if col_a == col_b or occupied_cols_top.has(col_a):
				col_a = find_free_col.call(maxi(col_cursor, col_b + 3))
			if col_a == col_b:
				col_a = clampi(col_b - 3 if col_b > 4 else col_b + 3, 2, ProtoLayout.NUM_COLS)
			col_cursor = maxi(col_cursor, maxi(col_a, col_b) + 1)
		return [col_a, col_b]

	# Place connected 2-pin components on the board; floating ones go to the external workbench!
	var pair_cols_cache: Dictionary = {} # sorted "nA|nB" -> {nA: colA, nB: colB}
	for cid in two_pin_cids:
		if circuit.is_component_floating(cid):
			bench_cids.append(cid)
			continue

		var comp: Dictionary = circuit.components[cid]
		var p_names: Array = comp["pins"]
		var p1: String = p_names[0]
		var p2: String = p_names[1]
		var n1 := circuit.get_pin_net(cid, p1)
		var n2 := circuit.get_pin_net(cid, p2)

		var c1 := -1
		var c2 := -1
		var pair_key := ""
		var placed := {}

		# Share the exact same two columns for any parallel group (including across VCC/GND)
		# so parallel components stack cleanly in rows B..E (and G..J if >4) with minimal jumpers.
		if not n1.is_empty() and not n2.is_empty() and n1 != n2:
			pair_key = "%s|%s" % [n1, n2] if n1 <= n2 else "%s|%s" % [n2, n1]
			if pair_cols_cache.has(pair_key):
				var cached: Dictionary = pair_cols_cache[pair_key]
				var cand_c1 := int(cached[n1])
				var cand_c2 := int(cached[n2])
				placed = _try_place_aligned_pair(cand_c1, cand_c2, occupied_holes, occupied_span_cells, false)
				if not placed.is_empty():
					c1 = cand_c1
					c2 = cand_c2

		if placed.is_empty():
			var cols: Array = choose_pair_cols.call(n1, n2)
			c1 = int(cols[0])
			c2 = int(cols[1])
			placed = _try_place_aligned_pair(c1, c2, occupied_holes, occupied_span_cells, false)
			if placed.is_empty():
				placed = _try_place_aligned_pair(c1, c2, occupied_holes, occupied_span_cells, true)
			if not pair_key.is_empty():
				pair_cols_cache[pair_key] = {n1: c1, n2: c2}

		occupied_cols_top[c1] = true
		occupied_cols_top[c2] = true

		var h1 := str(placed.get("h1", ""))
		var h2 := str(placed.get("h2", ""))
		var chosen_section := str(placed.get("section", "top"))
		var bus1 := "col_%02d_%s" % [c1, chosen_section]
		var bus2 := "col_%02d_%s" % [c2, chosen_section]
		if h1.is_empty():
			h1 = take_hole.call(bus1, ["C", "B", "D", "E", "A"])
			h2 = take_hole.call(bus2, ["C", "B", "D", "E", "A"])

		comp["meta"]["proto_pins"] = {p1: h1, p2: h2}
		record_net_bus.call(n1, bus1)
		record_net_bus.call(n2, bus2)

	# 3b. Place any floating / disconnected components outside the protoboard in the workbench area!
	for idx in range(bench_cids.size()):
		var cid: String = bench_cids[idx]
		var comp: Dictionary = circuit.components[cid]
		comp["meta"]["proto_pins"] = {}
		# Arrange neatly in the bench tray below the protoboard (or left tray)
		var col_idx := idx % 5
		var row_idx := idx / 5
		var bx := 90.0 + float(col_idx) * 140.0
		var by := 442.0 + float(row_idx) * 38.0
		comp["meta"]["proto_bench_pos"] = Vector2(bx, by)

	# 4. Route clean orthogonal 90-degree jumpers for power rails and multi-bus nets
	var net_keys := net_buses.keys()
	net_keys.sort()
	var color_idx := 0
	var rail_lane := 0
	for nid in net_keys:
		var buses: Array = net_buses[nid]
		if nid == "VCC" or nid == "GND":
			var rail_bus := "rail_top_pos" if nid == "VCC" else "rail_top_neg"
			var wire_col := CircuitData.COLOR_VCC if nid == "VCC" else CircuitData.COLOR_GND
			for b in buses:
				var pref_rows := ["J", "I", "H", "G", "F"] if b.ends_with("_bot") else ["A", "B", "D", "E", "C"]
				var src_h: String = take_hole.call(b, pref_rows)
				if src_h.is_empty():
					continue
				var info := ProtoLayout.parse_hole(src_h)
				var rail_col: int = info.get("col", 2)
				if b.ends_with("_bot"):
					var bot_rail := "rail_bot_pos" if nid == "VCC" else "rail_bot_neg"
					var dst_bot := ProtoLayout.make_rail_hole(bot_rail, rail_col)
					if occupied_holes.has(dst_bot):
						dst_bot = take_hole.call(bot_rail)
					else:
						occupied_holes[dst_bot] = true
					if not dst_bot.is_empty():
						circuit.add_proto_wire(src_h, dst_bot, wire_col, 0)
					# Bridge top rail to bottom rail once on col 1 or col 30
					var bridge_top := ProtoLayout.make_rail_hole(rail_bus, 30)
					var bridge_bot := ProtoLayout.make_rail_hole(bot_rail, 30)
					if not occupied_holes.has(bridge_top) and not occupied_holes.has(bridge_bot):
						occupied_holes[bridge_top] = true
						occupied_holes[bridge_bot] = true
						circuit.add_proto_wire(bridge_top, bridge_bot, wire_col, 0)
				else:
					var dst_h := ProtoLayout.make_rail_hole(rail_bus, rail_col)
					if occupied_holes.has(dst_h):
						dst_h = take_hole.call(rail_bus)
					else:
						occupied_holes[dst_h] = true
					if not dst_h.is_empty():
						circuit.add_proto_wire(src_h, dst_h, wire_col, 0)
			rail_lane += 1
		elif buses.size() > 1:
			var w_color: Color = JUMPER_PALETTE[color_idx % JUMPER_PALETTE.size()]
			color_idx += 1
			for idx in range(buses.size() - 1):
				var b1: String = buses[idx]
				var b2: String = buses[idx + 1]
				var h1: String = take_hole.call(b1, ["A", "D", "B", "E", "F", "J", "I", "H", "G"])
				var h2: String = take_hole.call(b2, ["A", "D", "B", "E", "F", "J", "I", "H", "G"])
				if not h1.is_empty() and not h2.is_empty():
					circuit.add_proto_wire(h1, h2, w_color, 2 if (idx % 2 == 0) else 0)

	circuit.rebuild_nets_from_proto()


static func _order_components_bfs(circuit: CircuitData) -> Array[String]:
	var remaining: Dictionary = {}
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] != "battery" and comp["pins"].size() == 2:
			remaining[cid] = true

	var ordered: Array[String] = []
	var visited_nets: Dictionary = {"VCC": true}
	var queue: Array[String] = ["VCC"]

	while not queue.is_empty():
		var nid: String = queue.pop_front()
		for r in circuit.nets.get(nid, []):
			var cid: String = r["comp_id"]
			if remaining.has(cid):
				remaining.erase(cid)
				ordered.append(cid)
				for p in circuit.components[cid]["pins"]:
					var other_n := circuit.get_pin_net(cid, p)
					if not other_n.is_empty() and other_n != "GND" and not visited_nets.has(other_n):
						visited_nets[other_n] = true
						queue.append(other_n)

	var leftovers := remaining.keys()
	leftovers.sort()
	for cid in leftovers:
		ordered.append(cid)
	return ordered


static func proto_to_schematic(circuit: CircuitData) -> void:
	circuit.rebuild_nets_from_proto()

	circuit.sch_wires.clear()
	circuit.sch_junctions.clear()

	# Standard layout constants: Battery left, VCC top (y=100), GND bottom (y=420), flow L -> R
	const BAT_X := 120.0
	const BAT_Y := 260.0
	const VCC_Y := 100.0
	const GND_Y := 420.0

	var sorted_cids := circuit.components.keys()
	sorted_cids.sort()

	var has_battery := false
	for cid in sorted_cids:
		if circuit.components[cid]["type"] == "battery":
			circuit.components[cid]["meta"]["sch_pos"] = Vector2(BAT_X, BAT_Y)
			circuit.components[cid]["meta"]["sch_rot"] = 0
			has_battery = true
			break

	# Partition remaining components into 7-seg, connected 2-pin, and floating/bench 2-pin components
	var seven_segs: Array[String] = []
	var all_two_pins := _order_components_bfs(circuit)
	var two_pins: Array[String] = []
	var floating_cids: Array[String] = []
	for cid in all_two_pins:
		if circuit.is_component_floating(cid):
			floating_cids.append(cid)
		else:
			two_pins.append(cid)
	for cid in sorted_cids:
		if circuit.components[cid]["type"] == "seven_seg":
			if circuit.is_component_floating(cid):
				floating_cids.append(cid)
			else:
				seven_segs.append(cid)

	# Group 2-pin components sharing identical unordered endpoint nets (parallel detection!)
	var pair_groups: Dictionary = {} # "minNet|maxNet" -> Array[String]
	var group_order: Array[String] = []
	for cid in two_pins:
		var comp: Dictionary = circuit.components[cid]
		var n1 := circuit.get_pin_net(cid, comp["pins"][0])
		var n2 := circuit.get_pin_net(cid, comp["pins"][1])
		var a := n1 if n1 <= n2 else n2
		var b := n2 if n1 <= n2 else n1
		var key := "%s|%s|%s" % [a, b, cid if (a.is_empty() or b.is_empty()) else "grp"]
		if not pair_groups.has(key):
			pair_groups[key] = []
			group_order.append(key)
		pair_groups[key].append(cid)

	# Assign clean positions flowing left-to-right from x=280
	var x_cursor := 280.0
	var net_depth := _compute_net_depths(circuit)

	# Sort groups by minimum net depth from VCC
	group_order.sort_custom(func(k1: String, k2: String) -> bool:
		var c1: String = pair_groups[k1][0]
		var c2: String = pair_groups[k2][0]
		var d1 := mini(net_depth.get(circuit.get_pin_net(c1, circuit.components[c1]["pins"][0]), 99),
			net_depth.get(circuit.get_pin_net(c1, circuit.components[c1]["pins"][1]), 99))
		var d2 := mini(net_depth.get(circuit.get_pin_net(c2, circuit.components[c2]["pins"][0]), 99),
			net_depth.get(circuit.get_pin_net(c2, circuit.components[c2]["pins"][1]), 99))
		if d1 != d2:
			return d1 < d2
		return c1 < c2
	)

	var max_parallel_count := 1
	for key in group_order:
		max_parallel_count = maxi(max_parallel_count, pair_groups[key].size())
	var gnd_y := GND_Y if max_parallel_count <= 4 else VCC_Y + float(max_parallel_count + 1) * 70.0
	var center_y := (VCC_Y + gnd_y) * 0.5

	var placed_2pin_count := 0
	for key in group_order:
		var grp: Array = pair_groups[key]
		if grp.size() > 1:
			# Parallel group: stack vertically horizontally-oriented at x_cursor, staying clear of VCC/GND rails
			var count := grp.size()
			var step_y := 100.0 if count <= 2 else (85.0 if count == 3 else 70.0)
			var start_y := center_y - float(count - 1) * (step_y * 0.5)
			for idx in range(count):
				var cid: String = grp[idx]
				var comp: Dictionary = circuit.components[cid]
				var p0: String = comp["pins"][0]
				var p1: String = comp["pins"][1]
				var d0: int = net_depth.get(circuit.get_pin_net(cid, p0), 50)
				var d1: int = net_depth.get(circuit.get_pin_net(cid, p1), 50)
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 60.0, start_y + float(idx) * step_y)
				comp["meta"]["sch_rot"] = 0 if d0 <= d1 else 180
			x_cursor += 200.0
		else:
			var cid: String = grp[0]
			var comp: Dictionary = circuit.components[cid]
			var p0: String = comp["pins"][0]
			var p1: String = comp["pins"][1]
			var n0 := circuit.get_pin_net(cid, p0)
			var n1 := circuit.get_pin_net(cid, p1)
			var d0: int = net_depth.get(n0, 50)
			var d1: int = net_depth.get(n1, 50)

			# If component connects directly to GND on one side (and not VCC on the other as single drop),
			# render it neatly vertical on the right side for classic textbook look!
			if (n1 == "GND" and n0 != "VCC") or (n0 == "GND" and n1 != "VCC"):
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 40.0, 260.0)
				comp["meta"]["sch_rot"] = 90 if n1 == "GND" else 270
				x_cursor += 150.0
			elif n0 == "VCC" and n1 == "GND" or n1 == "VCC" and n0 == "GND":
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 40.0, 260.0)
				comp["meta"]["sch_rot"] = 90 if n0 == "VCC" else 270
				x_cursor += 150.0
			else:
				var row_y := 160.0 if (placed_2pin_count % 2 == 0 or seven_segs.is_empty()) else 200.0 + float(placed_2pin_count) * 40.0
				if seven_segs.size() > 0:
					row_y = 160.0 + float(placed_2pin_count % 4) * 60.0
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 40.0, row_y)
				comp["meta"]["sch_rot"] = 0 if d0 <= d1 else 180
				x_cursor += 160.0
		placed_2pin_count += 1

	# Position 7-segment display cleanly on the right
	for idx in range(seven_segs.size()):
		var cid: String = seven_segs[idx]
		circuit.components[cid]["meta"]["sch_pos"] = Vector2(maxf(x_cursor + 80.0, 540.0) + float(idx) * 200.0, 260.0)
		circuit.components[cid]["meta"]["sch_rot"] = 0

	# Position floating / bench components neatly at the bottom of the schematic without colliding
	for idx in range(floating_cids.size()):
		var cid: String = floating_cids[idx]
		circuit.components[cid]["meta"]["sch_pos"] = Vector2(200.0 + float(idx) * 140.0, gnd_y + 60.0)
		circuit.components[cid]["meta"]["sch_rot"] = 0

	# Route clean orthogonal Manhattan schematic wires for every net!
	var max_x := maxf(x_cursor + 40.0, 620.0)
	if not seven_segs.is_empty():
		max_x = maxf(max_x, circuit.components[seven_segs[-1]]["meta"]["sch_pos"].x + 100.0)

	var net_keys := circuit.nets.keys()
	net_keys.sort()
	var lane_idx := 0
	for nid in net_keys:
		var refs: Array = circuit.nets[nid]
		if refs.size() < 2:
			continue
		var pts: Array[Vector2] = []
		for r in refs:
			pts.append(circuit.get_schematic_pin_pos(r["comp_id"], r["pin_id"]))

		if nid == "VCC":
			var trunk_x_min := BAT_X if has_battery else pts[0].x
			var trunk_x_max := trunk_x_min
			var max_y_by_x: Dictionary = {}
			for p in pts:
				trunk_x_min = minf(trunk_x_min, p.x)
				trunk_x_max = maxf(trunk_x_max, p.x)
				var xk := int(roundf(p.x))
				if not max_y_by_x.has(xk) or p.y > float(max_y_by_x[xk]["y"]):
					max_y_by_x[xk] = {"x": p.x, "y": p.y}
			circuit.add_sch_wire([Vector2(trunk_x_min, VCC_Y), Vector2(trunk_x_max, VCC_Y)], CircuitData.COLOR_VCC)
			for xk in max_y_by_x:
				var px := float(max_y_by_x[xk]["x"])
				var py := float(max_y_by_x[xk]["y"])
				if absf(py - VCC_Y) > 1.0:
					circuit.add_sch_wire([Vector2(px, VCC_Y), Vector2(px, py)], CircuitData.COLOR_VCC)
		elif nid == "GND":
			var trunk_x_min := BAT_X if has_battery else pts[0].x
			var trunk_x_max := trunk_x_min
			var min_y_by_x: Dictionary = {}
			for p in pts:
				trunk_x_min = minf(trunk_x_min, p.x)
				trunk_x_max = maxf(trunk_x_max, p.x)
				var xk := int(roundf(p.x))
				if not min_y_by_x.has(xk) or p.y < float(min_y_by_x[xk]["y"]):
					min_y_by_x[xk] = {"x": p.x, "y": p.y}
			circuit.add_sch_wire([Vector2(trunk_x_min, gnd_y), Vector2(trunk_x_max, gnd_y)], CircuitData.COLOR_GND)
			for xk in min_y_by_x:
				var px := float(min_y_by_x[xk]["x"])
				var py := float(min_y_by_x[xk]["y"])
				if absf(py - gnd_y) > 1.0:
					circuit.add_sch_wire([Vector2(px, gnd_y), Vector2(px, py)], CircuitData.COLOR_GND)
		else:
			var wcol: Color = CircuitData.COLOR_FIECHAN if lane_idx == 0 else JUMPER_PALETTE[lane_idx % JUMPER_PALETTE.size()]
			lane_idx += 1
			if pts.size() == 2:
				var p1 := pts[0]
				var p2 := pts[1]
				if absf(p1.x - p2.x) < 1.0 or absf(p1.y - p2.y) < 1.0:
					circuit.add_sch_wire([p1, p2], wcol)
				else:
					var mid_x := roundf((p1.x + p2.x) * 0.5 / 20.0) * 20.0
					circuit.add_sch_wire([p1, Vector2(mid_x, p1.y), Vector2(mid_x, p2.y), p2], wcol)
			else:
				# Multi-pin net: clean vertical spine bus at midpoint X
				var xs: Array[float] = []
				var min_y := 99999.0
				var max_y := -99999.0
				var sum_x := 0.0
				for p in pts:
					xs.append(p.x)
					sum_x += p.x
					min_y = minf(min_y, p.y)
					max_y = maxf(max_y, p.y)
				var spine_x := roundf((sum_x / float(pts.size())) / 20.0) * 20.0
				# Nudge spine_x off component centers so vertical spine runs cleanly between components
				spine_x = _nudge_clear_x(spine_x, circuit)
				circuit.add_sch_wire([Vector2(spine_x, min_y), Vector2(spine_x, max_y)], wcol)
				for p in pts:
					if absf(p.x - spine_x) > 1.0:
						circuit.add_sch_wire([p, Vector2(spine_x, p.y)], wcol)

	circuit.rebuild_nets_from_schematic()


static func _nudge_clear_x(target_x: float, circuit: CircuitData) -> float:
	var candidate := target_x
	for _attempt in range(6):
		var conflict := false
		for cid in circuit.components:
			var pos: Vector2 = circuit.components[cid]["meta"].get("sch_pos", Vector2.ZERO)
			if absf(pos.x - candidate) < 34.0:
				conflict = true
				break
		if not conflict:
			return candidate
		candidate += 20.0
	return target_x


static func _compute_net_depths(circuit: CircuitData) -> Dictionary:
	var depth: Dictionary = {}
	if not circuit.nets.has("VCC"):
		return depth
	depth["VCC"] = 0
	var q: Array[String] = ["VCC"]
	while not q.is_empty():
		var nid: String = q.pop_front()
		var d: int = int(depth[nid])
		for r in circuit.nets.get(nid, []):
			var cid: String = r["comp_id"]
			for p in circuit.components[cid]["pins"]:
				var onet := circuit.get_pin_net(cid, p)
				if not onet.is_empty() and onet != "GND" and not depth.has(onet):
					depth[onet] = d + 1
					q.append(onet)
	if circuit.nets.has("GND"):
		depth["GND"] = 99
	return depth


static func sync_schematic_to_proto(circuit: CircuitData) -> void:
	circuit.rebuild_nets_from_schematic()

	var occupied_holes: Dictionary = {}
	var occupied_cols_top: Dictionary = {}
	var occupied_span_cells: Dictionary = {}
	var existing_bench_positions: Array[Vector2] = []

	for w in circuit.proto_wires:
		var hf := str(w.get("from", ""))
		var ht := str(w.get("to", ""))
		if not hf.is_empty():
			occupied_holes[hf] = true
		if not ht.is_empty():
			occupied_holes[ht] = true

	var has_proto_placement := func(comp: Dictionary) -> bool:
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		for k in pp:
			if not str(pp[k]).is_empty():
				return true
		return false

	var existing_pair_cols: Dictionary = {} # sorted "nA|nB" -> {nA: colA, nB: colB}
	var existing_net_cols: Dictionary = {}  # non-power net_id -> Array[int]

	# 1. Preserve all existing protoboard placements and record their occupied holes/spans
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		if comp["meta"].has("proto_bench_pos"):
			existing_bench_positions.append(Vector2(comp["meta"]["proto_bench_pos"]))
		if has_proto_placement.call(comp):
			var pp: Dictionary = comp["meta"]["proto_pins"]
			var infos: Array[Dictionary] = []
			for pid in pp:
				var h := str(pp[pid])
				if h.is_empty():
					continue
				occupied_holes[h] = true
				var info := ProtoLayout.parse_hole(h)
				if info.get("kind", "") == "strip":
					var col := int(info.get("col", 0))
					var row := str(info.get("row", ""))
					if row in ["A", "B", "C", "D", "E"]:
						occupied_cols_top[col] = true
					occupied_span_cells["%s_%d" % [row, col]] = true
					infos.append(info)
					var nid := circuit.get_pin_net(cid, pid)
					if not nid.is_empty() and nid != "VCC" and nid != "GND":
						if not existing_net_cols.has(nid):
							existing_net_cols[nid] = []
						if not (col in existing_net_cols[nid]):
							existing_net_cols[nid].append(col)
			if infos.size() == 2 and infos[0].get("row", "") == infos[1].get("row", ""):
				_mark_row_span(occupied_span_cells, str(infos[0]["row"]), int(infos[0]["col"]), int(infos[1]["col"]))
			if comp["pins"].size() == 2:
				var p1: String = comp["pins"][0]
				var p2: String = comp["pins"][1]
				var i1 := ProtoLayout.parse_hole(str(pp.get(p1, "")))
				var i2 := ProtoLayout.parse_hole(str(pp.get(p2, "")))
				var n1 := circuit.get_pin_net(cid, p1)
				var n2 := circuit.get_pin_net(cid, p2)
				if i1.get("kind", "") == "strip" and i2.get("kind", "") == "strip" and not n1.is_empty() and not n2.is_empty() and n1 != n2:
					var pk := "%s|%s" % [n1, n2] if n1 <= n2 else "%s|%s" % [n2, n1]
					if not existing_pair_cols.has(pk):
						existing_pair_cols[pk] = {n1: int(i1["col"]), n2: int(i2["col"])}

	var take_hole := func(bus_id: String, preferred_rows: Array = []) -> String:
		var holes := ProtoLayout.get_holes_in_bus(bus_id)
		for row_name in preferred_rows:
			for h in holes:
				if h.ends_with("_" + row_name) and not occupied_holes.has(h):
					occupied_holes[h] = true
					return h
		for h in holes:
			if not occupied_holes.has(h):
				occupied_holes[h] = true
				return h
		return ""

	var find_free_col := func(min_col: int) -> int:
		var c := maxi(min_col, 2)
		while c <= ProtoLayout.NUM_COLS - 1 and occupied_cols_top.has(c):
			c += 1
		if c > ProtoLayout.NUM_COLS:
			c = 2
			while c <= ProtoLayout.NUM_COLS and occupied_cols_top.has(c):
				c += 1
		return clampi(c, 2, ProtoLayout.NUM_COLS)

	var next_free_bench_pos := func() -> Vector2:
		for idx in range(40):
			var col_idx := idx % 5
			var row_idx := idx / 5
			var cand := Vector2(90.0 + float(col_idx) * 140.0, 442.0 + float(row_idx) * 38.0)
			var taken := false
			for p in existing_bench_positions:
				if p.distance_to(cand) < 40.0:
					taken = true
					break
			if not taken:
				existing_bench_positions.append(cand)
				return cand
		return Vector2(90.0, 442.0)

	# 2. Place only components that do NOT yet have proto_pins
	var sorted_cids := circuit.components.keys()
	sorted_cids.sort()
	var newly_placed_cids: Dictionary = {}

	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		if has_proto_placement.call(comp):
			continue
		if circuit.is_component_floating(cid):
			if not comp["meta"].has("proto_bench_pos"):
				comp["meta"]["proto_bench_pos"] = next_free_bench_pos.call()
			continue

		comp["meta"].erase("proto_bench_pos")
		var ctype: String = comp["type"]
		if ctype == "battery":
			var h_pos: String = take_hole.call("rail_top_pos")
			var h_neg: String = take_hole.call("rail_top_neg")
			comp["meta"]["proto_pins"] = {"pos": h_pos, "neg": h_neg}
			newly_placed_cids[cid] = true
		elif ctype == "seven_seg":
			var ic_col := 10
			while ic_col + 4 <= ProtoLayout.NUM_COLS:
				var ok := true
				for k in range(5):
					if occupied_holes.has(ProtoLayout.make_strip_hole(ic_col + k, "E")) or occupied_holes.has(ProtoLayout.make_strip_hole(ic_col + k, "F")):
						ok = false
						break
				if ok:
					break
				ic_col += 1
			if ic_col + 4 > ProtoLayout.NUM_COLS:
				ic_col = 4
			var top_order := ["g", "f", "com_top", "a", "b"]
			var bot_order := ["e", "d", "com_bot", "c", "dp"]
			var pp: Dictionary = {}
			for idx in range(5):
				var c := ic_col + idx
				occupied_cols_top[c] = true
				var ht := ProtoLayout.make_strip_hole(c, "E")
				var hb := ProtoLayout.make_strip_hole(c, "F")
				occupied_holes[ht] = true
				occupied_holes[hb] = true
				_mark_row_span(occupied_span_cells, "E", c, c)
				_mark_row_span(occupied_span_cells, "F", c, c)
				pp[top_order[idx]] = ht
				pp[bot_order[idx]] = hb
			comp["meta"]["proto_pins"] = pp
			newly_placed_cids[cid] = true
		elif comp["pins"].size() == 2:
			var p1: String = comp["pins"][0]
			var p2: String = comp["pins"][1]
			var n1 := circuit.get_pin_net(cid, p1)
			var n2 := circuit.get_pin_net(cid, p2)
			var c1 := -1
			var c2 := -1
			var placed := {}
			var pk := ""
			if not n1.is_empty() and not n2.is_empty() and n1 != n2:
				pk = "%s|%s" % [n1, n2] if n1 <= n2 else "%s|%s" % [n2, n1]
				if existing_pair_cols.has(pk):
					var cached: Dictionary = existing_pair_cols[pk]
					var cand_c1 := int(cached[n1])
					var cand_c2 := int(cached[n2])
					placed = _try_place_aligned_pair(cand_c1, cand_c2, occupied_holes, occupied_span_cells, false)
					if not placed.is_empty():
						c1 = cand_c1
						c2 = cand_c2

			if placed.is_empty():
				if existing_net_cols.has(n1):
					for cand in existing_net_cols[n1]:
						if _count_free_holes_in_bus("col_%02d_top" % int(cand), occupied_holes) >= 2:
							c1 = int(cand)
							break
				if existing_net_cols.has(n2):
					for cand in existing_net_cols[n2]:
						if int(cand) != c1 and _count_free_holes_in_bus("col_%02d_top" % int(cand), occupied_holes) >= 2:
							c2 = int(cand)
							break
				if c1 == -1:
					c1 = find_free_col.call(3)
				if c2 == -1:
					c2 = find_free_col.call(c1 + 4)
					if c2 == c1:
						c2 = clampi(c1 + 3 if c1 + 3 <= ProtoLayout.NUM_COLS else c1 - 3, 2, ProtoLayout.NUM_COLS)
				placed = _try_place_aligned_pair(c1, c2, occupied_holes, occupied_span_cells, false)
				if placed.is_empty():
					placed = _try_place_aligned_pair(c1, c2, occupied_holes, occupied_span_cells, true)
				if not pk.is_empty():
					existing_pair_cols[pk] = {n1: c1, n2: c2}

			occupied_cols_top[c1] = true
			occupied_cols_top[c2] = true
			var h1 := str(placed.get("h1", ""))
			var h2 := str(placed.get("h2", ""))
			if h1.is_empty():
				h1 = take_hole.call("col_%02d_top" % c1, ["C", "B", "D", "E", "A"])
				h2 = take_hole.call("col_%02d_top" % c2, ["C", "B", "D", "E", "A"])
			comp["meta"]["proto_pins"] = {p1: h1, p2: h2}
			newly_placed_cids[cid] = true

	# 3. Only add missing proto_wires for newly placed/connected components so existing wires stay intact
	if not newly_placed_cids.is_empty():
		var uf_parent: Dictionary = {}
		var uf_find := func(x: String) -> String:
			var cur := x
			while uf_parent.has(cur) and uf_parent[cur] != cur:
				cur = uf_parent[cur]
			var root := cur
			cur = x
			while uf_parent.has(cur) and uf_parent[cur] != root:
				var nxt: String = uf_parent[cur]
				uf_parent[cur] = root
				cur = nxt
			return root

		var uf_union := func(a: String, b: String) -> void:
			if a.is_empty() or b.is_empty():
				return
			var ra: String = uf_find.call(a)
			var rb: String = uf_find.call(b)
			if ra != rb:
				uf_parent[rb] = ra

		for w in circuit.proto_wires:
			var b1 := ProtoLayout.get_bus_id(str(w.get("from", "")))
			var b2 := ProtoLayout.get_bus_id(str(w.get("to", "")))
			uf_union.call(b1, b2)

		var net_keys := circuit.nets.keys()
		net_keys.sort()
		var color_idx := 0
		for nid in net_keys:
			var refs: Array = circuit.nets[nid]
			var buses: Array[String] = []
			var has_new := false
			for r in refs:
				var cid: String = r["comp_id"]
				var pid: String = r["pin_id"]
				var h := str(circuit.components[cid]["meta"].get("proto_pins", {}).get(pid, ""))
				if h.is_empty():
					continue
				var b := ProtoLayout.get_bus_id(h)
				if b.is_empty():
					continue
				if newly_placed_cids.has(cid):
					has_new = true
				if not (b in buses):
					buses.append(b)
			if not has_new or buses.is_empty():
				continue

			if nid == "VCC" or nid == "GND":
				var rail_bus := "rail_top_pos" if nid == "VCC" else "rail_top_neg"
				var bot_rail := "rail_bot_pos" if nid == "VCC" else "rail_bot_neg"
				var wire_col := CircuitData.COLOR_VCC if nid == "VCC" else CircuitData.COLOR_GND
				for b in buses:
					if b == rail_bus or b == bot_rail:
						continue
					if uf_find.call(b) == uf_find.call(rail_bus) or uf_find.call(b) == uf_find.call(bot_rail):
						continue
					var pref_rows := ["J", "I", "H", "G", "F"] if b.ends_with("_bot") else ["A", "B", "D", "E", "C"]
					var src_h: String = take_hole.call(b, pref_rows)
					if src_h.is_empty():
						continue
					var info := ProtoLayout.parse_hole(src_h)
					var rail_col := int(info.get("col", 2))
					var target_rail := bot_rail if b.ends_with("_bot") else rail_bus
					var dst_h := ProtoLayout.make_rail_hole(target_rail, rail_col)
					if occupied_holes.has(dst_h):
						dst_h = take_hole.call(target_rail)
					else:
						occupied_holes[dst_h] = true
					if not dst_h.is_empty():
						circuit.add_proto_wire(src_h, dst_h, wire_col, 0)
						uf_union.call(b, target_rail)
			elif buses.size() > 1:
				var w_color: Color = JUMPER_PALETTE[color_idx % JUMPER_PALETTE.size()]
				color_idx += 1
				var anchor_b := buses[0]
				for idx in range(1, buses.size()):
					var b := buses[idx]
					if uf_find.call(b) == uf_find.call(anchor_b):
						continue
					var h1: String = take_hole.call(anchor_b, ["A", "D", "B", "E", "F", "J", "I", "H", "G"])
					var h2: String = take_hole.call(b, ["A", "D", "B", "E", "F", "J", "I", "H", "G"])
					if not h1.is_empty() and not h2.is_empty():
						circuit.add_proto_wire(h1, h2, w_color, 2 if (idx % 2 == 0) else 0)
						uf_union.call(anchor_b, b)


static func sync_proto_to_schematic(circuit: CircuitData) -> void:
	circuit.rebuild_nets_from_proto()

	# 1. Assign non-overlapping schematic positions ONLY to newly added protoboard components
	var occupied_positions: Array[Vector2] = []
	for cid in circuit.components:
		var meta: Dictionary = circuit.components[cid]["meta"]
		if not meta.get("_sch_auto_pos", false):
			occupied_positions.append(Vector2(meta.get("sch_pos", Vector2(300, 240))))

	var find_free_sch_pos := func(ctype: String) -> Vector2:
		if ctype == "battery":
			var bat_cand := Vector2(120.0, 260.0)
			var taken := false
			for p in occupied_positions:
				if p.distance_to(bat_cand) < 60.0:
					taken = true
					break
			if not taken:
				occupied_positions.append(bat_cand)
				return bat_cand
		for row in range(6):
			for col in range(8):
				var cand := Vector2(280.0 + float(col) * 140.0, 180.0 + float(row) * 100.0)
				var taken := false
				for p in occupied_positions:
					if absf(p.x - cand.x) < 100.0 and absf(p.y - cand.y) < 70.0:
						taken = true
						break
				if not taken:
					occupied_positions.append(cand)
					return cand
		var fallback := Vector2(300.0, 240.0 + float(occupied_positions.size()) * 40.0)
		occupied_positions.append(fallback)
		return fallback

	var sorted_cids := circuit.components.keys()
	sorted_cids.sort()
	for cid in sorted_cids:
		var meta: Dictionary = circuit.components[cid]["meta"]
		if meta.get("_sch_auto_pos", false):
			meta["sch_pos"] = find_free_sch_pos.call(circuit.components[cid]["type"])
			meta.erase("_sch_auto_pos")

	# 2. Build connectivity of existing schematic wires so we only add missing connections
	var clusters: Array[Vector2] = []
	var cluster_parent: Array[int] = []

	var get_cluster := func(pt: Vector2) -> int:
		for i in range(clusters.size()):
			if clusters[i].distance_to(pt) <= 4.0:
				return i
		var idx := clusters.size()
		clusters.append(pt)
		cluster_parent.append(idx)
		return idx

	var uf_find_idx := func(idx: int) -> int:
		var cur := idx
		while cluster_parent[cur] != cur:
			cur = cluster_parent[cur]
		var root := cur
		cur = idx
		while cluster_parent[cur] != root:
			var nxt := cluster_parent[cur]
			cluster_parent[cur] = root
			cur = nxt
		return root

	var uf_union_idx := func(a: int, b: int) -> void:
		var ra: int = uf_find_idx.call(a)
		var rb: int = uf_find_idx.call(b)
		if ra != rb:
			cluster_parent[rb] = ra

	for w in circuit.sch_wires:
		var pts: Array = w.get("points", [])
		if pts.size() < 2:
			continue
		var first_idx: int = get_cluster.call(Vector2(pts[0]))
		for i in range(1, pts.size()):
			var next_idx: int = get_cluster.call(Vector2(pts[i]))
			uf_union_idx.call(first_idx, next_idx)

	var net_keys := circuit.nets.keys()
	net_keys.sort()
	var lane_idx := 0
	for nid in net_keys:
		var refs: Array = circuit.nets[nid]
		if refs.size() < 2:
			continue
		var wcol: Color = CircuitData.COLOR_VCC if nid == "VCC" else (CircuitData.COLOR_GND if nid == "GND" else (CircuitData.COLOR_FIECHAN if lane_idx == 0 else JUMPER_PALETTE[lane_idx % JUMPER_PALETTE.size()]))
		if nid != "VCC" and nid != "GND":
			lane_idx += 1

		var anchor_pt := circuit.get_schematic_pin_pos(refs[0]["comp_id"], refs[0]["pin_id"])
		var anchor_cluster: int = get_cluster.call(anchor_pt)
		for i in range(1, refs.size()):
			var pt := circuit.get_schematic_pin_pos(refs[i]["comp_id"], refs[i]["pin_id"])
			var pt_cluster: int = get_cluster.call(pt)
			if uf_find_idx.call(pt_cluster) == uf_find_idx.call(anchor_cluster):
				continue
			if nid == "VCC":
				var rail_y := 100.0
				circuit.add_sch_wire([anchor_pt, Vector2(anchor_pt.x, rail_y), Vector2(pt.x, rail_y), pt], wcol)
			elif nid == "GND":
				var rail_y := 420.0
				circuit.add_sch_wire([anchor_pt, Vector2(anchor_pt.x, rail_y), Vector2(pt.x, rail_y), pt], wcol)
			elif absf(anchor_pt.x - pt.x) < 1.0:
				circuit.add_sch_wire([anchor_pt, pt], wcol)
			elif absf(anchor_pt.y - pt.y) < 1.0:
				# Detour above component bodies instead of running horizontally through pins
				var lane_y := anchor_pt.y - 50.0
				circuit.add_sch_wire([anchor_pt, Vector2(anchor_pt.x, lane_y), Vector2(pt.x, lane_y), pt], wcol)
			else:
				var mid_x := roundf((anchor_pt.x + pt.x) * 0.5 / 20.0) * 20.0
				circuit.add_sch_wire([anchor_pt, Vector2(mid_x, anchor_pt.y), Vector2(mid_x, pt.y), pt], wcol)
			uf_union_idx.call(anchor_cluster, pt_cluster)
