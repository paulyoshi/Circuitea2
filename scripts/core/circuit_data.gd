class_name CircuitData
extends RefCounted

const COLOR_FIECHAN := Color(0.22, 0.71, 1.0, 1.0) # #38b6ff
const COLOR_BG := Color(0.96, 0.96, 0.97, 1.0)
const COLOR_INK := Color(0.12, 0.15, 0.22, 1.0)
const COLOR_VCC := Color(0.88, 0.22, 0.22, 1.0)
const COLOR_GND := Color(0.15, 0.18, 0.24, 1.0)

const LED_COLORS := {
	"red": Color(0.95, 0.22, 0.24, 1.0),
	"green": Color(0.18, 0.80, 0.38, 1.0),
	"blue": Color(0.20, 0.55, 0.98, 1.0),
	"yellow": Color(0.96, 0.78, 0.16, 1.0),
}

const SEVEN_SEG_PINS: Array[String] = [
	"g", "f", "com_top", "a", "b",
	"e", "d", "com_bot", "c", "dp"
]

var components: Dictionary = {} # id -> Dictionary
var nets: Dictionary = {}       # net_id -> Array[Dictionary{comp_id, pin_id}]
var pin_to_net: Dictionary = {} # "comp_id:pin_id" -> net_id
var proto_wires: Array[Dictionary] = [] # {id, from, to, color, elbow}
var sch_wires: Array[Dictionary] = []   # {id, points: Array[Vector2], color}
var sch_junctions: Array[Vector2] = []
var sch_nodes: Array[Dictionary] = []   # {id, name, pos}

var _next_comp_num: Dictionary = {}
var _next_wire_num: int = 1
var _next_node_num: int = 1
var short_circuit_flag: bool = false
var sim_vin: float = 6.0
var sim_p1_kohm: float = 1.0
var last_node_voltages: Dictionary = {}


func clear() -> void:
	components.clear()
	nets.clear()
	pin_to_net.clear()
	proto_wires.clear()
	sch_wires.clear()
	sch_junctions.clear()
	sch_nodes.clear()
	_next_comp_num.clear()
	_next_wire_num = 1
	_next_node_num = 1
	short_circuit_flag = false


func duplicate_data() -> CircuitData:
	var copy := CircuitData.new()
	copy.components = components.duplicate(true)
	copy.nets = nets.duplicate(true)
	copy.pin_to_net = pin_to_net.duplicate(true)
	copy.proto_wires = proto_wires.duplicate(true)
	copy.sch_wires = sch_wires.duplicate(true)
	copy.sch_junctions = sch_junctions.duplicate()
	copy.sch_nodes = sch_nodes.duplicate(true)
	copy._next_comp_num = _next_comp_num.duplicate(true)
	copy._next_wire_num = _next_wire_num
	copy._next_node_num = _next_node_num
	copy.short_circuit_flag = short_circuit_flag
	copy.sim_vin = sim_vin
	copy.sim_p1_kohm = sim_p1_kohm
	return copy


static func get_pins_for_type(comp_type: String) -> Array[String]:
	match comp_type:
		"battery":
			return ["pos", "neg"]
		"gnd":
			return ["gnd"]
		"resistor":
			return ["a", "b"]
		"led":
			return ["anode", "cathode"]
		"seven_seg":
			return SEVEN_SEG_PINS.duplicate()
		"lm324":
			return ["p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8", "p9", "p10", "p11", "p12", "p13", "p14"]
		"lm741":
			return ["p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8"]
		"potentiometer":
			return ["left", "wiper", "right"]
		"capacitor":
			return ["a", "b"]
		"electrolytic_cap":
			return ["pos", "neg"]
		"diode":
			return ["anode", "cathode"]
	return []


static func get_prefix_for_type(comp_type: String) -> String:
	match comp_type:
		"battery":
			return "V"
		"gnd":
			return "GND"
		"resistor":
			return "R"
		"led", "diode":
			return "D"
		"seven_seg":
			return "U"
		"lm324", "lm741":
			return "IC"
		"potentiometer":
			return "P"
		"capacitor", "electrolytic_cap":
			return "C"
	return "X"


static func get_default_value(comp_type: String) -> String:
	match comp_type:
		"battery":
			return "5V"
		"gnd":
			return "0V"
		"resistor":
			return "220 Ω"
		"led":
			return "Rojo"
		"seven_seg":
			return "5161AS"
		"lm324":
			return "LM324"
		"lm741":
			return "LM741"
		"potentiometer":
			return "10 kΩ"
		"capacitor":
			return "100 nF"
		"electrolytic_cap":
			return "100 µF"
		"diode":
			return "1N4148"
	return ""


const RESISTOR_DIGIT_COLORS: Array[Color] = [
	Color(0.10, 0.10, 0.12, 1.0), # 0 Negro
	Color(0.48, 0.24, 0.10, 1.0), # 1 Café
	Color(0.88, 0.16, 0.16, 1.0), # 2 Rojo
	Color(0.95, 0.48, 0.10, 1.0), # 3 Naranja
	Color(0.95, 0.82, 0.12, 1.0), # 4 Amarillo
	Color(0.16, 0.68, 0.28, 1.0), # 5 Verde
	Color(0.18, 0.44, 0.88, 1.0), # 6 Azul
	Color(0.56, 0.24, 0.78, 1.0), # 7 Violeta
	Color(0.52, 0.55, 0.60, 1.0), # 8 Gris
	Color(0.95, 0.96, 0.98, 1.0), # 9 Blanco
]

const RESISTOR_DIGIT_NAMES: Array[String] = [
	"Negro (0)", "Café (1)", "Rojo (2)", "Naranja (3)", "Amarillo (4)",
	"Verde (5)", "Azul (6)", "Violeta (7)", "Gris (8)", "Blanco (9)"
]

const RESISTOR_MULT_ITEMS: Array[Dictionary] = [
	{"name": "Plata (×0.01)", "mult": 0.01, "color": Color(0.75, 0.78, 0.82, 1.0)},
	{"name": "Dorado (×0.1)", "mult": 0.1, "color": Color(0.84, 0.68, 0.16, 1.0)},
	{"name": "Negro (×1)", "mult": 1.0, "color": Color(0.10, 0.10, 0.12, 1.0)},
	{"name": "Café (×10)", "mult": 10.0, "color": Color(0.48, 0.24, 0.10, 1.0)},
	{"name": "Rojo (×100)", "mult": 100.0, "color": Color(0.88, 0.16, 0.16, 1.0)},
	{"name": "Naranja (×1k)", "mult": 1000.0, "color": Color(0.95, 0.48, 0.10, 1.0)},
	{"name": "Amarillo (×10k)", "mult": 10000.0, "color": Color(0.95, 0.82, 0.12, 1.0)},
	{"name": "Verde (×100k)", "mult": 100000.0, "color": Color(0.16, 0.68, 0.28, 1.0)},
	{"name": "Azul (×1M)", "mult": 1000000.0, "color": Color(0.18, 0.44, 0.88, 1.0)},
	{"name": "Violeta (×10M)", "mult": 10000000.0, "color": Color(0.56, 0.24, 0.78, 1.0)},
	{"name": "Gris (×100M)", "mult": 100000000.0, "color": Color(0.52, 0.55, 0.60, 1.0)},
	{"name": "Blanco (×1G)", "mult": 1000000000.0, "color": Color(0.95, 0.96, 0.98, 1.0)},
]

const RESISTOR_TOL_ITEMS: Array[Dictionary] = [
	{"name": "Dorado (±5%)", "color": Color(0.84, 0.68, 0.16, 1.0)},
	{"name": "Plata (±10%)", "color": Color(0.75, 0.78, 0.82, 1.0)},
	{"name": "Café (±1%)", "color": Color(0.48, 0.24, 0.10, 1.0)},
	{"name": "Rojo (±2%)", "color": Color(0.88, 0.16, 0.16, 1.0)},
]


static func parse_resistor_ohms(val: String) -> float:
	var s := val.strip_edges().replace(",", ".")
	var mult := 1.0
	if "µ" in s or "uΩ" in s or "uOhm" in s:
		mult = 1e-6
	elif "mΩ" in s or "mOhm" in s:
		mult = 1e-3
	elif "G" in s:
		mult = 1e9
	elif "M" in s:
		mult = 1e6
	elif "k" in s or "K" in s:
		mult = 1e3
	var num_str := ""
	for ch in s:
		if (ch >= "0" and ch <= "9") or ch == ".":
			num_str += ch
	var num := float(num_str) if not num_str.is_empty() else 220.0
	return maxf(num * mult, 0.0)


static func format_resistor_ohms(ohms: float) -> String:
	if ohms <= 0.0:
		return "0 Ω"
	var unit := "Ω"
	var scaled := ohms
	if ohms < 1e-3:
		unit = "µΩ"
		scaled = ohms * 1e6
	elif ohms < 1.0:
		unit = "mΩ"
		scaled = ohms * 1e3
	elif ohms >= 1e9:
		unit = "GΩ"
		scaled = ohms / 1e9
	elif ohms >= 1e6:
		unit = "MΩ"
		scaled = ohms / 1e6
	elif ohms >= 1e3:
		unit = "kΩ"
		scaled = ohms / 1e3
	var rounded := snappedf(scaled, 0.01)
	if is_equal_approx(rounded, roundf(rounded)):
		return "%d %s" % [int(roundf(rounded)), unit]
	var txt := ("%.2f" % rounded).rstrip("0").rstrip(".")
	return "%s %s" % [txt, unit]


static func compute_resistor_band_indices(ohms: float) -> Array[int]:
	if ohms <= 0.0:
		return [0, 0, 2, 0]
	var best_b1 := 2
	var best_b2 := 2
	var best_m := 2
	var best_err := INF
	for m_idx in range(RESISTOR_MULT_ITEMS.size()):
		var mult: float = RESISTOR_MULT_ITEMS[m_idx]["mult"]
		var sig := roundi(ohms / mult)
		if sig >= 10 and sig <= 99:
			var err := absf(float(sig) * mult - ohms)
			if err < best_err:
				best_err = err
				best_b1 = sig / 10
				best_b2 = sig % 10
				best_m = m_idx
	if best_err == INF:
		# Handle values < 0.1 Ω or > 99 GΩ gracefully
		var exp_val := int(floor(log(ohms) / log(10.0))) - 1
		var m_clamped := clampi(exp_val + 2, 0, RESISTOR_MULT_ITEMS.size() - 1)
		var mult: float = RESISTOR_MULT_ITEMS[m_clamped]["mult"]
		var sig := clampi(roundi(ohms / mult), 0, 99)
		best_b1 = sig / 10
		best_b2 = sig % 10
		best_m = m_clamped
	return [best_b1, best_b2, best_m, 0]


static func get_resistor_band_colors(val: String, meta: Dictionary = {}) -> Array[Color]:
	var idxs: Array[int] = []
	if meta.has("resistor_bands") and meta["resistor_bands"] is Array and meta["resistor_bands"].size() >= 4:
		for v in meta["resistor_bands"]:
			idxs.append(int(v))
	else:
		idxs = compute_resistor_band_indices(parse_resistor_ohms(val))
	var b1 := clampi(idxs[0], 0, RESISTOR_DIGIT_COLORS.size() - 1)
	var b2 := clampi(idxs[1], 0, RESISTOR_DIGIT_COLORS.size() - 1)
	var bm := clampi(idxs[2], 0, RESISTOR_MULT_ITEMS.size() - 1)
	var bt := clampi(idxs[3], 0, RESISTOR_TOL_ITEMS.size() - 1)
	return [
		RESISTOR_DIGIT_COLORS[b1],
		RESISTOR_DIGIT_COLORS[b2],
		RESISTOR_MULT_ITEMS[bm]["color"],
		RESISTOR_TOL_ITEMS[bt]["color"],
	]


func generate_comp_id(comp_type: String) -> String:
	var prefix := get_prefix_for_type(comp_type)
	var n: int = _next_comp_num.get(prefix, 1)
	var cid := "%s%d" % [prefix, n]
	while components.has(cid):
		n += 1
		cid = "%s%d" % [prefix, n]
	_next_comp_num[prefix] = n + 1
	return cid


func add_component(comp_type: String, value: String = "", comp_id: String = "", meta: Dictionary = {}) -> String:
	var cid := comp_id if not comp_id.is_empty() else generate_comp_id(comp_type)
	var val := value if not value.is_empty() else get_default_value(comp_type)
	var m := meta.duplicate(true)
	if not m.has("proto_pins"):
		m["proto_pins"] = {}
	if not m.has("sch_pos"):
		m["sch_pos"] = Vector2(300, 240)
		m["_sch_auto_pos"] = true
	if not m.has("sch_rot"):
		m["sch_rot"] = 0
	if comp_type == "led" and not m.has("led_color"):
		m["led_color"] = "red"
	components[cid] = {
		"id": cid,
		"type": comp_type,
		"value": val,
		"pins": get_pins_for_type(comp_type),
		"meta": m,
	}
	return cid


func remove_component(comp_id: String) -> void:
	components.erase(comp_id)


func add_proto_wire(from_hole: String, to_hole: String, color: Color = Color(0.20, 0.56, 0.92, 1.0), elbow: int = 0, lane: float = NAN, waypoints: Array = []) -> String:
	var wid := "PW%d" % _next_wire_num
	_next_wire_num += 1
	var entry := {
		"id": wid,
		"from": from_hole,
		"to": to_hole,
		"color": color,
		"elbow": elbow,
	}
	if not is_nan(lane):
		entry["lane"] = lane
	if waypoints.size() >= 2:
		var wp_vecs: Array[Vector2] = []
		for p in waypoints:
			wp_vecs.append(Vector2(p))
		entry["waypoints"] = wp_vecs
	proto_wires.append(entry)
	return wid


func add_sch_wire(points: Array, color: Color = COLOR_INK) -> String:
	var wid := "SW%d" % _next_wire_num
	_next_wire_num += 1
	var vec_pts: Array[Vector2] = []
	for p in points:
		vec_pts.append(Vector2(p))
	sch_wires.append({
		"id": wid,
		"points": vec_pts,
		"color": color,
	})
	return wid


static func pin_key(comp_id: String, pin_id: String) -> String:
	return "%s:%s" % [comp_id, pin_id]


func add_sch_node(pos: Vector2, node_name: String = "", node_id: String = "") -> Dictionary:
	var nid := node_id
	if nid.is_empty():
		nid = "node_%d" % _next_node_num
		_next_node_num += 1
	elif nid.begins_with("node_"):
		var suffix := nid.substr(5)
		if suffix.is_valid_int():
			_next_node_num = maxi(_next_node_num, int(suffix) + 1)
	var final_name := node_name.strip_edges()
	if final_name.is_empty():
		var idx := 1
		while true:
			var cand := "N%d" % idx
			var used := false
			for existing in sch_nodes:
				if str(existing.get("name", "")) == cand:
					used = true
					break
			if not used:
				final_name = cand
				break
			idx += 1
	var entry := {
		"id": nid,
		"name": final_name,
		"pos": pos,
	}
	sch_nodes.append(entry)
	return entry


func get_sch_node(node_id: String) -> Dictionary:
	for n in sch_nodes:
		if str(n.get("id", "")) == node_id:
			return n
	return {}


func remove_sch_node(node_id: String) -> void:
	for i in range(sch_nodes.size() - 1, -1, -1):
		if str(sch_nodes[i].get("id", "")) == node_id:
			sch_nodes.remove_at(i)
			return


func rename_sch_node(node_id: String, new_name: String) -> void:
	var trimmed := new_name.strip_edges()
	if trimmed.is_empty():
		return
	for n in sch_nodes:
		if str(n.get("id", "")) == node_id:
			n["name"] = trimmed
			return


func get_pin_net(comp_id: String, pin_id: String) -> String:
	return pin_to_net.get(pin_key(comp_id, pin_id), "")


func get_schematic_pin_offsets(comp_type: String) -> Dictionary:
	match comp_type:
		"battery":
			return {"pos": Vector2(0, -40), "neg": Vector2(0, 40)}
		"gnd":
			return {"gnd": Vector2(0, -20)}
		"resistor":
			return {"a": Vector2(-40, 0), "b": Vector2(40, 0)}
		"led":
			return {"anode": Vector2(-40, 0), "cathode": Vector2(40, 0)}
		"diode":
			return {"anode": Vector2(-40, 0), "cathode": Vector2(40, 0)}
		"capacitor":
			return {"a": Vector2(-40, 0), "b": Vector2(40, 0)}
		"electrolytic_cap":
			return {"pos": Vector2(-40, 0), "neg": Vector2(40, 0)}
		"seven_seg":
			return {
				"a": Vector2(-60, -60),
				"b": Vector2(-60, -40),
				"c": Vector2(-60, -20),
				"d": Vector2(-60, 0),
				"e": Vector2(-60, 20),
				"f": Vector2(-60, 40),
				"g": Vector2(-60, 60),
				"dp": Vector2(60, -20),
				"com_top": Vector2(60, 40),
				"com_bot": Vector2(60, 60),
			}
		"potentiometer":
			return {
				"left": Vector2(-40, 0),
				"wiper": Vector2(0, -40),
				"right": Vector2(40, 0),
			}
		"lm741":
			return {
				"p1": Vector2(-60, -40),
				"p2": Vector2(-60, -20),
				"p3": Vector2(-60, 0),
				"p4": Vector2(-60, 20),
				"p8": Vector2(60, -40),
				"p7": Vector2(60, -20),
				"p6": Vector2(60, 0),
				"p5": Vector2(60, 20),
			}
		"lm324":
			return {
				"p1": Vector2(-60, -60),
				"p2": Vector2(-60, -40),
				"p3": Vector2(-60, -20),
				"p4": Vector2(-60, 0),
				"p5": Vector2(-60, 20),
				"p6": Vector2(-60, 40),
				"p7": Vector2(-60, 60),
				"p14": Vector2(60, -60),
				"p13": Vector2(60, -40),
				"p12": Vector2(60, -20),
				"p11": Vector2(60, 0),
				"p10": Vector2(60, 20),
				"p9": Vector2(60, 40),
				"p8": Vector2(60, 60),
			}
	return {}


func get_schematic_pin_pos(comp_id: String, pin_id: String) -> Vector2:
	if not components.has(comp_id):
		return Vector2.ZERO
	var comp: Dictionary = components[comp_id]
	var meta: Dictionary = comp.get("meta", {})
	var base: Vector2 = meta.get("sch_pos", Vector2.ZERO)
	var rot_deg: int = int(meta.get("sch_rot", 0))
	var offsets := get_schematic_pin_offsets(comp["type"])
	var off: Vector2 = offsets.get(pin_id, Vector2.ZERO)
	var rad := deg_to_rad(float(rot_deg))
	var rotated := off.rotated(rad)
	return Vector2(roundf(base.x + rotated.x), roundf(base.y + rotated.y))


# --- Union-Find Helpers ---
func _uf_find(parent: Dictionary, x: String) -> String:
	var curr := x
	while parent.get(curr, curr) != curr:
		parent[curr] = parent.get(parent[curr], parent[curr])
		curr = parent[curr]
	return curr


func _uf_union(parent: Dictionary, a: String, b: String) -> void:
	if a.is_empty() or b.is_empty():
		return
	if not parent.has(a):
		parent[a] = a
	if not parent.has(b):
		parent[b] = b
	var ra := _uf_find(parent, a)
	var rb := _uf_find(parent, b)
	if ra != rb:
		parent[rb] = ra


func rebuild_nets_from_proto() -> void:
	nets.clear()
	pin_to_net.clear()
	short_circuit_flag = false

	var parent: Dictionary = {}
	for w in proto_wires:
		var b1 := ProtoLayout.get_bus_id(w["from"])
		var b2 := ProtoLayout.get_bus_id(w["to"])
		if not b1.is_empty() and not b2.is_empty():
			_uf_union(parent, b1, b2)

	# Tie 7-segment internal common cathode pins (com_top and com_bot are internally connected)
	for cid in components:
		var comp: Dictionary = components[cid]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		for pin_id in comp["pins"]:
			var hid: String = pp.get(pin_id, "")
			if not hid.is_empty():
				var bus := ProtoLayout.get_bus_id(hid)
				if not bus.is_empty() and not parent.has(bus):
					parent[bus] = bus
		if comp["type"] == "seven_seg":
			var h_top: String = pp.get("com_top", "")
			var h_bot: String = pp.get("com_bot", "")
			if not h_top.is_empty() and not h_bot.is_empty():
				_uf_union(parent, ProtoLayout.get_bus_id(h_top), ProtoLayout.get_bus_id(h_bot))

	# Map each connected component pin to its UF root
	var root_to_refs: Dictionary = {}
	var vcc_root := ""
	var pos_vcc_root := ""
	var fallback_vcc_root := ""
	var gnd_root := ""
	var bat_pin_roots: Dictionary = {}

	var sorted_cids := components.keys()
	sorted_cids.sort()
	for cid in sorted_cids:
		var comp: Dictionary = components[cid]
		var pp: Dictionary = comp["meta"].get("proto_pins", {})
		for pin_id in comp["pins"]:
			var hid: String = pp.get(pin_id, "")
			var token := ""
			if not hid.is_empty():
				token = ProtoLayout.get_bus_id(hid)
			if token.is_empty():
				token = "unconnected_%s_%s" % [cid, pin_id]
			if not parent.has(token):
				parent[token] = token
			var root := _uf_find(parent, token)
			if comp["type"] == "battery":
				if not bat_pin_roots.has(cid):
					bat_pin_roots[cid] = {}
				bat_pin_roots[cid][pin_id] = root
				if pin_id == "pos" and not comp["meta"].get("is_vin", false):
					if fallback_vcc_root.is_empty():
						fallback_vcc_root = root
					if parse_voltage(str(comp.get("value", "5V")), 5.0) > 0.0 and pos_vcc_root.is_empty():
						pos_vcc_root = root
				elif pin_id == "neg" and gnd_root.is_empty():
					gnd_root = root
			if not root_to_refs.has(root):
				root_to_refs[root] = []
			root_to_refs[root].append({"comp_id": cid, "pin_id": pin_id})

	vcc_root = pos_vcc_root if not pos_vcc_root.is_empty() else fallback_vcc_root
	_finalize_nets_from_roots(root_to_refs, vcc_root, gnd_root, bat_pin_roots)


static func _point_on_segment(p: Vector2, a: Vector2, b: Vector2, tol: float = 3.0) -> bool:
	if p.x < minf(a.x, b.x) - tol or p.x > maxf(a.x, b.x) + tol:
		return false
	if p.y < minf(a.y, b.y) - tol or p.y > maxf(a.y, b.y) + tol:
		return false
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.01:
		return p.distance_to(a) <= tol
	var cross := absf(ab.cross(p - a))
	return (cross / sqrt(len_sq)) <= tol


static func _segments_intersect_ortho(a1: Vector2, a2: Vector2, b1: Vector2, b2: Vector2) -> bool:
	# Checks endpoint touch or T-junction (does NOT treat pure crossing without junction as connected unless endpoint touches!)
	return (
		_point_on_segment(a1, b1, b2)
		or _point_on_segment(a2, b1, b2)
		or _point_on_segment(b1, a1, a2)
		or _point_on_segment(b2, a1, a2)
	)


func rebuild_nets_from_schematic() -> void:
	nets.clear()
	pin_to_net.clear()
	short_circuit_flag = false
	sch_junctions.clear()

	var parent: Dictionary = {}
	var segments: Array[Dictionary] = [] # {token, a, b}

	for i in range(sch_wires.size()):
		var w: Dictionary = sch_wires[i]
		var pts: Array = w.get("points", [])
		var tok := "w_%d" % i
		parent[tok] = tok
		for j in range(pts.size() - 1):
			segments.append({"token": tok, "a": Vector2(pts[j]), "b": Vector2(pts[j + 1])})

	# Connect touching wire segments (endpoints or T-junctions)
	var junction_counts: Dictionary = {}
	for i in range(segments.size()):
		for j in range(i + 1, segments.size()):
			var s1: Dictionary = segments[i]
			var s2: Dictionary = segments[j]
			if s1["token"] != s2["token"]:
				if _segments_intersect_ortho(s1["a"], s1["b"], s2["a"], s2["b"]):
					_uf_union(parent, s1["token"], s2["token"])
					# Detect T-junction visual dot
					for pt in [s1["a"], s1["b"]]:
						if _point_on_segment(pt, s2["a"], s2["b"]) and pt.distance_to(s2["a"]) > 3.0 and pt.distance_to(s2["b"]) > 3.0:
							junction_counts[pt] = true
					for pt in [s2["a"], s2["b"]]:
						if _point_on_segment(pt, s1["a"], s1["b"]) and pt.distance_to(s1["a"]) > 3.0 and pt.distance_to(s1["b"]) > 3.0:
							junction_counts[pt] = true

	# Also record explicit junctions where >= 3 segment endpoints meet
	var endpoint_deg: Dictionary = {}
	for s in segments:
		var ka := Vector2(roundf(s["a"].x), roundf(s["a"].y))
		var kb := Vector2(roundf(s["b"].x), roundf(s["b"].y))
		endpoint_deg[ka] = endpoint_deg.get(ka, 0) + 1
		endpoint_deg[kb] = endpoint_deg.get(kb, 0) + 1
	for k in endpoint_deg:
		if endpoint_deg[k] >= 3:
			junction_counts[k] = true
	for k in junction_counts:
		sch_junctions.append(k)

	# Connect component pins
	var sorted_cids := components.keys()
	sorted_cids.sort()
	var pin_positions: Array[Dictionary] = []
	for cid in sorted_cids:
		var comp: Dictionary = components[cid]
		for pin_id in comp["pins"]:
			var ppos := get_schematic_pin_pos(cid, pin_id)
			var ptok := "p_%s_%s" % [cid, pin_id]
			parent[ptok] = ptok
			pin_positions.append({"cid": cid, "pin": pin_id, "pos": ppos, "tok": ptok})
			for seg in segments:
				if _point_on_segment(ppos, seg["a"], seg["b"]):
					_uf_union(parent, ptok, seg["token"])

	# Pin-to-pin direct touch
	for i in range(pin_positions.size()):
		for j in range(i + 1, pin_positions.size()):
			if pin_positions[i]["pos"].distance_to(pin_positions[j]["pos"]) <= 4.0:
				_uf_union(parent, pin_positions[i]["tok"], pin_positions[j]["tok"])

	# Connect named schematic nodes (sch_nodes) to wires, pins, and same-named nodes
	var name_to_first_node_tok: Dictionary = {}
	for n in sch_nodes:
		var nid := str(n.get("id", ""))
		var npos := Vector2(n.get("pos", Vector2.ZERO))
		var nname := str(n.get("name", "")).strip_edges()
		var ntok := "n_%s" % nid
		parent[ntok] = ntok
		for seg in segments:
			if _point_on_segment(npos, seg["a"], seg["b"]):
				_uf_union(parent, ntok, seg["token"])
		for item in pin_positions:
			if npos.distance_to(item["pos"]) <= 4.0:
				_uf_union(parent, ntok, item["tok"])
		if not nname.is_empty():
			if name_to_first_node_tok.has(nname):
				_uf_union(parent, ntok, name_to_first_node_tok[nname])
			else:
				name_to_first_node_tok[nname] = ntok

	# Tie 7-segment internal common pins and global GND symbols
	var first_gnd_tok := ""
	var first_bat_neg_tok := ""
	for cid in sorted_cids:
		if components[cid]["type"] == "seven_seg":
			_uf_union(parent, "p_%s_com_top" % cid, "p_%s_com_bot" % cid)
		elif components[cid]["type"] == "gnd":
			var gtok := "p_%s_gnd" % cid
			if first_gnd_tok.is_empty():
				first_gnd_tok = gtok
			else:
				_uf_union(parent, first_gnd_tok, gtok)
		elif components[cid]["type"] == "battery" and first_bat_neg_tok.is_empty():
			first_bat_neg_tok = "p_%s_neg" % cid
	if not first_gnd_tok.is_empty() and not first_bat_neg_tok.is_empty():
		_uf_union(parent, first_bat_neg_tok, first_gnd_tok)

	var root_to_refs: Dictionary = {}
	var vcc_root := ""
	var pos_vcc_root := ""
	var fallback_vcc_root := ""
	var gnd_root := ""
	var bat_pin_roots: Dictionary = {}
	for item in pin_positions:
		var root := _uf_find(parent, item["tok"])
		var comp: Dictionary = components[item["cid"]]
		if comp["type"] == "battery":
			if not bat_pin_roots.has(item["cid"]):
				bat_pin_roots[item["cid"]] = {}
			bat_pin_roots[item["cid"]][item["pin"]] = root
			if item["pin"] == "pos" and not comp["meta"].get("is_vin", false):
				if fallback_vcc_root.is_empty():
					fallback_vcc_root = root
				if parse_voltage(str(comp.get("value", "5V")), 5.0) > 0.0 and pos_vcc_root.is_empty():
					pos_vcc_root = root
			elif item["pin"] == "neg" and gnd_root.is_empty():
				gnd_root = root
		elif comp["type"] == "gnd" and gnd_root.is_empty():
			gnd_root = root
		if not root_to_refs.has(root):
			root_to_refs[root] = []
		root_to_refs[root].append({"comp_id": item["cid"], "pin_id": item["pin"]})

	var root_to_custom_name: Dictionary = {}
	for n in sch_nodes:
		var ntok := "n_%s" % str(n.get("id", ""))
		var nname := str(n.get("name", "")).strip_edges()
		if parent.has(ntok) and not nname.is_empty():
			var nroot := _uf_find(parent, ntok)
			if not root_to_custom_name.has(nroot):
				root_to_custom_name[nroot] = nname
			if nname == "VCC" and vcc_root.is_empty():
				vcc_root = nroot
			elif nname == "GND" and gnd_root.is_empty():
				gnd_root = nroot

	vcc_root = pos_vcc_root if not pos_vcc_root.is_empty() else fallback_vcc_root
	if vcc_root.is_empty():
		for n in sch_nodes:
			if str(n.get("name", "")).strip_edges() == "VCC":
				vcc_root = _uf_find(parent, "n_%s" % str(n.get("id", "")))
				break
	_finalize_nets_from_roots(root_to_refs, vcc_root, gnd_root, bat_pin_roots, root_to_custom_name)


func _finalize_nets_from_roots(root_to_refs: Dictionary, vcc_root: String, gnd_root: String, bat_pin_roots: Dictionary = {}, root_to_custom_name: Dictionary = {}) -> void:
	if not vcc_root.is_empty() and vcc_root == gnd_root:
		short_circuit_flag = true
	if not short_circuit_flag:
		for cid in bat_pin_roots:
			var roots_dict: Dictionary = bat_pin_roots[cid]
			var rp: String = roots_dict.get("pos", "")
			var rn: String = roots_dict.get("neg", "")
			if not rp.is_empty() and rp == rn:
				var bv := parse_voltage(str(components[cid].get("value", "5V")), 5.0)
				if absf(bv) > 1e-9:
					short_circuit_flag = true
					break

	var net_idx := 1
	var roots := root_to_refs.keys()
	roots.sort()
	for root in roots:
		var refs: Array = root_to_refs[root]
		var is_power: bool = (root == vcc_root and not vcc_root.is_empty()) or (root == gnd_root and not gnd_root.is_empty())
		# Do not create a named net for a single isolated pin that isn't connected to anything else
		if not is_power and refs.size() < 2:
			continue
		var net_name := ""
		if root == vcc_root and not vcc_root.is_empty():
			net_name = "VCC"
		elif root == gnd_root and not gnd_root.is_empty():
			net_name = "GND"
		elif root_to_custom_name.has(root):
			var cand := str(root_to_custom_name[root])
			if not nets.has(cand):
				net_name = cand
		if net_name.is_empty():
			while nets.has("N%d" % net_idx):
				net_idx += 1
			net_name = "N%d" % net_idx
			net_idx += 1
		nets[net_name] = refs
		for r in refs:
			pin_to_net[pin_key(r["comp_id"], r["pin_id"])] = net_name


func is_component_floating(comp_id: String) -> bool:
	if not components.has(comp_id):
		return true
	var comp: Dictionary = components[comp_id]
	if comp["type"] == "battery":
		return false
	var connected_pins := 0
	for p in comp["pins"]:
		var nid := get_pin_net(comp_id, p)
		if not nid.is_empty():
			connected_pins += 1
	# A component is floating if none of its pins (or fewer than 2 pins for 2-pin components) are connected in a circuit net
	if comp["pins"].size() == 2:
		return connected_pins < 2
	return connected_pins == 0


func get_bus_net_map() -> Dictionary:
	var bus_net: Dictionary = {}
	var parent: Dictionary = {}
	for w in proto_wires:
		var b1 := ProtoLayout.get_bus_id(w["from"])
		var b2 := ProtoLayout.get_bus_id(w["to"])
		if not b1.is_empty() and not b2.is_empty():
			_uf_union(parent, b1, b2)

	for cid in components:
		var pp: Dictionary = components[cid]["meta"].get("proto_pins", {})
		for pin_id in components[cid]["pins"]:
			var hid: String = pp.get(pin_id, "")
			if not hid.is_empty():
				var bus := ProtoLayout.get_bus_id(hid)
				var net_id := get_pin_net(cid, pin_id)
				if not bus.is_empty() and not net_id.is_empty():
					var root := _uf_find(parent, bus)
					bus_net[root] = net_id

	var result: Dictionary = {}
	for bus in ProtoLayout.get_all_bus_ids():
		var root := _uf_find(parent, bus)
		if bus_net.has(root):
			result[bus] = bus_net[root]
	return result


# --- Non-SPICE Topological Circuit Evaluation ---
func evaluate_topology() -> Dictionary:
	var res := {
		"short_circuit": short_circuit_flag,
		"lit_leds": [] as Array[String],
		"overcurrent_leds": [] as Array[String],
		"reversed_leds": [] as Array[String],
		"lit_segments": {} as Dictionary, # comp_id -> Array[String]
		"active_nets": [] as Array[String],
		"warnings": [] as Array[String],
		"has_power": nets.has("VCC") and nets.has("GND"),
	}

	if short_circuit_flag:
		res["warnings"].append("¡Cortocircuito directo entre + (VCC) y - (GND)!")
		return res

	if not res["has_power"]:
		return res

	var battery_count := 0
	var has_seven_seg := false
	for cid in components:
		var ct: String = components[cid]["type"]
		if ct == "battery":
			battery_count += 1
		elif ct == "seven_seg":
			has_seven_seg = true

	for cid in components:
		if components[cid]["type"] in ["lm324", "lm741", "potentiometer"]:
			return _evaluate_analog_comparators(res)
	if battery_count >= 2 and not has_seven_seg:
		return _evaluate_analog_comparators(res)

	var main_bat_v := 5.0
	var main_bat_val_str := "5V"
	for cid in components:
		var comp: Dictionary = components[cid]
		if comp["type"] == "battery" and not comp["meta"].get("is_vin", false):
			if get_pin_net(cid, "pos") == "VCC":
				main_bat_val_str = str(comp.get("value", "5V"))
				main_bat_v = parse_voltage(main_bat_val_str, 5.0)
				break

	if absf(main_bat_v) < 1e-9:
		res["active_nets"] = ["VCC", "GND"]
		res["warnings"].append("La fuente está en 0V (sin diferencia de potencial).")
		return res

	var hi_net := "VCC" if main_bat_v > 0.0 else "GND"
	var lo_net := "GND" if main_bat_v > 0.0 else "VCC"

	# Build directed topological adjacency:
	# Resistor edge: undirected with cost 1 (has resistance)
	# LED edge: directed anode -> cathode with cost 0 (zero-resistance check)
	# 7-seg segment edge: directed seg_pin -> com with cost 0
	var adj: Dictionary = {}
	for nid in nets:
		adj[nid] = []

	for cid in components:
		var comp: Dictionary = components[cid]
		var t: String = comp["type"]
		if t == "resistor":
			var na := get_pin_net(cid, "a")
			var nb := get_pin_net(cid, "b")
			if not na.is_empty() and not nb.is_empty() and na != nb:
				adj[na].append({"to": nb, "res": 1, "cid": cid, "type": "resistor"})
				adj[nb].append({"to": na, "res": 1, "cid": cid, "type": "resistor"})
		elif t == "led" or t == "diode":
			var na := get_pin_net(cid, "anode")
			var nc := get_pin_net(cid, "cathode")
			if not na.is_empty() and not nc.is_empty() and na != nc:
				adj[na].append({"to": nc, "res": 0, "cid": cid, "type": t})
		elif t == "seven_seg":
			var ncom := get_pin_net(cid, "com_top")
			if ncom.is_empty():
				ncom = get_pin_net(cid, "com_bot")
			if not ncom.is_empty():
				for seg in ["a", "b", "c", "d", "e", "f", "g", "dp"]:
					var ns := get_pin_net(cid, seg)
					if not ns.is_empty() and ns != ncom:
						adj[ns].append({"to": ncom, "res": 0, "cid": cid, "type": "seg", "seg": seg})

	# BFS / Reachability from high rail (tracking min_res_from_hi) and backward reachability to low rail (min_res_to_lo)
	var dist_vcc := _min_res_bfs(hi_net, adj, false)
	var rev_adj: Dictionary = {}
	for u in adj:
		rev_adj[u] = []
	for u in adj:
		for e in adj[u]:
			rev_adj[e["to"]].append({"to": u, "res": e["res"], "cid": e["cid"], "type": e["type"]})
	var dist_gnd := _min_res_bfs(lo_net, rev_adj, false)

	var active_set: Dictionary = {"VCC": true, "GND": true}
	for nid in nets:
		if dist_vcc.has(nid) and dist_gnd.has(nid):
			active_set[nid] = true
	for k in active_set:
		res["active_nets"].append(k)

	var has_led_threshold := absf(main_bat_v) >= 1.6

	# Evaluate LEDs
	for cid in components:
		var comp: Dictionary = components[cid]
		if comp["type"] == "led":
			var na := get_pin_net(cid, "anode")
			var nc := get_pin_net(cid, "cathode")
			if na.is_empty() or nc.is_empty() or na == nc:
				continue
			if dist_vcc.has(na) and dist_gnd.has(nc):
				if not has_led_threshold:
					res["warnings"].append("Voltaje insuficiente (%s) para encender el LED %s (mín. ~1.6 V)." % [main_bat_val_str, cid])
					continue
				var total_res: int = int(dist_vcc[na]) + int(dist_gnd[nc])
				res["lit_leds"].append(cid)
				if total_res == 0:
					res["overcurrent_leds"].append(cid)
					res["warnings"].append("El LED %s está conectado sin resistencia limitadora." % cid)
			elif dist_vcc.has(nc) and dist_gnd.has(na):
				res["reversed_leds"].append(cid)
				res["warnings"].append("El LED %s tiene la polaridad invertida (+ y - al revés)." % cid)
		elif comp["type"] == "diode":
			var na := get_pin_net(cid, "anode")
			var nc := get_pin_net(cid, "cathode")
			if not na.is_empty() and not nc.is_empty() and na != nc:
				if dist_vcc.has(nc) and dist_gnd.has(na):
					res["warnings"].append("El diodo %s está polarizado en inversa (bloqueando corriente)." % cid)
		elif comp["type"] == "electrolytic_cap":
			var npos := get_pin_net(cid, "pos")
			var nneg := get_pin_net(cid, "neg")
			if not npos.is_empty() and not nneg.is_empty() and npos != nneg:
				if dist_vcc.has(nneg) and dist_gnd.has(npos):
					res["warnings"].append("¡Atención! El capacitor electrolítico %s tiene la polaridad invertida (+ y - al revés)." % cid)
		elif comp["type"] == "seven_seg":
			if not has_led_threshold:
				continue
			var ncom := get_pin_net(cid, "com_top")
			if ncom.is_empty():
				ncom = get_pin_net(cid, "com_bot")
			if ncom.is_empty() or not dist_gnd.has(ncom):
				continue
			var lit_segs: Array[String] = []
			for seg in ["a", "b", "c", "d", "e", "f", "g", "dp"]:
				var ns := get_pin_net(cid, seg)
				if not ns.is_empty() and ns != ncom and dist_vcc.has(ns):
					lit_segs.append(seg)
			if not lit_segs.is_empty():
				res["lit_segments"][cid] = lit_segs

	return res


func _min_res_bfs(start_node: String, graph: Dictionary, _unused: bool) -> Dictionary:
	var best: Dictionary = {}
	if not graph.has(start_node):
		return best
	best[start_node] = 0
	var queue: Array[String] = [start_node]
	while not queue.is_empty():
		var u: String = queue.pop_front()
		var cu: int = int(best[u])
		for e in graph.get(u, []):
			var v: String = e["to"]
			var nv: int = cu + int(e["res"])
			if not best.has(v) or nv < int(best[v]):
				best[v] = nv
				if int(e["res"]) == 0:
					queue.push_front(v)
				else:
					queue.push_back(v)
	return best


func check_series_resistors() -> Dictionary:
	# Returns {valid: bool, pair: [id1, id2], shared_net: String, reason: String}
	var resistors: Array[String] = []
	for cid in components:
		if components[cid]["type"] == "resistor":
			resistors.append(cid)
	if resistors.size() < 2:
		return {"valid": false, "reason": "Se necesitan al menos 2 resistencias."}

	for i in range(resistors.size()):
		for j in range(i + 1, resistors.size()):
			var r1 := resistors[i]
			var r2 := resistors[j]
			var n1a := get_pin_net(r1, "a")
			var n1b := get_pin_net(r1, "b")
			var n2a := get_pin_net(r2, "a")
			var n2b := get_pin_net(r2, "b")
			if n1a.is_empty() or n1b.is_empty() or n2a.is_empty() or n2b.is_empty():
				continue
			if n1a == n1b or n2a == n2b:
				continue
			var shared := ""
			var end1 := ""
			var end2 := ""
			if n1b == n2a and n1a != n2b:
				shared = n1b; end1 = n1a; end2 = n2b
			elif n1b == n2b and n1a != n2a:
				shared = n1b; end1 = n1a; end2 = n2a
			elif n1a == n2a and n1b != n2b:
				shared = n1a; end1 = n1b; end2 = n2b
			elif n1a == n2b and n1b != n2a:
				shared = n1a; end1 = n1b; end2 = n2a
			if not shared.is_empty() and shared != "VCC" and shared != "GND":
				var deg: int = nets.get(shared, []).size()
				if deg == 2:
					return {
						"valid": true,
						"pair": [r1, r2],
						"shared_net": shared,
						"ends": [end1, end2],
						"reason": "Serie válida sin derivaciones en %s." % shared,
					}
	return {"valid": false, "reason": "Las resistencias deben unirse extremo con extremo en un nodo exclusivo sin ramificaciones."}


func check_parallel_resistors() -> Dictionary:
	var resistors: Array[String] = []
	for cid in components:
		if components[cid]["type"] == "resistor":
			resistors.append(cid)
	if resistors.size() < 2:
		return {"valid": false, "reason": "Se necesitan al menos 2 resistencias."}

	for i in range(resistors.size()):
		for j in range(i + 1, resistors.size()):
			var r1 := resistors[i]
			var r2 := resistors[j]
			var n1a := get_pin_net(r1, "a")
			var n1b := get_pin_net(r1, "b")
			var n2a := get_pin_net(r2, "a")
			var n2b := get_pin_net(r2, "b")
			if n1a.is_empty() or n1b.is_empty() or n2a.is_empty() or n2b.is_empty():
				continue
			if n1a == n1b or n2a == n2b:
				continue
			if (n1a == n2a and n1b == n2b) or (n1a == n2b and n1b == n2a):
				return {
					"valid": true,
					"pair": [r1, r2],
					"nets": [n1a, n1b],
					"reason": "Paralelo válido compartiendo los nodos %s y %s." % [n1a, n1b],
				}
	return {"valid": false, "reason": "Ambos extremos de las dos resistencias deben compartir los mismos dos nodos/columnas."}


static func build_preset(preset_name: String) -> CircuitData:
	var cd := CircuitData.new()
	match preset_name:
		"lesson2_led":
			cd.add_component("battery", "5V", "V1", {"sch_pos": Vector2(140, 260), "sch_rot": 0})
			cd.add_component("resistor", "220 Ω", "R1", {"sch_pos": Vector2(320, 120), "sch_rot": 0})
			cd.add_component("led", "Rojo", "D1", {"sch_pos": Vector2(520, 260), "sch_rot": 90, "led_color": "red"})
			cd.add_sch_wire([Vector2(140, 220), Vector2(140, 120), Vector2(280, 120)], COLOR_VCC)
			cd.add_sch_wire([Vector2(360, 120), Vector2(520, 120), Vector2(520, 220)], COLOR_FIECHAN)
			cd.add_sch_wire([Vector2(520, 300), Vector2(520, 400), Vector2(140, 400), Vector2(140, 300)], COLOR_GND)
			cd.rebuild_nets_from_schematic()
		"lesson3_series":
			cd.add_component("battery", "5V", "V1", {"sch_pos": Vector2(140, 260), "sch_rot": 0})
			cd.add_component("resistor", "220 Ω", "R1", {"sch_pos": Vector2(280, 120), "sch_rot": 0})
			cd.add_component("resistor", "330 Ω", "R2", {"sch_pos": Vector2(440, 120), "sch_rot": 0})
			cd.add_component("led", "Verde", "D1", {"sch_pos": Vector2(600, 260), "sch_rot": 90, "led_color": "green"})
			cd.add_sch_wire([Vector2(140, 220), Vector2(140, 120), Vector2(240, 120)], COLOR_VCC)
			cd.add_sch_wire([Vector2(320, 120), Vector2(400, 120)], COLOR_FIECHAN)
			cd.add_sch_wire([Vector2(480, 120), Vector2(600, 120), Vector2(600, 220)], Color(0.25, 0.72, 0.45, 1.0))
			cd.add_sch_wire([Vector2(600, 300), Vector2(600, 400), Vector2(140, 400), Vector2(140, 300)], COLOR_GND)
			cd.rebuild_nets_from_schematic()
		"lesson4_parallel":
			cd.add_component("battery", "5V", "V1", {"sch_pos": Vector2(140, 260), "sch_rot": 0})
			cd.add_component("resistor", "220 Ω", "R1", {"sch_pos": Vector2(360, 180), "sch_rot": 0})
			cd.add_component("resistor", "220 Ω", "R2", {"sch_pos": Vector2(360, 320), "sch_rot": 0})
			cd.add_component("led", "Azul", "D1", {"sch_pos": Vector2(580, 260), "sch_rot": 90, "led_color": "blue"})
			cd.add_sch_wire([Vector2(140, 220), Vector2(140, 120), Vector2(260, 120), Vector2(260, 320), Vector2(320, 320)], COLOR_VCC)
			cd.add_sch_wire([Vector2(260, 180), Vector2(320, 180)], COLOR_VCC)
			cd.add_sch_wire([Vector2(400, 180), Vector2(460, 180), Vector2(460, 320), Vector2(400, 320)], COLOR_FIECHAN)
			cd.add_sch_wire([Vector2(460, 220), Vector2(580, 220)], COLOR_FIECHAN)
			cd.add_sch_wire([Vector2(580, 300), Vector2(580, 400), Vector2(140, 400), Vector2(140, 300)], COLOR_GND)
			cd.rebuild_nets_from_schematic()
		"sandbox_7seg":
			cd.add_component("battery", "5V", "V1", {"sch_pos": Vector2(120, 260), "sch_rot": 0})
			cd.add_component("resistor", "220 Ω", "R1", {"sch_pos": Vector2(300, 160), "sch_rot": 0})
			cd.add_component("resistor", "220 Ω", "R2", {"sch_pos": Vector2(300, 220), "sch_rot": 0})
			cd.add_component("resistor", "220 Ω", "R3", {"sch_pos": Vector2(300, 280), "sch_rot": 0})
			cd.add_component("resistor", "220 Ω", "R4", {"sch_pos": Vector2(300, 340), "sch_rot": 0})
			cd.add_component("seven_seg", "5161AS", "U1", {"sch_pos": Vector2(540, 260), "sch_rot": 0})
			# Light segments a, e, f, g (letter F for FIE-CHAN!)
			cd.add_sch_wire([Vector2(120, 220), Vector2(120, 100), Vector2(220, 100), Vector2(220, 340), Vector2(260, 340)], COLOR_VCC)
			cd.add_sch_wire([Vector2(220, 160), Vector2(260, 160)], COLOR_VCC)
			cd.add_sch_wire([Vector2(220, 220), Vector2(260, 220)], COLOR_VCC)
			cd.add_sch_wire([Vector2(220, 280), Vector2(260, 280)], COLOR_VCC)
			cd.add_sch_wire([Vector2(340, 160), Vector2(440, 160), Vector2(440, 200), Vector2(480, 200)], COLOR_FIECHAN) # a
			cd.add_sch_wire([Vector2(340, 220), Vector2(420, 220), Vector2(420, 280), Vector2(480, 280)], COLOR_FIECHAN) # e
			cd.add_sch_wire([Vector2(340, 280), Vector2(400, 280), Vector2(400, 300), Vector2(480, 300)], COLOR_FIECHAN) # f
			cd.add_sch_wire([Vector2(340, 340), Vector2(420, 340), Vector2(420, 320), Vector2(480, 320)], COLOR_FIECHAN) # g
			cd.add_sch_wire([Vector2(600, 300), Vector2(640, 300), Vector2(640, 420), Vector2(120, 420), Vector2(120, 300)], COLOR_GND)
			cd.rebuild_nets_from_schematic()
	return cd


static func try_parse_voltage(val_str: String) -> Dictionary:
	var s := val_str.strip_edges().replace(",", ".")
	if s.ends_with("V") or s.ends_with("v"):
		s = s.substr(0, s.length() - 1).strip_edges()
	if s.begins_with("+"):
		s = s.substr(1).strip_edges()
	if s.is_empty() or not s.is_valid_float():
		return {"ok": false, "value": 0.0}
	var v := float(s)
	if is_nan(v) or not is_finite(v):
		return {"ok": false, "value": 0.0}
	return {"ok": true, "value": v}


static func parse_voltage(val_str: String, fallback: float = 5.0) -> float:
	var parsed := try_parse_voltage(val_str)
	return float(parsed["value"]) if bool(parsed["ok"]) else fallback


static func format_voltage(v: float) -> String:
	if is_nan(v) or not is_finite(v):
		return "5V"
	if absf(v) < 1e-12:
		return "0V"
	if absf(v) >= 1e9 or absf(v) < 1e-4:
		var sign_str := "-" if v < 0.0 else ""
		var av := absf(v)
		var exp10 := int(floor(log(av) / log(10.0)))
		var mant := av / pow(10.0, float(exp10))
		if mant >= 9.9995:
			mant /= 10.0
			exp10 += 1
		elif mant < 1.0:
			mant *= 10.0
			exp10 -= 1
		var mant_str := ("%.3f" % mant).rstrip("0").rstrip(".")
		var exp_sign := "+" if exp10 >= 0 else "-"
		return "%s%se%s%dV" % [sign_str, mant_str, exp_sign, abs(exp10)]
	if absf(v - roundf(v)) < 1e-9 and absf(v) < 1e9:
		return "%dV" % int(roundf(v))
	var s := ("%.4f" % v).rstrip("0").rstrip(".")
	if s == "-0" or s.is_empty():
		s = "0"
	return s + "V"


func _parse_ohms(val_str: String) -> float:
	var s := val_str.to_lower().strip_edges()
	var mult := 1.0
	if "k" in s:
		mult = 1000.0
	elif "m" in s and not "ma" in s:
		mult = 1000000.0
	var num_str := ""
	for i in range(s.length()):
		var ch := s[i]
		if (ch >= "0" and ch <= "9") or ch == ".":
			num_str += ch
	var v := float(num_str) if not num_str.is_empty() else 1000.0
	return maxf(1.0, v * mult)


func _evaluate_analog_comparators(res: Dictionary) -> Dictionary:
	var v_supply := 5.0
	var has_v_supply := false
	var fixed_v: Dictionary = {"GND": 0.0}
	var sorted_cids := components.keys()
	sorted_cids.sort()
	for _pass in range(2):
		for cid in sorted_cids:
			var comp: Dictionary = components[cid]
			if comp["type"] != "battery":
				continue
			var np := get_pin_net(cid, "pos")
			var nn := get_pin_net(cid, "neg")
			if np.is_empty():
				continue
			if comp["meta"].get("is_vin", false) and str(comp.get("value", "")) != "-12V":
				fixed_v[np] = sim_vin
			else:
				var bv := parse_voltage(str(comp.get("value", "5V")), 5.0)
				if bv > 0.0 and not has_v_supply:
					v_supply = bv
					has_v_supply = true
				var v_ref := 0.0
				if not nn.is_empty() and fixed_v.has(nn):
					v_ref = float(fixed_v[nn])
				fixed_v[np] = v_ref + bv

	# Conductance edges for passive resistor/potentiometer network
	var g_edges: Dictionary = {} # net_id -> Array[{to, g}]
	for nid in nets:
		g_edges[nid] = []

	for cid in components:
		var comp: Dictionary = components[cid]
		var t: String = comp["type"]
		if t == "resistor":
			var na := get_pin_net(cid, "a")
			var nb := get_pin_net(cid, "b")
			if not na.is_empty() and not nb.is_empty() and na != nb:
				var g := 1.0 / _parse_ohms(comp.get("value", "1 kΩ"))
				g_edges[na].append({"to": nb, "g": g})
				g_edges[nb].append({"to": na, "g": g})
		elif t == "potentiometer":
			var nl := get_pin_net(cid, "left")
			var nw := get_pin_net(cid, "wiper")
			var nr := get_pin_net(cid, "right")
			var total_r := _parse_ohms(comp.get("value", "10 kΩ"))
			var ratio := clampf(sim_p1_kohm / 10.0, 0.005, 0.995)
			var r_bot := clampf(total_r * ratio, 50.0, total_r - 50.0)
			var r_top := maxf(50.0, total_r - r_bot)
			if not nl.is_empty() and not nw.is_empty() and nl != nw:
				var g1 := 1.0 / r_top
				g_edges[nl].append({"to": nw, "g": g1})
				g_edges[nw].append({"to": nl, "g": g1})
			if not nw.is_empty() and not nr.is_empty() and nw != nr:
				var g2 := 1.0 / r_bot
				g_edges[nw].append({"to": nr, "g": g2})
				g_edges[nr].append({"to": nw, "g": g2})

	# Gauss-Seidel nodal solver for passive divider & input network
	var node_v: Dictionary = {}
	for nid in nets:
		node_v[nid] = fixed_v.get(nid, v_supply * 0.5)

	for _iter in range(50):
		for nid in nets:
			if fixed_v.has(nid):
				node_v[nid] = fixed_v[nid]
				continue
			var sum_gv := 0.0
			var sum_g := 0.0
			for edge in g_edges.get(nid, []):
				sum_gv += edge["g"] * node_v.get(edge["to"], 0.0)
				sum_g += edge["g"]
			if sum_g > 0.0:
				node_v[nid] = sum_gv / sum_g

	# Evaluate LM324 and LM741 op-amp comparators
	var op_out_v: Dictionary = {} # net_id -> voltage
	var op_pairs := [
		["p1", "p2", "p3"],
		["p7", "p6", "p5"],
		["p8", "p9", "p10"],
		["p14", "p13", "p12"],
	]
	for cid in components:
		var comp: Dictionary = components[cid]
		if comp["type"] == "lm324":
			var n_vcc := get_pin_net(cid, "p4")
			var n_gnd := get_pin_net(cid, "p11")
			if not fixed_v.has(n_vcc) or not fixed_v.has(n_gnd):
				continue
			var v_hi: float = fixed_v[n_vcc]
			var v_lo: float = fixed_v[n_gnd]
			if v_hi <= v_lo:
				continue
			var vo_hi := maxf(v_lo, v_hi - 1.5)
			var vo_lo := minf(v_hi, v_lo + 1.5) if v_lo < -0.5 else v_lo
			for op in op_pairs:
				var n_out := get_pin_net(cid, op[0])
				var n_neg := get_pin_net(cid, op[1])
				var n_pos := get_pin_net(cid, op[2])
				if n_out.is_empty() or n_neg.is_empty() or n_pos.is_empty():
					continue
				var vp: float = node_v.get(n_pos, 0.0)
				var vn: float = node_v.get(n_neg, 0.0)
				var vo := vo_hi if (vp > vn) else vo_lo
				op_out_v[n_out] = vo
				fixed_v[n_out] = vo
				node_v[n_out] = vo
		elif comp["type"] == "lm741":
			var n_vcc := get_pin_net(cid, "p7")
			var n_gnd := get_pin_net(cid, "p4")
			if not fixed_v.has(n_vcc) or not fixed_v.has(n_gnd):
				continue
			var v_hi: float = fixed_v[n_vcc]
			var v_lo: float = fixed_v[n_gnd]
			if v_hi <= v_lo:
				continue
			var vo_hi := maxf(v_lo, v_hi - 1.5)
			var vo_lo := minf(v_hi, v_lo + 1.5) if v_lo < -0.5 else v_lo
			var n_out := get_pin_net(cid, "p6")
			var n_neg := get_pin_net(cid, "p2")
			var n_pos := get_pin_net(cid, "p3")
			if n_out.is_empty() or n_neg.is_empty() or n_pos.is_empty():
				continue
			var vp: float = node_v.get(n_pos, 0.0)
			var vn: float = node_v.get(n_neg, 0.0)
			var vo := vo_hi if (vp > vn) else vo_lo
			op_out_v[n_out] = vo
			fixed_v[n_out] = vo
			node_v[n_out] = vo

	# Propagate comparator output voltages through series LED resistors
	for _iter in range(25):
		for nid in nets:
			if fixed_v.has(nid):
				node_v[nid] = fixed_v[nid]
				continue
			var sum_gv := 0.0
			var sum_g := 0.0
			for edge in g_edges.get(nid, []):
				sum_gv += edge["g"] * node_v.get(edge["to"], 0.0)
				sum_g += edge["g"]
			if sum_g > 0.0:
				node_v[nid] = sum_gv / sum_g

	last_node_voltages = node_v.duplicate()

	# Check every LED's forward bias (Anode - Cathode >= 1.6 V)
	for cid in components:
		var comp: Dictionary = components[cid]
		if comp["type"] != "led":
			continue
		var na := get_pin_net(cid, "anode")
		var nc := get_pin_net(cid, "cathode")
		if na.is_empty() or nc.is_empty():
			continue
		var va: float = node_v.get(na, 0.0)
		var vc: float = node_v.get(nc, 0.0)
		if va - vc >= 1.6:
			res["lit_leds"].append(cid)
		elif vc - va >= 1.6:
			res["reversed_leds"].append(cid)

	var active_dict := {"VCC": true, "GND": true}
	for nid in fixed_v:
		active_dict[nid] = true
	res["active_nets"].clear()
	for nid in active_dict:
		res["active_nets"].append(nid)
	return res
