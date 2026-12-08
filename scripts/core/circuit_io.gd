extends RefCounted

const EXTENSION := ".krk"
const FORMAT_ID := "kirk_circuit"
const FORMAT_VERSION := 1


static func serialize_circuit(circuit: CircuitData, circuit_name: String = "Circuito") -> String:
	var comps_out: Dictionary = {}
	for cid in circuit.components:
		var c: Dictionary = circuit.components[cid]
		var meta_in: Dictionary = c.get("meta", {})
		var meta_out: Dictionary = {}
		for k in meta_in:
			var v = meta_in[k]
			if v is Vector2:
				meta_out[k] = {"__v2": [v.x, v.y]}
			elif v is Color:
				meta_out[k] = {"__col": v.to_html(true)}
			else:
				meta_out[k] = v
		comps_out[cid] = {
			"id": str(c.get("id", cid)),
			"type": str(c.get("type", "")),
			"value": str(c.get("value", "")),
			"pins": Array(c.get("pins", [])),
			"meta": meta_out,
		}

	var pw_out: Array = []
	for w in circuit.proto_wires:
		var entry := {
			"id": str(w.get("id", "")),
			"from": str(w.get("from", "")),
			"to": str(w.get("to", "")),
			"color": (w.get("color", CircuitData.COLOR_FIECHAN) as Color).to_html(true),
			"elbow": int(w.get("elbow", 0)),
		}
		if w.has("lane"):
			entry["lane"] = float(w["lane"])
		if w.has("waypoints") and w["waypoints"] is Array and w["waypoints"].size() >= 2:
			var wp_out: Array = []
			for pt in w["waypoints"]:
				var pv := Vector2(pt)
				wp_out.append([pv.x, pv.y])
			entry["waypoints"] = wp_out
		pw_out.append(entry)

	var sw_out: Array = []
	for w in circuit.sch_wires:
		var pts_out: Array = []
		for p in w.get("points", []):
			var pv := Vector2(p)
			pts_out.append([pv.x, pv.y])
		sw_out.append({
			"id": str(w.get("id", "")),
			"points": pts_out,
			"color": (w.get("color", CircuitData.COLOR_INK) as Color).to_html(true),
		})

	var sn_out: Array = []
	for n in circuit.sch_nodes:
		var np := Vector2(n.get("pos", Vector2.ZERO))
		sn_out.append({
			"id": str(n.get("id", "")),
			"name": str(n.get("name", "")),
			"pos": [np.x, np.y],
		})

	var payload := {
		"format": FORMAT_ID,
		"version": FORMAT_VERSION,
		"app": "Circuitea2",
		"name": circuit_name,
		"saved_at": Time.get_datetime_string_from_system(),
		"sim_vin": circuit.sim_vin,
		"sim_p1_kohm": circuit.sim_p1_kohm,
		"components": comps_out,
		"proto_wires": pw_out,
		"sch_wires": sw_out,
		"sch_nodes": sn_out,
	}
	return JSON.stringify(payload, "\t")


static func deserialize_circuit(json_text: String) -> Dictionary:
	# Returns {ok: bool, circuit: CircuitData, name: String, error: String}
	var parsed = JSON.parse_string(json_text)
	if parsed == null or not (parsed is Dictionary):
		return {"ok": false, "circuit": null, "name": "", "error": "El archivo .krk no tiene un formato JSON válido."}

	var data: Dictionary = parsed
	if data.has("format") and str(data["format"]) != FORMAT_ID:
		return {"ok": false, "circuit": null, "name": "", "error": "Formato no reconocido: %s" % str(data["format"])}

	var cd := CircuitData.new()
	cd.sim_vin = float(data.get("sim_vin", 6.0))
	cd.sim_p1_kohm = float(data.get("sim_p1_kohm", 5.0))

	var has_proto_data := false
	var has_sch_data := false

	var comps_in: Dictionary = data.get("components", {})
	for cid in comps_in:
		var c: Dictionary = comps_in[cid]
		var ctype := str(c.get("type", ""))
		var cval := str(c.get("value", ""))
		var meta_raw: Dictionary = c.get("meta", {})
		var meta_clean: Dictionary = {}
		for k in meta_raw:
			var v = meta_raw[k]
			if v is Dictionary and v.has("__v2"):
				var arr: Array = v["__v2"]
				if arr.size() >= 2:
					meta_clean[k] = Vector2(float(arr[0]), float(arr[1]))
			elif v is Dictionary and v.has("__col"):
				meta_clean[k] = Color.html(str(v["__col"]))
			else:
				meta_clean[k] = v
		var pp: Dictionary = meta_clean.get("proto_pins", {})
		if not pp.is_empty():
			has_proto_data = true
		if meta_clean.has("sch_pos"):
			has_sch_data = true
		cd.add_component(ctype, cval, str(cid), meta_clean)

	for w in data.get("proto_wires", []):
		if not (w is Dictionary):
			continue
		var col := Color.html(str(w.get("color", "#38b6ffff")))
		var lane := float(w["lane"]) if w.has("lane") else NAN
		var wp_in: Array = []
		if w.has("waypoints") and w["waypoints"] is Array:
			for pt in w["waypoints"]:
				if pt is Array and pt.size() >= 2:
					wp_in.append(Vector2(float(pt[0]), float(pt[1])))
		cd.add_proto_wire(str(w.get("from", "")), str(w.get("to", "")), col, int(w.get("elbow", 0)), lane, wp_in)
		has_proto_data = true

	for w in data.get("sch_wires", []):
		if not (w is Dictionary):
			continue
		var pts: Array = []
		for p in w.get("points", []):
			if p is Array and p.size() >= 2:
				pts.append(Vector2(float(p[0]), float(p[1])))
		if pts.size() >= 2:
			var col := Color.html(str(w.get("color", "#1f2638ff")))
			cd.add_sch_wire(pts, col)
			has_sch_data = true

	for n in data.get("sch_nodes", []):
		if not (n is Dictionary):
			continue
		var pos_arr = n.get("pos", [])
		if pos_arr is Array and pos_arr.size() >= 2:
			var npos := Vector2(float(pos_arr[0]), float(pos_arr[1]))
			cd.add_sch_node(npos, str(n.get("name", "")), str(n.get("id", "")))
			has_sch_data = true

	if has_proto_data:
		cd.rebuild_nets_from_proto()
		if not has_sch_data and cd.sch_wires.is_empty():
			CircuitConverter.proto_to_schematic(cd)
	elif has_sch_data:
		cd.rebuild_nets_from_schematic()
		CircuitConverter.schematic_to_proto(cd)

	return {
		"ok": true,
		"circuit": cd,
		"name": str(data.get("name", "Circuito")),
		"error": "",
	}


static func ensure_krk_extension(path: String) -> String:
	if path.begins_with("content://"):
		return path
	if not path.to_lower().ends_with(EXTENSION):
		return path + EXTENSION
	return path


static func save_to_path(circuit: CircuitData, path: String, circuit_name: String = "") -> Dictionary:
	var final_path := ensure_krk_extension(path)
	var cname := circuit_name
	if cname.is_empty():
		cname = final_path.get_file().get_basename()
	var text := serialize_circuit(circuit, cname)
	var f := FileAccess.open(final_path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "path": final_path, "error": "No se pudo guardar en '%s' (código %d)." % [final_path, FileAccess.get_open_error()]}
	f.store_string(text)
	f.close()
	return {"ok": true, "path": final_path, "error": ""}


static func load_from_path(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "circuit": null, "name": "", "error": "No se pudo abrir '%s' (código %d)." % [path, FileAccess.get_open_error()]}
	var text := f.get_as_text()
	f.close()
	return deserialize_circuit(text)


static func get_default_circuits_dir() -> String:
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if not docs.is_empty():
		var target := docs.path_join("Circuitea2")
		if DirAccess.make_dir_recursive_absolute(target) == OK:
			return target
		return docs
	var fallback := ProjectSettings.globalize_path("user://circuits")
	DirAccess.make_dir_recursive_absolute(fallback)
	return fallback


static func list_local_krk_files() -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var dirs: Array[String] = []
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if not docs.is_empty():
		dirs.append(docs.path_join("Circuitea2"))
		dirs.append(docs)
	var user_dir := ProjectSettings.globalize_path("user://circuits")
	if not (user_dir in dirs):
		dirs.append(user_dir)

	var seen: Dictionary = {}
	for dpath in dirs:
		var d := DirAccess.open(dpath)
		if d == null:
			continue
		d.list_dir_begin()
		var fname := d.get_next()
		while not fname.is_empty():
			if not d.current_is_dir() and fname.to_lower().ends_with(EXTENSION):
				var full := dpath.path_join(fname)
				if not seen.has(full):
					seen[full] = true
					results.append({"name": fname, "path": full})
			fname = d.get_next()
		d.list_dir_end()
	results.sort_custom(func(a, b): return str(a["name"]).to_lower() < str(b["name"]).to_lower())
	return results


static func supports_native_file_dialog() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)
