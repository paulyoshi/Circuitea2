class_name CircuitConverter
extends RefCounted

const JUMPER_PALETTE := [
	Color(0.22, 0.71, 1.0, 1.0),  # Azul Fiechan
	Color(0.92, 0.56, 0.14, 1.0), # Naranja
	Color(0.20, 0.72, 0.42, 1.0), # Verde
	Color(0.62, 0.36, 0.88, 1.0), # Violeta
	Color(0.85, 0.72, 0.16, 1.0), # Amarillo
]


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

	var is_row_span_free := func(row_name: String, c_start: int, c_end: int) -> bool:
		var lo := mini(c_start, c_end)
		var hi := maxi(c_start, c_end)
		for c in range(lo, hi + 1):
			if occupied_span_cells.has("%s_%d" % [row_name, c]):
				return false
		return true

	var mark_row_span := func(row_name: String, c_start: int, c_end: int) -> void:
		var lo := mini(c_start, c_end)
		var hi := maxi(c_start, c_end)
		for c in range(lo, hi + 1):
			occupied_span_cells["%s_%d" % [row_name, c]] = true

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
				mark_row_span.call("E", c, c)
				mark_row_span.call("F", c, c)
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
					var holes_free := false
					for h in ProtoLayout.get_holes_in_bus(b):
						if not occupied_holes.has(h):
							holes_free = true
							break
					if holes_free:
						col_a = int(b.split("_")[1])
						break
		if not nb.is_empty() and nb != "VCC" and nb != "GND" and net_buses.has(nb):
			for b in net_buses[nb]:
				if b.begins_with("col_") and b.ends_with("_top"):
					var candidate := int(b.split("_")[1])
					if candidate != col_a:
						var holes_free := false
						for h in ProtoLayout.get_holes_in_bus(b):
							if not occupied_holes.has(h):
								holes_free = true
								break
						if holes_free:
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
		# Only share exact same columns if two components are strictly in parallel across two non-power nets
		# (If one side is VCC or GND, give separate columns or clean rows so series/parallel branches never collide)
		if not n1.is_empty() and not n2.is_empty() and n1 != n2 and n1 != "VCC" and n1 != "GND" and n2 != "VCC" and n2 != "GND":
			pair_key = "%s|%s" % [n1, n2] if n1 <= n2 else "%s|%s" % [n2, n1]
			if pair_cols_cache.has(pair_key):
				var cached: Dictionary = pair_cols_cache[pair_key]
				c1 = int(cached[n1])
				c2 = int(cached[n2])

		if c1 == -1 or c2 == -1:
			var cols: Array = choose_pair_cols.call(n1, n2)
			c1 = int(cols[0])
			c2 = int(cols[1])
			if not pair_key.is_empty():
				pair_cols_cache[pair_key] = {n1: c1, n2: c2}

		occupied_cols_top[c1] = true
		occupied_cols_top[c2] = true

		# Pick aligned row where neither hole is occupied AND the horizontal span between c1..c2 is free!
		var h1 := ""
		var h2 := ""
		var chosen_Section := "top"
		for row_pref in ["C", "B", "D", "E", "A"]:
			var cand1 := ProtoLayout.make_strip_hole(c1, row_pref)
			var cand2 := ProtoLayout.make_strip_hole(c2, row_pref)
			if not occupied_holes.has(cand1) and not occupied_holes.has(cand2) and is_row_span_free.call(row_pref, c1, c2):
				h1 = cand1
				h2 = cand2
				occupied_holes[h1] = true
				occupied_holes[h2] = true
				mark_row_span.call(row_pref, c1, c2)
				chosen_Section = "top"
				break

		# If top rows A..E had span collisions, place cleanly on bottom half F..J
		if h1.is_empty():
			for row_pref in ["G", "H", "I", "F", "J"]:
				var cand1 := ProtoLayout.make_strip_hole(c1, row_pref)
				var cand2 := ProtoLayout.make_strip_hole(c2, row_pref)
				if not occupied_holes.has(cand1) and not occupied_holes.has(cand2) and is_row_span_free.call(row_pref, c1, c2):
					h1 = cand1
					h2 = cand2
					occupied_holes[h1] = true
					occupied_holes[h2] = true
					mark_row_span.call(row_pref, c1, c2)
					chosen_Section = "bot"
					break

		var bus1 := "col_%02d_%s" % [c1, chosen_Section]
		var bus2 := "col_%02d_%s" % [c2, chosen_Section]
		if h1.is_empty():
			h1 = take_hole.call(bus1, ["C", "B", "D", "A", "E"])
			h2 = take_hole.call(bus2, ["C", "B", "D", "A", "E"])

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
				var src_h: String = take_hole.call(b, ["A", "B", "D", "E", "J", "I", "H"])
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
				var h1: String = take_hole.call(b1, ["A", "D", "B", "J", "I"])
				var h2: String = take_hole.call(b2, ["A", "D", "B", "J", "I"])
				if not h1.is_empty() and not h2.is_empty():
					circuit.add_proto_wire(h1, h2, w_color, 2 if (idx % 2 == 0) else 0)

	circuit.rebuild_nets_from_proto()


static func _order_components_bfs(circuit: CircuitData) -> Array[String]:
	var remaining: Dictionary = {}
	for cid in circuit.components:
		var t: String = circuit.components[cid]["type"]
		if t in ["resistor", "led"]:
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

	var placed_2pin_count := 0
	for key in group_order:
		var grp: Array = pair_groups[key]
		if grp.size() > 1:
			# Parallel group: stack vertically horizontally-oriented at x_cursor
			var count := grp.size()
			var start_y := 260.0 - float(count - 1) * 50.0
			for idx in range(count):
				var cid: String = grp[idx]
				var comp: Dictionary = circuit.components[cid]
				var p0: String = comp["pins"][0]
				var p1: String = comp["pins"][1]
				var d0: int = net_depth.get(circuit.get_pin_net(cid, p0), 50)
				var d1: int = net_depth.get(circuit.get_pin_net(cid, p1), 50)
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 60.0, start_y + float(idx) * 100.0)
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
		circuit.components[cid]["meta"]["sch_pos"] = Vector2(200.0 + float(idx) * 140.0, 480.0)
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
			for p in pts:
				trunk_x_min = minf(trunk_x_min, p.x)
				trunk_x_max = maxf(trunk_x_max, p.x)
			circuit.add_sch_wire([Vector2(trunk_x_min, VCC_Y), Vector2(trunk_x_max, VCC_Y)], CircuitData.COLOR_VCC)
			for p in pts:
				if absf(p.y - VCC_Y) > 1.0:
					circuit.add_sch_wire([Vector2(p.x, VCC_Y), p], CircuitData.COLOR_VCC)
		elif nid == "GND":
			var trunk_x_min := BAT_X if has_battery else pts[0].x
			var trunk_x_max := trunk_x_min
			for p in pts:
				trunk_x_min = minf(trunk_x_min, p.x)
				trunk_x_max = maxf(trunk_x_max, p.x)
			circuit.add_sch_wire([Vector2(trunk_x_min, GND_Y), Vector2(trunk_x_max, GND_Y)], CircuitData.COLOR_GND)
			for p in pts:
				if absf(p.y - GND_Y) > 1.0:
					circuit.add_sch_wire([Vector2(p.x, GND_Y), p], CircuitData.COLOR_GND)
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
