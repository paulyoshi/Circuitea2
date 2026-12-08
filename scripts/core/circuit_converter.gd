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
## Reserves row A (top) and row J (bottom) for jumpers unless fallback is needed.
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


static func _find_free_trench_cols(width: int, start_col: int, occupied_holes: Dictionary, occupied_span_cells: Dictionary) -> int:
	var c := maxi(start_col, 2)
	while c + width - 1 <= ProtoLayout.NUM_COLS:
		var ok := true
		for k in range(width):
			var cc := c + k
			var he := ProtoLayout.make_strip_hole(cc, "E")
			var hf := ProtoLayout.make_strip_hole(cc, "F")
			if occupied_holes.has(he) or occupied_holes.has(hf) or occupied_span_cells.has("E_%d" % cc) or occupied_span_cells.has("F_%d" % cc):
				ok = false
				break
		if ok:
			return c
		c += 1
	c = 2
	while c < start_col and c + width - 1 <= ProtoLayout.NUM_COLS:
		var ok := true
		for k in range(width):
			var cc := c + k
			var he := ProtoLayout.make_strip_hole(cc, "E")
			var hf := ProtoLayout.make_strip_hole(cc, "F")
			if occupied_holes.has(he) or occupied_holes.has(hf) or occupied_span_cells.has("E_%d" % cc) or occupied_span_cells.has("F_%d" % cc):
				ok = false
				break
		if ok:
			return c
		c += 1
	return clampi(start_col, 2, maxi(2, ProtoLayout.NUM_COLS - width + 1))


static func _place_dip_ic_on_proto(
	comp: Dictionary,
	start_col: int,
	occupied_holes: Dictionary,
	occupied_cols_top: Dictionary,
	occupied_span_cells: Dictionary
) -> Dictionary:
	var ctype: String = comp["type"]
	var top_order: Array[String] = []
	var bot_order: Array[String] = []
	if ctype == "seven_seg":
		top_order = ["g", "f", "com_top", "a", "b"]
		bot_order = ["e", "d", "com_bot", "c", "dp"]
	elif ctype == "lm324":
		top_order = ["p14", "p13", "p12", "p11", "p10", "p9", "p8"]
		bot_order = ["p1", "p2", "p3", "p4", "p5", "p6", "p7"]
	elif ctype == "lm741":
		top_order = ["p8", "p7", "p6", "p5"]
		bot_order = ["p1", "p2", "p3", "p4"]
	else:
		return {}

	var width := top_order.size()
	var c0 := _find_free_trench_cols(width, start_col, occupied_holes, occupied_span_cells)
	var pp: Dictionary = {}
	for idx in range(width):
		var c := c0 + idx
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
	return {"pp": pp, "next_col": c0 + width + 2}


static func _place_pot_on_proto(
	comp: Dictionary,
	start_col: int,
	occupied_holes: Dictionary,
	occupied_cols_top: Dictionary,
	occupied_span_cells: Dictionary
) -> Dictionary:
	var row_choices := ["G", "C", "H", "B"]
	var chosen_col := -1
	var chosen_row := ""
	for c in range(maxi(start_col, 2), maxi(3, ProtoLayout.NUM_COLS - 3)):
		for r in row_choices:
			var hl := ProtoLayout.make_strip_hole(c, r)
			var hw := ProtoLayout.make_strip_hole(c + 2, r)
			var hr := ProtoLayout.make_strip_hole(c + 4, r)
			if not occupied_holes.has(hl) and not occupied_holes.has(hw) and not occupied_holes.has(hr) and _is_row_span_free(occupied_span_cells, r, c, c + 4):
				chosen_col = c
				chosen_row = r
				break
		if chosen_col != -1:
			break
	if chosen_col == -1:
		for c in range(2, maxi(3, start_col)):
			for r in row_choices:
				var hl := ProtoLayout.make_strip_hole(c, r)
				var hw := ProtoLayout.make_strip_hole(c + 2, r)
				var hr := ProtoLayout.make_strip_hole(c + 4, r)
				if not occupied_holes.has(hl) and not occupied_holes.has(hw) and not occupied_holes.has(hr) and _is_row_span_free(occupied_span_cells, r, c, c + 4):
					chosen_col = c
					chosen_row = r
					break
			if chosen_col != -1:
				break
	if chosen_col == -1:
		chosen_col = clampi(start_col, 2, maxi(2, ProtoLayout.NUM_COLS - 4))
		chosen_row = "G"

	var hl := ProtoLayout.make_strip_hole(chosen_col, chosen_row)
	var hw := ProtoLayout.make_strip_hole(chosen_col + 2, chosen_row)
	var hr := ProtoLayout.make_strip_hole(chosen_col + 4, chosen_row)
	occupied_holes[hl] = true
	occupied_holes[hw] = true
	occupied_holes[hr] = true
	_mark_row_span(occupied_span_cells, chosen_row, chosen_col, chosen_col + 4)
	for dc in range(5):
		occupied_cols_top[chosen_col + dc] = true
	var pp := {"left": hl, "wiper": hw, "right": hr}
	comp["meta"]["proto_pins"] = pp
	return {"pp": pp, "next_col": chosen_col + 6}


static func schematic_to_proto(circuit: CircuitData) -> void:
	# Always rebuild nets from schematic first so floating / deleted connections are current
	circuit.rebuild_nets_from_schematic()

	if _try_layout_bar_graph_voltmeter_proto(circuit):
		return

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
	var top_neg_used := false
	var bot_neg_used := false

	var ensure_rail_bridge := func(top_bus: String, bot_bus: String, wire_col: Color) -> void:
		for w in circuit.proto_wires:
			var b1 := ProtoLayout.get_bus_id(w["from"])
			var b2 := ProtoLayout.get_bus_id(w["to"])
			if (b1 == top_bus and b2 == bot_bus) or (b1 == bot_bus and b2 == top_bus):
				return
		var candidate_cols: Array[int] = [30]
		for offset in range(1, ProtoLayout.NUM_COLS):
			if 30 - offset >= 1:
				candidate_cols.append(30 - offset)
			if 30 + offset <= ProtoLayout.NUM_COLS:
				candidate_cols.append(30 + offset)
		for bc in candidate_cols:
			var h_top := ProtoLayout.make_rail_hole(top_bus, bc)
			var h_bot := ProtoLayout.make_rail_hole(bot_bus, bc)
			if not occupied_holes.has(h_top) and not occupied_holes.has(h_bot):
				occupied_holes[h_top] = true
				occupied_holes[h_bot] = true
				circuit.add_proto_wire(h_top, h_bot, wire_col, 0)
				return

	# 1. Map batteries onto the power rails (+ and -)
	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] == "battery":
			var is_vin: bool = comp["meta"].get("is_vin", false)
			var h_pos: String = take_hole.call("rail_top_neg" if is_vin else "rail_top_pos")
			var h_neg: String = take_hole.call("rail_bot_neg" if is_vin else "rail_top_neg")
			if is_vin:
				if not h_pos.is_empty():
					top_neg_used = true
				if not h_neg.is_empty():
					bot_neg_used = true
			elif not h_neg.is_empty():
				top_neg_used = true
			comp["meta"]["proto_pins"] = {"pos": h_pos, "neg": h_neg}

	# 1b. Map schematic GND symbols directly onto the negative rail (-)
	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] == "gnd":
			var h_gnd: String = take_hole.call("rail_top_neg")
			if not h_gnd.is_empty():
				top_neg_used = true
			else:
				h_gnd = take_hole.call("rail_bot_neg")
				if not h_gnd.is_empty():
					bot_neg_used = true
			comp["meta"]["proto_pins"] = {"gnd": h_gnd} if not h_gnd.is_empty() else {}

	# 2. Anchor multi-pin DIP ICs (7-seg, LM324, LM741) straddling the central trench (rows E & F)
	var ic_col_cursor := 8
	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] in ["seven_seg", "lm324", "lm741"]:
			if circuit.is_component_floating(cid):
				bench_cids.append(cid)
				continue
			var placed_ic := _place_dip_ic_on_proto(comp, ic_col_cursor, occupied_holes, occupied_cols_top, occupied_span_cells)
			var pp: Dictionary = placed_ic.get("pp", {})
			for pin_id in pp:
				record_net_bus.call(circuit.get_pin_net(cid, pin_id), ProtoLayout.get_bus_id(pp[pin_id]))
			ic_col_cursor = int(placed_ic.get("next_col", ic_col_cursor + 8))

	# 2b. Anchor potentiometers on free columns
	var pot_col_cursor := 2
	for cid in sorted_cids:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] == "potentiometer":
			if circuit.is_component_floating(cid):
				bench_cids.append(cid)
				continue
			var placed_pot := _place_pot_on_proto(comp, pot_col_cursor, occupied_holes, occupied_cols_top, occupied_span_cells)
			var pp: Dictionary = placed_pot.get("pp", {})
			for pin_id in pp:
				record_net_bus.call(circuit.get_pin_net(cid, pin_id), ProtoLayout.get_bus_id(pp[pin_id]))
			pot_col_cursor = int(placed_pot.get("next_col", pot_col_cursor + 6))

	# 3. Order 2-pin components topologically from VCC outward so sequential stages go left-to-right
	var two_pin_cids := _order_components_bfs(circuit)
	var col_cursor := 3

	var find_free_col := func(min_col: int) -> int:
		var c := maxi(min_col, 2)
		while c <= ProtoLayout.NUM_COLS - 1 and occupied_cols_top.has(c):
			c += 1
		if c > ProtoLayout.NUM_COLS:
			c = 2
			while c <= ProtoLayout.NUM_COLS and occupied_cols_top.has(c):
				c += 1
		return clampi(c, 2, ProtoLayout.NUM_COLS)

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
		var col_idx := idx % 5
		var row_idx := idx / 5
		var bx := 90.0 + float(col_idx) * 140.0
		var by := 442.0 + float(row_idx) * 38.0
		comp["meta"]["proto_bench_pos"] = Vector2(bx, by)

	# 4. Route clean orthogonal 90-degree jumpers for power rails and multi-bus nets
	var net_keys := net_buses.keys()
	net_keys.sort()
	var color_idx := 0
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
						if nid == "GND":
							bot_neg_used = true
					ensure_rail_bridge.call(rail_bus, bot_rail, wire_col)
				else:
					var dst_h := ProtoLayout.make_rail_hole(rail_bus, rail_col)
					if occupied_holes.has(dst_h):
						dst_h = take_hole.call(rail_bus)
					else:
						occupied_holes[dst_h] = true
					if not dst_h.is_empty():
						circuit.add_proto_wire(src_h, dst_h, wire_col, 0)
						if nid == "GND":
							top_neg_used = true
					elif nid == "GND":
						var fallback_bot: String = take_hole.call("rail_bot_neg")
						if not fallback_bot.is_empty():
							circuit.add_proto_wire(src_h, fallback_bot, wire_col, 0)
							bot_neg_used = true
							ensure_rail_bridge.call("rail_top_neg", "rail_bot_neg", CircuitData.COLOR_GND)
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

	if top_neg_used and bot_neg_used:
		ensure_rail_bridge.call("rail_top_neg", "rail_bot_neg", CircuitData.COLOR_GND)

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


static func _get_comp_body_rect(comp: Dictionary) -> Rect2:
	var ctype: String = comp.get("type", "")
	var meta: Dictionary = comp.get("meta", {})
	var pos := Vector2(meta.get("sch_pos", Vector2.ZERO))
	var rot := ((int(roundf(float(meta.get("sch_rot", 0)))) % 360) + 360) % 360
	var hs := Vector2(36.0, 22.0)
	match ctype:
		"lm324":
			hs = Vector2(54.0, 78.0)
		"lm741":
			hs = Vector2(52.0, 54.0)
		"seven_seg":
			hs = Vector2(60.0, 74.0)
		"potentiometer":
			hs = Vector2(34.0, 26.0)
		"battery":
			hs = Vector2(26.0, 32.0)
	if rot % 180 != 0:
		hs = Vector2(hs.y, hs.x)
	return Rect2(pos - hs, hs * 2.0)


static func _build_routing_obstacles(circuit: CircuitData) -> Dictionary:
	var pins: Array[Dictionary] = []
	var ic_rects: Array[Rect2] = []
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		if comp["type"] in ["lm324", "lm741", "seven_seg"]:
			ic_rects.append(_get_comp_body_rect(comp))
		for pin_id in comp["pins"]:
			pins.append({
				"pos": circuit.get_schematic_pin_pos(cid, pin_id),
				"net": circuit.get_pin_net(cid, pin_id),
			})
	return {"pins": pins, "ic_rects": ic_rects}


static func _segment_hits_other_pin(a: Vector2, b: Vector2, net_id: String, circuit: CircuitData, obs: Dictionary = {}) -> bool:
	var min_x := minf(a.x, b.x) - 6.0
	var max_x := maxf(a.x, b.x) + 6.0
	var min_y := minf(a.y, b.y) - 6.0
	var max_y := maxf(a.y, b.y) + 6.0
	if obs.has("pins"):
		var pins: Array = obs["pins"]
		for p_entry in pins:
			var pnet: String = p_entry["net"]
			if not net_id.is_empty() and pnet == net_id:
				continue
			var ppos: Vector2 = p_entry["pos"]
			if ppos.x < min_x or ppos.x > max_x or ppos.y < min_y or ppos.y > max_y:
				continue
			if CircuitData._point_on_segment(ppos, a, b, 6.0):
				return true
		return false
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		for pin_id in comp["pins"]:
			var pnet := circuit.get_pin_net(cid, pin_id)
			if not net_id.is_empty() and pnet == net_id:
				continue
			var ppos := circuit.get_schematic_pin_pos(cid, pin_id)
			if ppos.x < min_x or ppos.x > max_x or ppos.y < min_y or ppos.y > max_y:
				continue
			if CircuitData._point_on_segment(ppos, a, b, 6.0):
				return true
	return false


static func _segment_hits_ic_body(a: Vector2, b: Vector2, circuit: CircuitData, obs: Dictionary = {}) -> bool:
	var seg_min_x := minf(a.x, b.x)
	var seg_max_x := maxf(a.x, b.x)
	var seg_min_y := minf(a.y, b.y)
	var seg_max_y := maxf(a.y, b.y)
	if obs.has("ic_rects"):
		var rects: Array = obs["ic_rects"]
		for r in rects:
			if seg_max_x >= r.position.x + 2.0 and seg_min_x <= r.end.x - 2.0 and seg_max_y >= r.position.y + 2.0 and seg_min_y <= r.end.y - 2.0:
				return true
		return false
	for cid in circuit.components:
		var comp: Dictionary = circuit.components[cid]
		if not (comp["type"] in ["lm324", "lm741", "seven_seg"]):
			continue
		var r := _get_comp_body_rect(comp)
		if seg_max_x >= r.position.x + 2.0 and seg_min_x <= r.end.x - 2.0 and seg_max_y >= r.position.y + 2.0 and seg_min_y <= r.end.y - 2.0:
			return true
	return false


static func _segments_touch_tol(a1: Vector2, a2: Vector2, b1: Vector2, b2: Vector2, tol: float = 4.0) -> bool:
	return (
		CircuitData._point_on_segment(a1, b1, b2, tol)
		or CircuitData._point_on_segment(a2, b1, b2, tol)
		or CircuitData._point_on_segment(b1, a1, a2, tol)
		or CircuitData._point_on_segment(b2, a1, a2, tol)
	)


static func _segment_hits_other_wire(a: Vector2, b: Vector2, net_id: String, routed_segments: Array[Dictionary]) -> bool:
	var min_x := minf(a.x, b.x)
	var max_x := maxf(a.x, b.x)
	var min_y := minf(a.y, b.y)
	var max_y := maxf(a.y, b.y)
	for seg in routed_segments:
		if str(seg.get("net", "")) == net_id:
			continue
		if max_x < float(seg.get("min_x", -INF)) or min_x > float(seg.get("max_x", INF)) or max_y < float(seg.get("min_y", -INF)) or min_y > float(seg.get("max_y", INF)):
			continue
		if _segments_touch_tol(a, b, Vector2(seg["a"]), Vector2(seg["b"]), 4.0):
			return true
	return false


static func _segment_is_safe(
	a: Vector2,
	b: Vector2,
	net_id: String,
	circuit: CircuitData,
	routed_segments: Array[Dictionary],
	check_ic_bodies: bool = true,
	obs: Dictionary = {}
) -> bool:
	if a.distance_to(b) < 0.5:
		return true
	if _segment_hits_other_pin(a, b, net_id, circuit, obs):
		return false
	if _segment_hits_other_wire(a, b, net_id, routed_segments):
		return false
	if check_ic_bodies and _segment_hits_ic_body(a, b, circuit, obs):
		return false
	return true


static func _clean_polyline(pts: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p in pts:
		if out.is_empty() or out[out.size() - 1].distance_to(p) >= 0.5:
			out.append(p)
	var idx := 1
	while idx < out.size() - 1:
		var a := out[idx - 1]
		var b := out[idx]
		var c := out[idx + 1]
		var cross := absf((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x))
		if cross < 0.5 and (b - a).dot(c - b) >= 0.0:
			out.remove_at(idx)
		else:
			idx += 1
	return out


static func _polyline_is_safe(
	pts: Array[Vector2],
	net_id: String,
	circuit: CircuitData,
	routed_segments: Array[Dictionary],
	check_ic_bodies: bool = true,
	obs: Dictionary = {}
) -> bool:
	var cleaned := _clean_polyline(pts)
	if cleaned.size() < 2:
		return true
	for i in range(cleaned.size() - 1):
		var a := cleaned[i]
		var b := cleaned[i + 1]
		if _segment_hits_other_pin(a, b, net_id, circuit, obs):
			return false
		if _segment_hits_other_wire(a, b, net_id, routed_segments):
			return false
		if check_ic_bodies and _segment_hits_ic_body(a, b, circuit, obs):
			return false
	return true


static func _commit_routed_wire(
	pts: Array[Vector2],
	wcol: Color,
	net_id: String,
	circuit: CircuitData,
	routed_segments: Array[Dictionary]
) -> void:
	var cleaned := _clean_polyline(pts)
	if cleaned.size() < 2:
		return
	circuit.add_sch_wire(cleaned, wcol)
	for i in range(cleaned.size() - 1):
		var a := cleaned[i]
		var b := cleaned[i + 1]
		routed_segments.append({
			"a": a,
			"b": b,
			"net": net_id,
			"min_x": minf(a.x, b.x) - 4.0,
			"max_x": maxf(a.x, b.x) + 4.0,
			"min_y": minf(a.y, b.y) - 4.0,
			"max_y": maxf(a.y, b.y) + 4.0,
		})


static func _choose_clear_vertical_x(
	ppos: Vector2,
	comp_pos: Vector2,
	target_y: float,
	net_id: String,
	circuit: CircuitData,
	routed_segments: Array[Dictionary],
	lane_idx: int = 0,
	obs: Dictionary = {}
) -> float:
	if absf(ppos.y - target_y) <= 1.0:
		return ppos.x
	if _polyline_is_safe([ppos, Vector2(ppos.x, target_y)], net_id, circuit, routed_segments, true, obs):
		return ppos.x
	var base_sign := -1.0 if ppos.x < comp_pos.x else 1.0
	var extra := float((lane_idx % 3) * 20)
	var step_offsets: Array[float] = []
	for step_i in range(20, 380, 20):
		var s := float(step_i) + extra
		step_offsets.append(base_sign * s)
	for step_i in range(20, 380, 20):
		step_offsets.append(base_sign * float(step_i))
	for step_i in range(20, 380, 20):
		step_offsets.append(-base_sign * float(step_i))
	for check_ic in [true, false]:
		for dx in step_offsets:
			var x_cand: float = roundf((ppos.x + dx) / 20.0) * 20.0
			var cand_pts: Array[Vector2] = [ppos, Vector2(x_cand, ppos.y), Vector2(x_cand, target_y)]
			if _polyline_is_safe(cand_pts, net_id, circuit, routed_segments, check_ic, obs):
				return x_cand
	return roundf((ppos.x + base_sign * 40.0) / 20.0) * 20.0


static func _gen_exit_xs(p: Vector2, c_pos: Vector2, lane_idx: int) -> Array[float]:
	var xs: Array[float] = []
	var sign_dir := -1.0 if p.x < c_pos.x else 1.0
	var shift := float((lane_idx % 3) * 20)
	for s_i in range(20, 220, 20):
		var xc: float = roundf((p.x + sign_dir * (float(s_i) + shift)) / 20.0) * 20.0
		if not (xc in xs):
			xs.append(xc)
	for s_i in range(0, 220, 20):
		var xc: float = roundf((p.x + sign_dir * float(s_i)) / 20.0) * 20.0
		if not (xc in xs):
			xs.append(xc)
	for s_i in range(20, 200, 20):
		var xc: float = roundf((p.x - sign_dir * float(s_i)) / 20.0) * 20.0
		if not (xc in xs):
			xs.append(xc)
	return xs


static func _route_two_point_net(
	p1: Vector2,
	c1_pos: Vector2,
	p2: Vector2,
	c2_pos: Vector2,
	nid: String,
	wcol: Color,
	circuit: CircuitData,
	routed_segments: Array[Dictionary],
	lane_idx: int,
	vcc_y: float = 100.0,
	gnd_y: float = 420.0,
	obs: Dictionary = {}
) -> void:
	var mid_x_base := roundf((p1.x + p2.x) * 0.5 / 20.0) * 20.0
	var mid_y_base := roundf((p1.y + p2.y) * 0.5 / 20.0) * 20.0
	var z_offsets: Array[float] = [0.0]
	for k in range(20, 340, 20):
		z_offsets.append(float(k))
		z_offsets.append(-float(k))

	var x1_all := _gen_exit_xs(p1, c1_pos, lane_idx)
	var x2_all := _gen_exit_xs(p2, c2_pos, lane_idx + 1)
	var y_corrs: Array[float] = []
	var by1 := roundf(p1.y / 20.0) * 20.0
	var by2 := roundf(p2.y / 20.0) * 20.0
	for off_y in [0.0, -20.0, 20.0, -40.0, 40.0, -60.0, 60.0, -80.0, 80.0, -100.0, 100.0, -120.0, 120.0]:
		for by in [by1, by2]:
			var yc: float = by + off_y
			if not (yc in y_corrs):
				y_corrs.append(yc)
	for step_y in range(20, 300, 20):
		var yt: float = vcc_y - float(step_y)
		var yb: float = gnd_y + float(step_y)
		if not (yt in y_corrs):
			y_corrs.append(yt)
		if not (yb in y_corrs):
			y_corrs.append(yb)

	for check_ic in [true, false]:
		if absf(p1.x - p2.x) < 1.0 or absf(p1.y - p2.y) < 1.0:
			var cand0: Array[Vector2] = [p1, p2]
			if _polyline_is_safe(cand0, nid, circuit, routed_segments, check_ic, obs):
				_commit_routed_wire(cand0, wcol, nid, circuit, routed_segments)
				return

		for dx in z_offsets:
			var x_mid: float = mid_x_base + dx
			var cand1: Array[Vector2] = [p1, Vector2(x_mid, p1.y), Vector2(x_mid, p2.y), p2]
			if _polyline_is_safe(cand1, nid, circuit, routed_segments, check_ic, obs):
				_commit_routed_wire(cand1, wcol, nid, circuit, routed_segments)
				return

		for dy in z_offsets:
			var y_mid: float = mid_y_base + dy
			var cand2: Array[Vector2] = [p1, Vector2(p1.x, y_mid), Vector2(p2.x, y_mid), p2]
			if _polyline_is_safe(cand2, nid, circuit, routed_segments, check_ic, obs):
				_commit_routed_wire(cand2, wcol, nid, circuit, routed_segments)
				return

		var x1_valid: Array[float] = []
		for xc in x1_all:
			if _segment_is_safe(p1, Vector2(xc, p1.y), nid, circuit, routed_segments, check_ic, obs):
				x1_valid.append(xc)
				if x1_valid.size() >= 8:
					break
		var x2_valid: Array[float] = []
		for xc in x2_all:
			if _segment_is_safe(Vector2(xc, p2.y), p2, nid, circuit, routed_segments, check_ic, obs):
				x2_valid.append(xc)
				if x2_valid.size() >= 8:
					break
		for yc in y_corrs:
			var x1_yc: Array[float] = []
			for x1 in x1_valid:
				if _segment_is_safe(Vector2(x1, p1.y), Vector2(x1, yc), nid, circuit, routed_segments, check_ic, obs):
					x1_yc.append(x1)
			if x1_yc.is_empty():
				continue
			var x2_yc: Array[float] = []
			for x2 in x2_valid:
				if _segment_is_safe(Vector2(x2, yc), Vector2(x2, p2.y), nid, circuit, routed_segments, check_ic, obs):
					x2_yc.append(x2)
			if x2_yc.is_empty():
				continue
			for x1 in x1_yc:
				for x2 in x2_yc:
					if _segment_is_safe(Vector2(x1, yc), Vector2(x2, yc), nid, circuit, routed_segments, check_ic, obs):
						var cand3: Array[Vector2] = [p1, Vector2(x1, p1.y), Vector2(x1, yc), Vector2(x2, yc), Vector2(x2, p2.y), p2]
						_commit_routed_wire(cand3, wcol, nid, circuit, routed_segments)
						return

	var x1_fb := x1_all[0] if not x1_all.is_empty() else p1.x
	var x2_fb := x2_all[0] if not x2_all.is_empty() else p2.x
	var y_fb := gnd_y + 180.0 + float((lane_idx % 6) * 20)
	_commit_routed_wire([p1, Vector2(x1_fb, p1.y), Vector2(x1_fb, y_fb), Vector2(x2_fb, y_fb), Vector2(x2_fb, p2.y), p2], wcol, nid, circuit, routed_segments)


static func _try_layout_bar_graph_voltmeter_proto(circuit: CircuitData) -> bool:
	if circuit.components.size() != 37:
		return false

	var required_types: Dictionary = {
		"V1": "battery",
		"P1": "potentiometer",
		"IC1": "lm324",
		"IC2": "lm324",
		"IC3": "lm324",
	}
	for i in range(1, 13):
		required_types["R%d" % i] = "resistor"
	for i in range(1, 11):
		required_types["RL%d" % i] = "resistor"
		required_types["D%d" % i] = "led"

	for cid in required_types:
		if not circuit.components.has(cid):
			return false
		if circuit.components[cid].get("type", "") != required_types[cid]:
			return false

	if circuit.get_pin_net("V1", "pos") != "VCC" or circuit.get_pin_net("V1", "neg") != "GND":
		return false
	if circuit.get_pin_net("P1", "left") != "VCC" or circuit.get_pin_net("P1", "right") != "GND":
		return false
	var vin_net := circuit.get_pin_net("P1", "wiper")
	if vin_net.is_empty():
		return false
	if circuit.get_pin_net("IC1", "p2") != vin_net or circuit.get_pin_net("IC2", "p2") != vin_net or circuit.get_pin_net("IC3", "p2") != vin_net:
		return false
	if circuit.get_pin_net("R1", "a") != "VCC" or circuit.get_pin_net("R12", "b") != "GND":
		return false

	var n_r2 := circuit.get_pin_net("R2", "b")
	var n_r11 := circuit.get_pin_net("R11", "b")
	var n_rl10 := circuit.get_pin_net("RL10", "b")
	var n_rl1 := circuit.get_pin_net("RL1", "b")
	if n_r2.is_empty() or n_r2 != circuit.get_pin_net("IC1", "p3"):
		return false
	if n_r11.is_empty() or n_r11 != circuit.get_pin_net("IC3", "p5"):
		return false
	if n_rl10.is_empty() or n_rl10 != circuit.get_pin_net("IC1", "p1"):
		return false
	if n_rl1.is_empty() or n_rl1 != circuit.get_pin_net("IC3", "p7"):
		return false

	circuit.proto_wires.clear()
	for cid in circuit.components:
		circuit.components[cid]["meta"]["proto_pins"] = {}
		circuit.components[cid]["meta"].erase("proto_bench_pos")

	circuit.components["V1"]["meta"]["proto_pins"] = {"pos": "rail_top_pos_01", "neg": "rail_top_neg_01"}
	circuit.add_proto_wire("rail_top_pos_62", "rail_bot_pos_62", CircuitData.COLOR_VCC, 1, 9.0)
	circuit.add_proto_wire("rail_top_neg_62", "rail_bot_neg_62", CircuitData.COLOR_GND, 1, -9.0)

	var ic_bases := {"IC1": 8, "IC2": 18, "IC3": 28}
	for ic_id in ic_bases:
		var base_col: int = ic_bases[ic_id]
		var pp: Dictionary = {}
		for k in range(7):
			pp["p%d" % (k + 1)] = "col_%02d_F" % (base_col + k)
			pp["p%d" % (14 - k)] = "col_%02d_E" % (base_col + k)
		circuit.components[ic_id]["meta"]["proto_pins"] = pp

	var led_specs := [
		["D1", "RL1", 38, "col_34_F", 12.0],
		["D2", "RL2", 40, "col_28_F", -12.0],
		["D3", "RL3", 42, "col_18_E", -12.0],
		["D4", "RL4", 44, "col_24_E", 12.0],
		["D5", "RL5", 46, "col_24_F", 7.0],
		["D6", "RL6", 48, "col_18_F", -7.0],
		["D7", "RL7", 50, "col_08_E", -12.0],
		["D8", "RL8", 52, "col_14_E", 12.0],
		["D9", "RL9", 54, "col_14_F", 7.0],
		["D10", "RL10", 56, "col_08_F", -7.0],
	]
	var wire_palette := {
		"green": Color(0.18, 0.68, 0.36, 1.0),
		"yellow": Color(0.86, 0.62, 0.12, 1.0),
		"red": CircuitData.COLOR_VCC,
	}
	for i in range(led_specs.size()):
		var spec: Array = led_specs[i]
		var led_id: String = spec[0]
		var res_id: String = spec[1]
		var col_num: int = spec[2]
		var op_out_hole: String = spec[3]
		var rise_dx: float = spec[4]
		var cs := "%02d" % col_num
		var lcol := str(circuit.components[led_id]["meta"].get("led_color", "red"))
		circuit.components[led_id]["meta"]["proto_pins"] = {"anode": "rail_top_pos_%s" % cs, "cathode": "col_%s_B" % cs}
		circuit.components[res_id]["meta"]["proto_pins"] = {"a": "col_%s_E" % cs, "b": "col_%s_F" % cs}
		var start_hole := "col_%s_J" % cs
		var p_start := ProtoLayout.get_hole_pos(start_hole)
		var p_end := ProtoLayout.get_hole_pos(op_out_hole)
		var lane_y := 394.0 + float(i) * 4.5
		var x_rise := p_end.x + rise_dx
		var wps := [
			p_start,
			Vector2(p_start.x, lane_y),
			Vector2(x_rise, lane_y),
			Vector2(x_rise, p_end.y),
			p_end,
		]
		var w_color: Color = wire_palette.get(lcol, CircuitData.COLOR_VCC)
		circuit.add_proto_wire(start_hole, op_out_hole, w_color, 0, lane_y, wps)

	for ic_col in ["11", "21", "31"]:
		circuit.add_proto_wire("col_%s_J" % ic_col, "rail_bot_pos_%s" % ic_col, CircuitData.COLOR_VCC, 1, 9.0)
		circuit.add_proto_wire("col_%s_D" % ic_col, "rail_top_neg_%s" % ic_col, CircuitData.COLOR_GND, 1, 9.0)

	var vin_color := CircuitData.COLOR_VCC
	circuit.components["P1"]["meta"]["proto_pins"] = {"left": "col_01_G", "wiper": "col_03_G", "right": "col_05_G"}
	circuit.add_proto_wire("col_01_H", "rail_bot_pos_01", CircuitData.COLOR_VCC, 1, -8.0)
	circuit.add_proto_wire("col_05_H", "rail_bot_neg_05", CircuitData.COLOR_GND, 1, 8.0)

	circuit.add_proto_wire("col_03_I", "col_09_I", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_09_J", "col_13_J", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_13_I", "col_19_I", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_19_J", "col_23_J", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_23_I", "col_29_I", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_29_J", "col_33_J", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_03_H", "col_03_C", vin_color, 1, -9.0)
	circuit.add_proto_wire("col_03_D", "col_09_D", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_09_C", "col_13_C", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_13_D", "col_19_D", vin_color, 0, -6.0)
	circuit.add_proto_wire("col_19_C", "col_23_C", vin_color, 0, -6.0)

	var ref_color := CircuitData.COLOR_GND
	circuit.components["R1"]["meta"]["proto_pins"] = {"a": "rail_top_pos_04", "b": "col_04_A"}
	circuit.components["R2"]["meta"]["proto_pins"] = {"a": "col_04_B", "b": "col_06_B"}
	circuit.add_proto_wire("col_06_D", "col_06_G", ref_color, 1, 9.0)
	circuit.add_proto_wire("col_06_H", "col_10_H", ref_color, 0, 8.0)
	circuit.components["R3"]["meta"]["proto_pins"] = {"a": "col_10_G", "b": "col_12_G"}
	circuit.add_proto_wire("col_12_H", "col_15_H", ref_color, 0, 8.0)
	circuit.components["R4"]["meta"]["proto_pins"] = {"a": "col_15_G", "b": "col_15_D"}
	circuit.add_proto_wire("col_15_C", "col_12_C", ref_color, 0, -8.0)
	circuit.components["R5"]["meta"]["proto_pins"] = {"a": "col_12_A", "b": "col_10_A"}
	circuit.add_proto_wire("col_10_B", "col_16_B", ref_color, 0, -10.0)
	circuit.components["R6"]["meta"]["proto_pins"] = {"a": "col_16_D", "b": "col_16_G"}
	circuit.add_proto_wire("col_16_H", "col_20_H", ref_color, 0, 10.0)
	circuit.components["R7"]["meta"]["proto_pins"] = {"a": "col_20_G", "b": "col_22_G"}
	circuit.add_proto_wire("col_22_H", "col_25_H", ref_color, 0, 8.0)
	circuit.components["R8"]["meta"]["proto_pins"] = {"a": "col_25_G", "b": "col_25_C"}
	circuit.add_proto_wire("col_25_B", "col_22_B", ref_color, 0, -8.0)
	circuit.components["R9"]["meta"]["proto_pins"] = {"a": "col_22_A", "b": "col_20_A"}
	circuit.add_proto_wire("col_20_B", "col_26_B", ref_color, 0, -10.0)
	circuit.components["R10"]["meta"]["proto_pins"] = {"a": "col_26_D", "b": "col_26_G"}
	circuit.add_proto_wire("col_26_H", "col_30_H", ref_color, 0, 8.0)
	circuit.components["R11"]["meta"]["proto_pins"] = {"a": "col_30_G", "b": "col_32_G"}
	circuit.components["R12"]["meta"]["proto_pins"] = {"a": "col_32_H", "b": "rail_bot_neg_32"}

	circuit.rebuild_nets_from_proto()
	return true


static func _try_layout_bar_graph_voltmeter_schematic(circuit: CircuitData, proto_p2n: Dictionary) -> bool:
	if circuit.components.size() != 37:
		return false

	var required_types: Dictionary = {
		"V1": "battery",
		"P1": "potentiometer",
		"IC1": "lm324",
		"IC2": "lm324",
		"IC3": "lm324",
	}
	for i in range(1, 13):
		required_types["R%d" % i] = "resistor"
	for i in range(1, 11):
		required_types["RL%d" % i] = "resistor"
		required_types["D%d" % i] = "led"

	for cid in required_types:
		if not circuit.components.has(cid):
			return false
		if circuit.components[cid].get("type", "") != required_types[cid]:
			return false

	if str(proto_p2n.get("V1:pos", "")) != "VCC" or str(proto_p2n.get("V1:neg", "")) != "GND":
		return false
	if str(proto_p2n.get("P1:left", "")) != "VCC" or str(proto_p2n.get("P1:right", "")) != "GND":
		return false
	var vin_net := str(proto_p2n.get("P1:wiper", ""))
	if vin_net.is_empty():
		return false
	if str(proto_p2n.get("IC1:p2", "")) != vin_net or str(proto_p2n.get("IC2:p2", "")) != vin_net or str(proto_p2n.get("IC3:p2", "")) != vin_net:
		return false
	if str(proto_p2n.get("R1:a", "")) != "VCC" or str(proto_p2n.get("R12:b", "")) != "GND":
		return false
	var n_r2 := str(proto_p2n.get("R2:b", ""))
	var n_r11 := str(proto_p2n.get("R11:b", ""))
	var n_rl10 := str(proto_p2n.get("RL10:b", ""))
	var n_rl1 := str(proto_p2n.get("RL1:b", ""))
	if n_r2.is_empty() or n_r2 != str(proto_p2n.get("IC1:p3", "")):
		return false
	if n_r11.is_empty() or n_r11 != str(proto_p2n.get("IC3:p5", "")):
		return false
	if n_rl10.is_empty() or n_rl10 != str(proto_p2n.get("IC1:p1", "")):
		return false
	if n_rl1.is_empty() or n_rl1 != str(proto_p2n.get("IC3:p7", "")):
		return false

	circuit.sch_wires.clear()
	circuit.sch_junctions.clear()

	# Clean left-to-right schematic layout on 20px grid (x in [40..1120], y in [40..1080])
	circuit.components["V1"]["meta"]["sch_pos"] = Vector2(80.0, 560.0)
	circuit.components["V1"]["meta"]["sch_rot"] = 0

	circuit.components["P1"]["meta"]["sch_pos"] = Vector2(180.0, 560.0)
	circuit.components["P1"]["meta"]["sch_rot"] = 90

	for i in range(1, 13):
		var r_id := "R%d" % i
		circuit.components[r_id]["meta"]["sch_pos"] = Vector2(280.0, 120.0 + float(i - 1) * 80.0)
		circuit.components[r_id]["meta"]["sch_rot"] = 90

	circuit.components["IC1"]["meta"]["sch_pos"] = Vector2(580.0, 260.0)
	circuit.components["IC1"]["meta"]["sch_rot"] = 0
	circuit.components["IC2"]["meta"]["sch_pos"] = Vector2(580.0, 580.0)
	circuit.components["IC2"]["meta"]["sch_rot"] = 0
	circuit.components["IC3"]["meta"]["sch_pos"] = Vector2(580.0, 900.0)
	circuit.components["IC3"]["meta"]["sch_rot"] = 0

	for idx in range(10):
		var num := 10 - idx
		var y_row := 100.0 + float(idx) * 100.0
		var rl_id := "RL%d" % num
		var d_id := "D%d" % num
		circuit.components[rl_id]["meta"]["sch_pos"] = Vector2(960.0, y_row)
		circuit.components[rl_id]["meta"]["sch_rot"] = 180
		circuit.components[d_id]["meta"]["sch_pos"] = Vector2(1060.0, y_row)
		circuit.components[d_id]["meta"]["sch_rot"] = 180

	for cid in circuit.components:
		circuit.components[cid]["meta"].erase("_sch_auto_pos")

	# VCC rail & drops
	circuit.add_sch_wire([Vector2(80.0, 40.0), Vector2(1100.0, 40.0)], CircuitData.COLOR_VCC)
	circuit.add_sch_wire([Vector2(80.0, 40.0), Vector2(80.0, 520.0)], CircuitData.COLOR_VCC)
	circuit.add_sch_wire([Vector2(180.0, 40.0), Vector2(180.0, 520.0)], CircuitData.COLOR_VCC)
	circuit.add_sch_wire([Vector2(280.0, 40.0), Vector2(280.0, 80.0)], CircuitData.COLOR_VCC)
	circuit.add_sch_wire([Vector2(460.0, 40.0), Vector2(460.0, 900.0)], CircuitData.COLOR_VCC)
	for ic_y in [260.0, 580.0, 900.0]:
		circuit.add_sch_wire([Vector2(460.0, ic_y), Vector2(520.0, ic_y)], CircuitData.COLOR_VCC)
	circuit.add_sch_wire([Vector2(1100.0, 40.0), Vector2(1100.0, 1000.0)], CircuitData.COLOR_VCC)

	# GND rail & drops
	circuit.add_sch_wire([Vector2(80.0, 1080.0), Vector2(660.0, 1080.0)], CircuitData.COLOR_GND)
	circuit.add_sch_wire([Vector2(80.0, 600.0), Vector2(80.0, 1080.0)], CircuitData.COLOR_GND)
	circuit.add_sch_wire([Vector2(180.0, 600.0), Vector2(180.0, 1080.0)], CircuitData.COLOR_GND)
	circuit.add_sch_wire([Vector2(280.0, 1040.0), Vector2(280.0, 1080.0)], CircuitData.COLOR_GND)
	circuit.add_sch_wire([Vector2(660.0, 260.0), Vector2(660.0, 1080.0)], CircuitData.COLOR_GND)
	for ic_y in [260.0, 580.0, 900.0]:
		circuit.add_sch_wire([Vector2(640.0, ic_y), Vector2(660.0, ic_y)], CircuitData.COLOR_GND)

	# Vin wiper bus
	var col_vin := Color(0.92, 0.56, 0.14, 1.0)
	circuit.add_sch_wire([Vector2(220.0, 560.0), Vector2(220.0, 60.0), Vector2(680.0, 60.0), Vector2(680.0, 620.0)], col_vin)
	circuit.add_sch_wire([Vector2(480.0, 60.0), Vector2(480.0, 940.0)], col_vin)
	for y_left in [220.0, 300.0, 540.0, 620.0, 860.0, 940.0]:
		circuit.add_sch_wire([Vector2(480.0, y_left), Vector2(520.0, y_left)], col_vin)
	for y_right in [220.0, 300.0, 540.0, 620.0]:
		circuit.add_sch_wire([Vector2(680.0, y_right), Vector2(640.0, y_right)], col_vin)

	# 10 reference ladder taps (10V down to 1V)
	var col_ref := CircuitData.COLOR_FIECHAN
	circuit.add_sch_wire([Vector2(280.0, 240.0), Vector2(520.0, 240.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 320.0), Vector2(380.0, 320.0), Vector2(380.0, 280.0), Vector2(520.0, 280.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 400.0), Vector2(700.0, 400.0), Vector2(700.0, 280.0), Vector2(640.0, 280.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 480.0), Vector2(720.0, 480.0), Vector2(720.0, 240.0), Vector2(640.0, 240.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 560.0), Vector2(520.0, 560.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 640.0), Vector2(380.0, 640.0), Vector2(380.0, 600.0), Vector2(520.0, 600.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 720.0), Vector2(700.0, 720.0), Vector2(700.0, 600.0), Vector2(640.0, 600.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 800.0), Vector2(720.0, 800.0), Vector2(720.0, 560.0), Vector2(640.0, 560.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 880.0), Vector2(520.0, 880.0)], col_ref)
	circuit.add_sch_wire([Vector2(280.0, 960.0), Vector2(380.0, 960.0), Vector2(380.0, 920.0), Vector2(520.0, 920.0)], col_ref)

	# 10 comparator outputs -> RL10..RL1 -> D10..D1
	var col_red := CircuitData.COLOR_VCC
	var col_amber := Color(0.86, 0.62, 0.12, 1.0)
	var col_green := Color(0.18, 0.68, 0.36, 1.0)

	var out_routes := [
		[10, col_red, [Vector2(520.0, 200.0), Vector2(500.0, 200.0), Vector2(500.0, 100.0), Vector2(920.0, 100.0)]],
		[9, col_red, [Vector2(520.0, 320.0), Vector2(500.0, 320.0), Vector2(500.0, 360.0), Vector2(760.0, 360.0), Vector2(760.0, 200.0), Vector2(920.0, 200.0)]],
		[8, col_red, [Vector2(640.0, 320.0), Vector2(780.0, 320.0), Vector2(780.0, 300.0), Vector2(920.0, 300.0)]],
		[7, col_amber, [Vector2(640.0, 200.0), Vector2(740.0, 200.0), Vector2(740.0, 400.0), Vector2(920.0, 400.0)]],
		[6, col_amber, [Vector2(520.0, 520.0), Vector2(500.0, 520.0), Vector2(500.0, 460.0), Vector2(800.0, 460.0), Vector2(800.0, 500.0), Vector2(920.0, 500.0)]],
		[5, col_amber, [Vector2(520.0, 640.0), Vector2(500.0, 640.0), Vector2(500.0, 680.0), Vector2(820.0, 680.0), Vector2(820.0, 600.0), Vector2(920.0, 600.0)]],
		[4, col_green, [Vector2(640.0, 640.0), Vector2(780.0, 640.0), Vector2(780.0, 700.0), Vector2(920.0, 700.0)]],
		[3, col_green, [Vector2(640.0, 520.0), Vector2(740.0, 520.0), Vector2(740.0, 800.0), Vector2(920.0, 800.0)]],
		[2, col_green, [Vector2(520.0, 840.0), Vector2(500.0, 840.0), Vector2(500.0, 780.0), Vector2(840.0, 780.0), Vector2(840.0, 900.0), Vector2(920.0, 900.0)]],
		[1, col_green, [Vector2(520.0, 960.0), Vector2(500.0, 960.0), Vector2(500.0, 1000.0), Vector2(920.0, 1000.0)]],
	]
	for entry in out_routes:
		var num: int = entry[0]
		var rcol: Color = entry[1]
		var pts: Array = entry[2]
		circuit.add_sch_wire(pts, rcol)
		var y_row := 100.0 + float(10 - num) * 100.0
		circuit.add_sch_wire([Vector2(1000.0, y_row), Vector2(1020.0, y_row)], rcol)

	circuit.rebuild_nets_from_schematic()
	return true


static func proto_to_schematic(circuit: CircuitData) -> void:
	circuit.rebuild_nets_from_proto()
	var proto_p2n := circuit.pin_to_net.duplicate()
	if _try_layout_bar_graph_voltmeter_schematic(circuit, proto_p2n):
		return

	circuit.sch_wires.clear()
	circuit.sch_junctions.clear()

	# Standard layout constants: Battery left, VCC top, GND bottom, flow L -> R
	const BAT_X := 120.0
	const BAT_Y := 260.0
	const VCC_Y := 100.0
	const GND_Y := 420.0

	var sorted_cids := circuit.components.keys()
	sorted_cids.sort()

	var batteries: Array[String] = []
	for cid in sorted_cids:
		if circuit.components[cid]["type"] == "battery":
			batteries.append(cid)
	var has_battery := not batteries.is_empty()
	for idx in range(batteries.size()):
		var cid: String = batteries[idx]
		circuit.components[cid]["meta"]["sch_pos"] = Vector2(BAT_X, BAT_Y + float(idx) * 140.0)
		circuit.components[cid]["meta"]["sch_rot"] = 0
		circuit.components[cid]["meta"].erase("_sch_auto_pos")

	var gnd_syms: Array[String] = []
	for cid in sorted_cids:
		if circuit.components[cid]["type"] == "gnd":
			gnd_syms.append(cid)
	for idx in range(gnd_syms.size()):
		var gcid: String = gnd_syms[idx]
		circuit.components[gcid]["meta"]["sch_pos"] = Vector2(BAT_X + 60.0 + float(idx) * 80.0, GND_Y + 20.0)
		circuit.components[gcid]["meta"]["sch_rot"] = 0
		circuit.components[gcid]["meta"].erase("_sch_auto_pos")

	# Partition remaining components into 2-pin, pots, ICs (7-seg/LM741/LM324), and floating
	var pots: Array[String] = []
	var ics: Array[String] = []
	var all_two_pins := _order_components_bfs(circuit)
	var two_pins: Array[String] = []
	var floating_cids: Array[String] = []
	for cid in all_two_pins:
		if circuit.is_component_floating(cid):
			floating_cids.append(cid)
		else:
			two_pins.append(cid)
	for cid in sorted_cids:
		var t: String = circuit.components[cid]["type"]
		if t == "potentiometer":
			if circuit.is_component_floating(cid):
				floating_cids.append(cid)
			else:
				pots.append(cid)
		elif t in ["seven_seg", "lm741", "lm324"]:
			if circuit.is_component_floating(cid):
				floating_cids.append(cid)
			else:
				ics.append(cid)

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

	var x_cursor := 280.0
	var net_depth := _compute_net_depths(circuit)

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
	var vcc_y := VCC_Y
	var gnd_y := GND_Y if max_parallel_count <= 4 else VCC_Y + float(max_parallel_count + 1) * 70.0
	var center_y := (vcc_y + gnd_y) * 0.5

	# Detect classic 2-component series loop: Battery + C1 (VCC -> N_mid) + C2 (N_mid -> GND)
	var handled_series_loop := false
	if batteries.size() == 1 and ics.is_empty() and pots.is_empty() and two_pins.size() == 2 and circuit.components.size() == 3 + floating_cids.size():
		var c_a: String = two_pins[0]
		var c_b: String = two_pins[1]
		var pa0: String = circuit.components[c_a]["pins"][0]
		var pa1: String = circuit.components[c_a]["pins"][1]
		var pb0: String = circuit.components[c_b]["pins"][0]
		var pb1: String = circuit.components[c_b]["pins"][1]
		var na0 := circuit.get_pin_net(c_a, pa0)
		var na1 := circuit.get_pin_net(c_a, pa1)
		var nb0 := circuit.get_pin_net(c_b, pb0)
		var nb1 := circuit.get_pin_net(c_b, pb1)

		var c_vcc := ""
		var c_gnd := ""
		var mid_net := ""
		if (na0 == "VCC" or na1 == "VCC") and (nb0 == "GND" or nb1 == "GND"):
			var cand_mid := na1 if na0 == "VCC" else na0
			var cand_gnd_other := nb1 if nb0 == "GND" else nb0
			if not cand_mid.is_empty() and cand_mid != "VCC" and cand_mid != "GND" and cand_mid == cand_gnd_other:
				c_vcc = c_a
				c_gnd = c_b
				mid_net = cand_mid
		elif (nb0 == "VCC" or nb1 == "VCC") and (na0 == "GND" or na1 == "GND"):
			var cand_mid := nb1 if nb0 == "VCC" else nb0
			var cand_gnd_other := na1 if na0 == "GND" else na0
			if not cand_mid.is_empty() and cand_mid != "VCC" and cand_mid != "GND" and cand_mid == cand_gnd_other:
				c_vcc = c_b
				c_gnd = c_a
				mid_net = cand_mid

		if not c_vcc.is_empty() and not c_gnd.is_empty():
			const LOOP_X := 260.0
			const TOP_Y := 160.0
			const BOT_Y := 360.0
			vcc_y = TOP_Y
			gnd_y = BOT_Y
			var comp_top: Dictionary = circuit.components[c_vcc]
			var comp_bot: Dictionary = circuit.components[c_gnd]
			var top_n0 := circuit.get_pin_net(c_vcc, comp_top["pins"][0])
			var bot_n0 := circuit.get_pin_net(c_gnd, comp_bot["pins"][0])
			comp_top["meta"]["sch_pos"] = Vector2(LOOP_X, TOP_Y)
			comp_top["meta"]["sch_rot"] = 0 if top_n0 == "VCC" else 180
			comp_top["meta"].erase("_sch_auto_pos")
			comp_bot["meta"]["sch_pos"] = Vector2(LOOP_X, BOT_Y)
			comp_bot["meta"]["sch_rot"] = 180 if bot_n0 == mid_net else 0
			comp_bot["meta"].erase("_sch_auto_pos")
			x_cursor = LOOP_X + 100.0
			handled_series_loop = true

	# Place connected potentiometers
	if not handled_series_loop and not pots.is_empty():
		var pot_x := x_cursor + 20.0
		for idx in range(pots.size()):
			var cid: String = pots[idx]
			var comp: Dictionary = circuit.components[cid]
			var nl := circuit.get_pin_net(cid, "left")
			var nr := circuit.get_pin_net(cid, "right")
			comp["meta"]["sch_pos"] = Vector2(pot_x, 260.0 + float(idx) * 140.0)
			comp["meta"]["sch_rot"] = 90 if (nl == "VCC" and nr == "GND") else 0
			comp["meta"].erase("_sch_auto_pos")
		x_cursor = pot_x + 140.0

	var two_pin_band_start_x := x_cursor
	var col_in_band := 0
	var band_y_offset := 0.0
	var placed_2pin_count := 0
	for key in group_order:
		if handled_series_loop:
			break
		var grp: Array = pair_groups[key]
		if group_order.size() > 5 and col_in_band >= 5:
			col_in_band = 0
			x_cursor = two_pin_band_start_x
			band_y_offset += 200.0
		if grp.size() > 1:
			var count := grp.size()
			var step_y := 100.0 if count <= 2 else (85.0 if count == 3 else 70.0)
			var start_y := center_y + band_y_offset - float(count - 1) * (step_y * 0.5)
			for idx in range(count):
				var cid: String = grp[idx]
				var comp: Dictionary = circuit.components[cid]
				var p0: String = comp["pins"][0]
				var p1: String = comp["pins"][1]
				var d0: int = net_depth.get(circuit.get_pin_net(cid, p0), 50)
				var d1: int = net_depth.get(circuit.get_pin_net(cid, p1), 50)
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 60.0, start_y + float(idx) * step_y)
				comp["meta"]["sch_rot"] = 0 if d0 <= d1 else 180
				comp["meta"].erase("_sch_auto_pos")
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

			if (n1 == "GND" and n0 != "VCC") or (n0 == "GND" and n1 != "VCC"):
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 40.0, 260.0 + band_y_offset)
				comp["meta"]["sch_rot"] = 90 if n1 == "GND" else 270
				x_cursor += 150.0
			elif (n0 == "VCC" and n1 == "GND") or (n1 == "VCC" and n0 == "GND"):
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 40.0, 260.0 + band_y_offset)
				comp["meta"]["sch_rot"] = 90 if n0 == "VCC" else 270
				x_cursor += 150.0
			else:
				var row_y := 160.0 if (placed_2pin_count % 2 == 0 or ics.is_empty()) else 200.0 + float(placed_2pin_count % 4) * 40.0
				if not ics.is_empty():
					row_y = 180.0 + float(placed_2pin_count % 4) * 60.0
				comp["meta"]["sch_pos"] = Vector2(x_cursor + 40.0, row_y + band_y_offset)
				comp["meta"]["sch_rot"] = 0 if d0 <= d1 else 180
				x_cursor += 160.0
			comp["meta"].erase("_sch_auto_pos")
		placed_2pin_count += 1
		col_in_band += 1

	# Position connected ICs (7-seg, LM741, LM324) cleanly with generous clearance
	if not ics.is_empty():
		var ic_start_x := maxf(x_cursor + 80.0, 540.0)
		if group_order.size() > 5:
			ic_start_x = two_pin_band_start_x + 5.0 * 160.0 + 100.0
		for idx in range(ics.size()):
			var cid: String = ics[idx]
			var col_i := idx / 2
			var row_i := idx % 2
			var ix := ic_start_x + float(col_i) * 240.0
			var iy := 260.0 + float(row_i) * 260.0
			circuit.components[cid]["meta"]["sch_pos"] = Vector2(ix, iy)
			circuit.components[cid]["meta"]["sch_rot"] = 0
			circuit.components[cid]["meta"].erase("_sch_auto_pos")

	# Ensure vcc_y and gnd_y clear every connected component and pin
	if not handled_series_loop:
		var min_top := vcc_y + 60.0
		var max_bot := gnd_y - 60.0
		for cid in sorted_cids:
			if cid in floating_cids:
				continue
			var r := _get_comp_body_rect(circuit.components[cid])
			min_top = minf(min_top, r.position.y)
			max_bot = maxf(max_bot, r.end.y)
			for pid in circuit.components[cid]["pins"]:
				var ppos := circuit.get_schematic_pin_pos(cid, pid)
				min_top = minf(min_top, ppos.y)
				max_bot = maxf(max_bot, ppos.y)
		vcc_y = minf(vcc_y, roundf((min_top - 60.0) / 20.0) * 20.0)
		gnd_y = maxf(gnd_y, roundf((max_bot + 60.0) / 20.0) * 20.0)

	# Position floating / bench components neatly below gnd_y without overlap
	var has_floating_ic := false
	for cid in floating_cids:
		if circuit.components[cid]["type"] in ["lm324", "lm741", "seven_seg"]:
			has_floating_ic = true
			break
	var float_x := 180.0
	var float_y := gnd_y + (120.0 if has_floating_ic else 60.0)
	for cid in floating_cids:
		var comp: Dictionary = circuit.components[cid]
		var is_ic: bool = comp["type"] in ["lm324", "lm741", "seven_seg"]
		if float_x > 960.0:
			float_x = 180.0
			float_y += 180.0 if has_floating_ic else 100.0
		comp["meta"]["sch_pos"] = Vector2(float_x, float_y)
		comp["meta"]["sch_rot"] = 0
		comp["meta"].erase("_sch_auto_pos")
		float_x += 180.0 if is_ic else 140.0

	# Route clean orthogonal Manhattan schematic wires without crossing foreign pins or wires
	var net_keys := circuit.nets.keys()
	net_keys.sort()
	var ordered_nets: Array[String] = []
	for special in ["VCC", "GND"]:
		if special in net_keys:
			ordered_nets.append(special)
	for nk in net_keys:
		if not (nk in ordered_nets):
			ordered_nets.append(nk)

	var obs := _build_routing_obstacles(circuit)
	var routed_segments: Array[Dictionary] = []
	var lane_idx := 0
	for nid in ordered_nets:
		var refs: Array = circuit.nets[nid]
		if refs.size() < 2:
			continue

		if nid == "VCC" or nid == "GND":
			var is_vcc: bool = (nid == "VCC")
			var rail_y := vcc_y if is_vcc else gnd_y
			var wcol := CircuitData.COLOR_VCC if is_vcc else CircuitData.COLOR_GND
			var trunk_x_min := BAT_X if has_battery else circuit.get_schematic_pin_pos(refs[0]["comp_id"], refs[0]["pin_id"]).x
			var trunk_x_max := trunk_x_min
			var drops: Array[Dictionary] = []
			for r_idx in range(refs.size()):
				var r: Dictionary = refs[r_idx]
				var p := circuit.get_schematic_pin_pos(r["comp_id"], r["pin_id"])
				var c_pos := Vector2(circuit.components[r["comp_id"]]["meta"].get("sch_pos", p))
				var x_drop := _choose_clear_vertical_x(p, c_pos, rail_y, nid, circuit, routed_segments, r_idx, obs)
				trunk_x_min = minf(trunk_x_min, x_drop)
				trunk_x_max = maxf(trunk_x_max, x_drop)
				drops.append({"p": p, "x_drop": x_drop})

			var rail_step := -20.0 if is_vcc else 20.0
			var rail_attempts := 0
			while rail_attempts < 60 and not _polyline_is_safe([Vector2(trunk_x_min, rail_y), Vector2(trunk_x_max, rail_y)], nid, circuit, routed_segments, true, obs):
				rail_y += rail_step
				rail_attempts += 1

			_commit_routed_wire([Vector2(trunk_x_min, rail_y), Vector2(trunk_x_max, rail_y)], wcol, nid, circuit, routed_segments)
			var extreme_y_by_x: Dictionary = {}
			for d_item in drops:
				var p: Vector2 = d_item["p"]
				var x_drop: float = d_item["x_drop"]
				if absf(x_drop - p.x) > 1.0:
					_commit_routed_wire([p, Vector2(x_drop, p.y)], wcol, nid, circuit, routed_segments)
				var xk := int(roundf(x_drop))
				if not extreme_y_by_x.has(xk):
					extreme_y_by_x[xk] = {"x": x_drop, "y": p.y}
				else:
					var cur_y := float(extreme_y_by_x[xk]["y"])
					if (is_vcc and p.y > cur_y) or (not is_vcc and p.y < cur_y):
						extreme_y_by_x[xk] = {"x": x_drop, "y": p.y}
			for xk in extreme_y_by_x:
				var px := float(extreme_y_by_x[xk]["x"])
				var py := float(extreme_y_by_x[xk]["y"])
				if absf(py - rail_y) > 1.0:
					_commit_routed_wire([Vector2(px, rail_y), Vector2(px, py)], wcol, nid, circuit, routed_segments)
		else:
			var wcol: Color = CircuitData.COLOR_FIECHAN if lane_idx == 0 else JUMPER_PALETTE[lane_idx % JUMPER_PALETTE.size()]
			lane_idx += 1
			var pin_entries: Array[Dictionary] = []
			for r in refs:
				var p := circuit.get_schematic_pin_pos(r["comp_id"], r["pin_id"])
				var c_pos := Vector2(circuit.components[r["comp_id"]]["meta"].get("sch_pos", p))
				pin_entries.append({"p": p, "c_pos": c_pos})
			if pin_entries.size() == 2:
				_route_two_point_net(
					pin_entries[0]["p"], pin_entries[0]["c_pos"],
					pin_entries[1]["p"], pin_entries[1]["c_pos"],
					nid, wcol, circuit, routed_segments, lane_idx, vcc_y, gnd_y, obs
				)
			else:
				var in_tree: Array[bool] = []
				in_tree.resize(pin_entries.size())
				in_tree[0] = true
				for step_i in range(pin_entries.size() - 1):
					var best_u := -1
					var best_v := -1
					var best_dist := INF
					for u in range(pin_entries.size()):
						if not in_tree[u]:
							continue
						var pu: Vector2 = pin_entries[u]["p"]
						for v in range(pin_entries.size()):
							if in_tree[v]:
								continue
							var pv: Vector2 = pin_entries[v]["p"]
							var d := absf(pu.x - pv.x) + absf(pu.y - pv.y)
							if d < best_dist:
								best_dist = d
								best_u = u
								best_v = v
					if best_u != -1 and best_v != -1:
						in_tree[best_v] = true
						_route_two_point_net(
							pin_entries[best_u]["p"], pin_entries[best_u]["c_pos"],
							pin_entries[best_v]["p"], pin_entries[best_v]["c_pos"],
							nid, wcol, circuit, routed_segments, lane_idx + step_i, vcc_y, gnd_y, obs
						)

	circuit.rebuild_nets_from_schematic()


static func _nudge_clear_x(target_x: float, circuit: CircuitData) -> float:
	var candidate := target_x
	for _attempt in range(12):
		var conflict := false
		for cid in circuit.components:
			var comp: Dictionary = circuit.components[cid]
			var pos: Vector2 = comp["meta"].get("sch_pos", Vector2.ZERO)
			var is_ic: bool = comp["type"] in ["lm324", "lm741", "seven_seg"]
			var margin := 74.0 if is_ic else 48.0
			if absf(pos.x - candidate) < margin:
				conflict = true
				break
			if is_ic and (absf((pos.x - 60.0) - candidate) < 12.0 or absf((pos.x + 60.0) - candidate) < 12.0):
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
			elif comp["type"] == "potentiometer" and infos.size() >= 2:
				var same_row := true
				var r0 := str(infos[0].get("row", ""))
				var min_c := int(infos[0].get("col", 0))
				var max_c := min_c
				for inf in infos:
					if str(inf.get("row", "")) != r0:
						same_row = false
						break
					min_c = mini(min_c, int(inf.get("col", 0)))
					max_c = maxi(max_c, int(inf.get("col", 0)))
				if same_row:
					_mark_row_span(occupied_span_cells, r0, min_c, max_c)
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
	var ic_col_cursor := 8
	var pot_col_cursor := 2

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
			var is_vin: bool = comp["meta"].get("is_vin", false)
			var h_pos: String = take_hole.call("rail_top_neg" if is_vin else "rail_top_pos")
			var h_neg: String = take_hole.call("rail_bot_neg" if is_vin else "rail_top_neg")
			comp["meta"]["proto_pins"] = {"pos": h_pos, "neg": h_neg}
			newly_placed_cids[cid] = true
		elif ctype in ["seven_seg", "lm324", "lm741"]:
			var placed_ic := _place_dip_ic_on_proto(comp, ic_col_cursor, occupied_holes, occupied_cols_top, occupied_span_cells)
			ic_col_cursor = int(placed_ic.get("next_col", ic_col_cursor + 8))
			newly_placed_cids[cid] = true
		elif ctype == "potentiometer":
			var placed_pot := _place_pot_on_proto(comp, pot_col_cursor, occupied_holes, occupied_cols_top, occupied_span_cells)
			pot_col_cursor = int(placed_pot.get("next_col", pot_col_cursor + 6))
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
		var is_ic := ctype in ["lm324", "lm741", "seven_seg"]
		var clear_x := 160.0 if is_ic else 110.0
		var clear_y := 170.0 if is_ic else 85.0
		var step_x := 180.0 if is_ic else 140.0
		var step_y := 190.0 if is_ic else 100.0
		var start_y := 220.0 if is_ic else 180.0
		for row in range(6):
			for col in range(8):
				var cand := Vector2(280.0 + float(col) * step_x, start_y + float(row) * step_y)
				var taken := false
				for p in occupied_positions:
					if absf(p.x - cand.x) < clear_x and absf(p.y - cand.y) < clear_y:
						taken = true
						break
				if not taken:
					occupied_positions.append(cand)
					return cand
		var fallback := Vector2(300.0, 240.0 + float(occupied_positions.size()) * 60.0)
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

	var cluster_net: Dictionary = {}
	for cid in circuit.components:
		for pid in circuit.components[cid]["pins"]:
			var pnet := circuit.get_pin_net(cid, pid)
			if pnet.is_empty():
				continue
			var ppos := circuit.get_schematic_pin_pos(cid, pid)
			for ci in range(clusters.size()):
				if clusters[ci].distance_to(ppos) <= 4.0:
					cluster_net[uf_find_idx.call(ci)] = pnet
					break

	var routed_segments: Array[Dictionary] = []
	for wi in range(circuit.sch_wires.size()):
		var pts: Array = circuit.sch_wires[wi].get("points", [])
		if pts.size() < 2:
			continue
		var c0: int = get_cluster.call(Vector2(pts[0]))
		var r0: int = uf_find_idx.call(c0)
		var wnet: String = cluster_net.get(r0, "__existing_%d" % wi)
		if wnet.begins_with("__existing_"):
			for cid in circuit.components:
				for pid in circuit.components[cid]["pins"]:
					var pnet := circuit.get_pin_net(cid, pid)
					if pnet.is_empty():
						continue
					var ppos := circuit.get_schematic_pin_pos(cid, pid)
					for j in range(pts.size() - 1):
						if CircuitData._point_on_segment(ppos, Vector2(pts[j]), Vector2(pts[j + 1]), 4.0):
							wnet = pnet
							break
					if not wnet.begins_with("__existing_"):
						break
				if not wnet.begins_with("__existing_"):
					break
		for j in range(pts.size() - 1):
			routed_segments.append({"a": Vector2(pts[j]), "b": Vector2(pts[j + 1]), "net": wnet})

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
		var anchor_cpos := Vector2(circuit.components[refs[0]["comp_id"]]["meta"].get("sch_pos", anchor_pt))
		var anchor_cluster: int = get_cluster.call(anchor_pt)
		for i in range(1, refs.size()):
			var pt := circuit.get_schematic_pin_pos(refs[i]["comp_id"], refs[i]["pin_id"])
			var pt_cpos := Vector2(circuit.components[refs[i]["comp_id"]]["meta"].get("sch_pos", pt))
			var pt_cluster: int = get_cluster.call(pt)
			if uf_find_idx.call(pt_cluster) == uf_find_idx.call(anchor_cluster):
				continue
			if nid == "VCC" or nid == "GND":
				var rail_y := 100.0 if nid == "VCC" else 420.0
				var x1 := _choose_clear_vertical_x(anchor_pt, anchor_cpos, rail_y, nid, circuit, routed_segments, i)
				var x2 := _choose_clear_vertical_x(pt, pt_cpos, rail_y, nid, circuit, routed_segments, i + 1)
				var pts_pw: Array[Vector2] = [anchor_pt]
				if absf(x1 - anchor_pt.x) > 1.0:
					pts_pw.append(Vector2(x1, anchor_pt.y))
				pts_pw.append(Vector2(x1, rail_y))
				pts_pw.append(Vector2(x2, rail_y))
				if absf(x2 - pt.x) > 1.0:
					pts_pw.append(Vector2(x2, pt.y))
				pts_pw.append(pt)
				if _polyline_is_safe(pts_pw, nid, circuit, routed_segments, true):
					_commit_routed_wire(pts_pw, wcol, nid, circuit, routed_segments)
				else:
					_route_two_point_net(anchor_pt, anchor_cpos, pt, pt_cpos, nid, wcol, circuit, routed_segments, lane_idx + i)
			else:
				_route_two_point_net(anchor_pt, anchor_cpos, pt, pt_cpos, nid, wcol, circuit, routed_segments, lane_idx + i)
			uf_union_idx.call(anchor_cluster, pt_cluster)
