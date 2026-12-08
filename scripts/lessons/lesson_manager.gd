class_name LessonManager
extends RefCounted

enum LessonId {
	LESSON_1_ANATOMY = 0,
	LESSON_2_FIRST_BRIDGE = 1,
	LESSON_3_SERIES = 2,
	LESSON_4_PARALLEL = 3,
	SANDBOX = 4,
	LESSON_5_VOLTMETER = 5,
	LESSON_6_FUNC_GEN = 6,
}

var current_lesson: int = LessonId.LESSON_1_ANATOMY
var step_index: int = 0
var _l1_first_half: String = ""
var _completed_lessons: Dictionary = {}


func start_lesson(lesson_id: int) -> Dictionary:
	current_lesson = lesson_id
	step_index = 0
	_l1_first_half = ""

	match lesson_id:
		LessonId.LESSON_1_ANATOMY:
			var empty_cd := CircuitData.new()
			return {
				"circuit": empty_cd,
				"view_mode": "proto",
				"tool": "inspect",
				"allowed_tools": [],
				"show_internal_bars": false,
				"lines": [
					"[happy]¡Hola! Soy [b]FIE-CHAN[/b]. ¡Bienvenida y bienvenido a [color=#0084d6]Circuiteate 2[/color]!",
					"[think]Antes de armar circuitos, debemos descubrir el secreto oculto bajo el plástico de la [b]protoboard[/b].",
					"Toca cualquier orificio de la zona central ([b]filas A a J[/b]) para iluminar en [color=#0084d6]Azul Fiechan[/color] sus 5 pines metálicos conectados.",
				],
				"wait_for_advance": false,
			}

		LessonId.LESSON_2_FIRST_BRIDGE:
			var cd := CircuitData.new()
			cd.add_component("battery", "5V", "V1", {
				"proto_pins": {"pos": "rail_top_pos_02", "neg": "rail_top_neg_02"},
				"sch_pos": Vector2(140, 260),
				"sch_rot": 0,
			})
			cd.rebuild_nets_from_proto()
			CircuitConverter.proto_to_schematic(cd)
			return {
				"circuit": cd,
				"view_mode": "dual",
				"tool": "resistor",
				"allowed_tools": ["select", "wire", "battery", "resistor", "led", "delete"],
				"show_internal_bars": false,
				"lines": [
					"[happy]¡Lección 2: [b]El primer puente[/b]! Armaremos Fuente 5V + Resistencia + LED.",
					"[think]Regla de oro: conecta la pata de salida de la resistencia y el ánodo (+) del LED en la [b]misma columna de 5 pines[/b] para no desperdiciar jumpers.",
					"Arma el circuito en la protoboard (o presiona [b]Auto-Ejemplo[/b] y observa cómo se traduce entre [color=#0084d6]Esquemático ⇄ Proto[/color]).",
				],
				"wait_for_advance": false,
			}

		LessonId.LESSON_3_SERIES:
			var cd := CircuitData.build_preset("lesson3_series")
			CircuitConverter.schematic_to_proto(cd)
			return {
				"circuit": cd,
				"view_mode": "dual",
				"tool": "inspect",
				"allowed_tools": ["select", "wire", "battery", "resistor", "led", "delete"],
				"show_internal_bars": false,
				"lines": [
					"[think]Lección 3: [b]Resistencias en serie[/b]. La corriente pasa por R1 y luego entra directo a R2 sin nodos de derivación.",
					"Observa cómo en la protoboard la pata de salida de [b]R1[/b] comparte exactamente una columna exclusiva con la entrada de [b]R2[/b].",
					"[happy]¡Modifica el circuito o arma tus propias resistencias en serie y presiona [b]Verificar[/b] (o prueba convertir Esquemático ⇄ Proto)!",
				],
				"wait_for_advance": false,
			}

		LessonId.LESSON_4_PARALLEL:
			var cd := CircuitData.build_preset("lesson4_parallel")
			CircuitConverter.schematic_to_proto(cd)
			return {
				"circuit": cd,
				"view_mode": "dual",
				"tool": "inspect",
				"allowed_tools": ["select", "wire", "battery", "resistor", "led", "delete"],
				"show_internal_bars": false,
				"lines": [
					"[think]Lección 4: [b]Resistencias en paralelo[/b]. Aquí R1 y R2 conectan AMBOS extremos a los mismos dos buses o columnas.",
					"Mira la comparación: en el esquemático forman dos ramas paralelas, y en la protoboard comparten las mismas dos columnas verticales.",
					"[happy]Prueba mover o agregar otra resistencia en paralelo, o haz clic en las columnas para iluminar en [color=#0084d6]Azul Fiechan[/color] los nodos compartidos.",
				],
				"wait_for_advance": false,
			}

		LessonId.LESSON_5_VOLTMETER:
			var cd := _build_unicrom_voltmeter_preset()
			return {
				"circuit": cd,
				"view_mode": "proto",
				"tool": "select",
				"show_internal_bars": false,
				"lines": [
					"[happy]¡Aquí tienes el [b]Voltímetro de Barras (10 LEDs, 3×LM324)[/b] armado en la protoboard!",
					"Mueve el deslizador de [b]Potenciómetro P1 (0–12 V)[/b] arriba para ver encender los 10 LEDs (1 V por LED). Cada cable está separado en su propio carril para que lo copies fácil con cable rojo.",
				],
				"wait_for_advance": false,
			}
		LessonId.LESSON_6_FUNC_GEN:
			var cd := _build_func_gen_preset()
			return {
				"circuit": cd,
				"view_mode": "proto",
				"tool": "select",
				"show_internal_bars": false,
				"lines": [
					"[happy]¡Aquí tienes el [b]Generador de Funciones (1×LM324)[/b] armado en protoboard!",
					"Salidas: [b]Cuadrada[/b] en Pin 1 (col 10), [b]Triangular[/b] en Pin 7 (col 16), [b]Senoidal[/b] en Pin 8 (col 16 arriba) y [b]Salida regulada por P_amp[/b] en Pin 14 (col 10 arriba).",
				],
				"wait_for_advance": false,
			}

		_: # SANDBOX
			var cd := CircuitData.build_preset("lesson2_led")
			CircuitConverter.schematic_to_proto(cd)
			return {
				"circuit": cd,
				"view_mode": "dual",
				"tool": "inspect",
				"show_internal_bars": false,
				"lines": [
					"[happy]¡Bienvenido al [b]Modo Libre (Sandbox)[/b]! Usa la barra de herramientas para colocar Batería, Resistencias, LEDs, Display de 7 segmentos y Cables.",
					"Puedes construir en Esquemático o en Protoboard y usar los botones [color=#0084d6]Esquemático ➔ Proto[/color] o [color=#0084d6]Proto ➔ Esquemático[/color] al instante.",
				],
				"wait_for_advance": false,
			}


func get_example_preset_for_lesson() -> CircuitData:
	match current_lesson:
		LessonId.LESSON_1_ANATOMY:
			return CircuitData.new()
		LessonId.LESSON_2_FIRST_BRIDGE:
			var cd := CircuitData.build_preset("lesson2_led")
			CircuitConverter.schematic_to_proto(cd)
			return cd
		LessonId.LESSON_3_SERIES:
			var cd := CircuitData.build_preset("lesson3_series")
			CircuitConverter.schematic_to_proto(cd)
			return cd
		LessonId.LESSON_4_PARALLEL:
			var cd := CircuitData.build_preset("lesson4_parallel")
			CircuitConverter.schematic_to_proto(cd)
			return cd
		LessonId.LESSON_5_VOLTMETER:
			return _build_unicrom_voltmeter_preset()
		LessonId.LESSON_6_FUNC_GEN:
			return _build_func_gen_preset()
		_:
			var cd := CircuitData.build_preset("sandbox_7seg")
			CircuitConverter.schematic_to_proto(cd)
			return cd


func on_proto_hole_clicked(hole_id: String, _bus_id: String, _net_id: String) -> Dictionary:
	if current_lesson != LessonId.LESSON_1_ANATOMY:
		return {}

	var info := ProtoLayout.parse_hole(hole_id)
	if info.is_empty():
		return {}

	if step_index == 0 and info["kind"] == "strip":
		_l1_first_half = info["half"]
		step_index = 1
		var opposite := "F..J (abajo)" if _l1_first_half == "top" else "A..E (arriba)"
		return {
			"completed": false,
			"show_internal_bars": true,
			"dialogue": "[happy]¡Exacto! En la [b]Columna %d[/b] los 5 orificios verticales están unidos por un peine metálico.\n[think]Ahora toca un orificio del otro lado de la ranura central ([b]filas %s[/b]) para comprobar si están aislados." % [info["col"], opposite],
		}

	if step_index == 1 and info["kind"] == "strip":
		if info["half"] != _l1_first_half:
			step_index = 2
			return {
				"completed": false,
				"show_internal_bars": true,
				"dialogue": "[happy]¡Correcto! El canal central separa la mitad superior de la inferior (ideal para circuitos integrados y displays).\n[think]Para terminar: toca uno de los [b]rieles largos horizontales (+ o -)[/b] en los bordes.",
			}
		else:
			return {
				"completed": false,
				"dialogue": "[think]Ese orificio sigue en el mismo lado de la ranura central. ¡Prueba cruzar al otro lado del canal!",
			}

	if step_index == 2 and info["kind"] == "rail":
		step_index = 3
		_completed_lessons[LessonId.LESSON_1_ANATOMY] = true
		return {
			"completed": true,
			"show_internal_bars": true,
			"dialogue": "[happy]¡Lección 1 completada! Los rieles horizontales llevan [color=#d02222]+ (VCC)[/color] y [color=#2050c0]- (GND)[/color] a lo largo de toda la protoboard. ¡Ya puedes pasar a la Lección 2!",
		}

	return {}


func evaluate_circuit_feedback(circuit: CircuitData, explicit_verify: bool = false) -> Dictionary:
	var ev := circuit.evaluate_topology()

	if ev["short_circuit"]:
		return {
			"status": "error",
			"completed": false,
			"dialogue": "[sad]¡Cuidado! Hay un [b]cortocircuito[/b] directo entre + (VCC) y - (GND). Revisa tus cables o columnas compartidas.",
		}

	match current_lesson:
		LessonId.LESSON_1_ANATOMY:
			if explicit_verify:
				if _completed_lessons.get(LessonId.LESSON_1_ANATOMY, false):
					return {"status": "ok", "completed": true, "dialogue": "[happy]¡Lección 1 completada! Ya conoces peines verticales, canal central y rieles de alimentación."}
				return {"status": "hint", "completed": false, "dialogue": "[think]Toca primero una columna central, luego el lado opuesto de la ranura, y finalmente un riel lateral (+ o -)."}

		LessonId.LESSON_2_FIRST_BRIDGE:
			var lit: Array = ev["lit_leds"]
			var over: Array = ev["overcurrent_leds"]
			var rev: Array = ev["reversed_leds"]
			if not rev.is_empty():
				return {
					"status": "warn",
					"completed": false,
					"dialogue": "[sad]Tu LED está conectado al revés (ánodo + hacia GND). ¡Rótalo con la tecla [b]R[/b] o invierte su conexión!",
				}
			if not over.is_empty():
				return {
					"status": "warn",
					"completed": false,
					"dialogue": "[sad]¡Ese LED encendería sin resistencia y se quemaría! Conecta una [b]Resistencia[/b] en serie antes o después del LED.",
				}
			if not lit.is_empty():
				_completed_lessons[LessonId.LESSON_2_FIRST_BRIDGE] = true
				var shared_msg := _check_shared_column_res_led(circuit)
				if shared_msg:
					return {
						"status": "ok",
						"completed": true,
						"dialogue": "[happy]¡Excelente! Tu LED encendió protegido por la resistencia Y además compartieron la misma columna de 5 pines sin desperdiciar jumpers. ¡Lección 2 superada!",
					}
				return {
					"status": "ok",
					"completed": true,
					"dialogue": "[happy]¡Muy bien, el LED encendió! Consejo pro: también puedes insertar la resistencia y el LED en la misma columna de 5 pines para ahorrar un jumper.",
				}
			if explicit_verify:
				return {
					"status": "hint",
					"completed": false,
					"dialogue": "[think]Aún no se cierra el camino desde [color=#d02222]+ (VCC)[/color] → Resistencia → LED → [color=#2050c0]- (GND)[/color]. Usa cables o presiona [b]Auto-Ejemplo[/b].",
				}

		LessonId.LESSON_3_SERIES:
			var ser := circuit.check_series_resistors()
			if ser["valid"]:
				_completed_lessons[LessonId.LESSON_3_SERIES] = true
				return {
					"status": "ok",
					"completed": true,
					"dialogue": "[happy]¡Perfecto! %s La corriente fluye de forma consecutiva por una resistencia tras otra. ¡Lección 3 completada!" % ser["reason"],
				}
			elif explicit_verify:
				return {
					"status": "hint",
					"completed": false,
					"dialogue": "[think]%s" % ser["reason"],
				}

		LessonId.LESSON_4_PARALLEL:
			var par := circuit.check_parallel_resistors()
			if par["valid"]:
				_completed_lessons[LessonId.LESSON_4_PARALLEL] = true
				return {
					"status": "ok",
					"completed": true,
					"dialogue": "[happy]¡Genial! %s Ambos extremos coinciden en las mismas dos columnas, dividiendo la corriente en dos caminos. ¡Lección 4 completada!" % par["reason"],
				}
			elif explicit_verify:
				return {
					"status": "hint",
					"completed": false,
					"dialogue": "[think]%s" % par["reason"],
				}

		LessonId.SANDBOX:
			if not ev["reversed_leds"].is_empty():
				return {"status": "warn", "completed": false, "dialogue": "[think]Nota: uno de los LEDs tiene la polaridad invertida."}
			if not ev["overcurrent_leds"].is_empty():
				return {"status": "warn", "completed": false, "dialogue": "[sad]¡Atención! Hay un LED conectado directamente sin resistencia limitadora."}
			if not ev["lit_segments"].is_empty():
				return {"status": "ok", "completed": false, "dialogue": "[happy]¡El display de 7 segmentos está iluminando segmentos correctamente desde tu circuito!"}
			if not ev["lit_leds"].is_empty():
				return {"status": "ok", "completed": false, "dialogue": "[happy]¡Circuito válido! Todos los caminos topológicos desde VCC hasta GND están bien conectados."}
			if explicit_verify:
				return {"status": "hint", "completed": false, "dialogue": "[think]Conecta una fuente, componentes y cierra el lazo hacia GND para ver el circuito activo."}

	return {}


func _check_shared_column_res_led(circuit: CircuitData) -> bool:
	for r_id in circuit.components:
		if circuit.components[r_id]["type"] != "resistor":
			continue
		var r_pp: Dictionary = circuit.components[r_id]["meta"].get("proto_pins", {})
		for d_id in circuit.components:
			if circuit.components[d_id]["type"] != "led":
				continue
			var d_pp: Dictionary = circuit.components[d_id]["meta"].get("proto_pins", {})
			for rp in ["a", "b"]:
				var br := ProtoLayout.get_bus_id(r_pp.get(rp, ""))
				for dp in ["anode", "cathode"]:
					var bd := ProtoLayout.get_bus_id(d_pp.get(dp, ""))
					if not br.is_empty() and br == bd:
						return true
	return false


func _build_unicrom_voltmeter_preset() -> CircuitData:
	var cd := CircuitData.new()
	cd.sim_p1_kohm = 5.0 # 5.0 kOhm = 6.0 V en el cursor

	# UNA sola fuente principal +12V y GND en protoboard de 62 columnas
	cd.add_component("battery", "12V", "V1", {
		"proto_pins": {"pos": "rail_top_pos_01", "neg": "rail_top_neg_01"},
	})
	cd.add_proto_wire("rail_top_pos_62", "rail_bot_pos_62", CircuitData.COLOR_VCC, 1, 9.0)
	cd.add_proto_wire("rail_top_neg_62", "rail_bot_neg_62", CircuitData.COLOR_GND, 1, -9.0)

	# Tres integrados LM324 bien espaciados (IC1: 08..14, IC2: 18..24, IC3: 28..34)
	cd.add_component("lm324", "LM324", "IC1", {
		"proto_pins": {
			"p1": "col_08_F", "p2": "col_09_F", "p3": "col_10_F", "p4": "col_11_F",
			"p5": "col_12_F", "p6": "col_13_F", "p7": "col_14_F",
			"p8": "col_14_E", "p9": "col_13_E", "p10": "col_12_E", "p11": "col_11_E",
			"p12": "col_10_E", "p13": "col_09_E", "p14": "col_08_E",
		},
	})
	cd.add_component("lm324", "LM324", "IC2", {
		"proto_pins": {
			"p1": "col_18_F", "p2": "col_19_F", "p3": "col_20_F", "p4": "col_21_F",
			"p5": "col_22_F", "p6": "col_23_F", "p7": "col_24_F",
			"p8": "col_24_E", "p9": "col_23_E", "p10": "col_22_E", "p11": "col_21_E",
			"p12": "col_20_E", "p13": "col_19_E", "p14": "col_18_E",
		},
	})
	cd.add_component("lm324", "LM324", "IC3", {
		"proto_pins": {
			"p1": "col_28_F", "p2": "col_29_F", "p3": "col_30_F", "p4": "col_31_F",
			"p5": "col_32_F", "p6": "col_33_F", "p7": "col_34_F",
			"p8": "col_34_E", "p9": "col_33_E", "p10": "col_32_E", "p11": "col_31_E",
			"p12": "col_30_E", "p13": "col_29_E", "p14": "col_28_E",
		},
	})

	# 10 LEDs de barra (D1..D10 en cols pares 38..56): cables enrutados en carriles limpios debajo del riel inferior
	var led_specs := [
		["D1", "green", "RL1", 38, "col_34_F", 12.0],    # 1V (IC3b Out p7)
		["D2", "green", "RL2", 40, "col_28_F", -12.0],   # 2V (IC3a Out p1)
		["D3", "green", "RL3", 42, "col_18_E", -12.0],   # 3V (IC2d Out p14)
		["D4", "green", "RL4", 44, "col_24_E", 12.0],    # 4V (IC2c Out p8)
		["D5", "yellow", "RL5", 46, "col_24_F", 7.0],    # 5V (IC2b Out p7)
		["D6", "yellow", "RL6", 48, "col_18_F", -7.0],   # 6V (IC2a Out p1)
		["D7", "yellow", "RL7", 50, "col_08_E", -12.0],  # 7V (IC1d Out p14)
		["D8", "red", "RL8", 52, "col_14_E", 12.0],      # 8V (IC1c Out p8)
		["D9", "red", "RL9", 54, "col_14_F", 7.0],       # 9V (IC1b Out p7)
		["D10", "red", "RL10", 56, "col_08_F", -7.0],    # 10V (IC1a Out p1)
	]
	var wire_palette := {
		"green": Color(0.18, 0.68, 0.36, 1.0),
		"yellow": Color(0.86, 0.62, 0.12, 1.0),
		"red": CircuitData.COLOR_VCC,
	}
	for i in range(led_specs.size()):
		var spec: Array = led_specs[i]
		var led_id: String = spec[0]
		var lcol: String = spec[1]
		var res_id: String = spec[2]
		var col_num: int = spec[3]
		var op_out_hole: String = spec[4]
		var rise_dx: float = spec[5]
		var cs := "%02d" % col_num
		cd.add_component("led", lcol.capitalize(), led_id, {
			"led_color": lcol,
			"proto_pins": {"anode": "rail_top_pos_%s" % cs, "cathode": "col_%s_B" % cs},
		})
		cd.add_component("resistor", "1 kΩ", res_id, {
			"proto_pins": {"a": "col_%s_E" % cs, "b": "col_%s_F" % cs},
		})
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
		cd.add_proto_wire(start_hole, op_out_hole, w_color, 0, lane_y, wps)

	# Alimentación de IC1, IC2, IC3 (Pin 4 = +12V en riel inf., Pin 11 = GND en riel sup.)
	cd.add_proto_wire("col_11_J", "rail_bot_pos_11", CircuitData.COLOR_VCC, 1, 9.0)
	cd.add_proto_wire("col_11_D", "rail_top_neg_11", CircuitData.COLOR_GND, 1, 9.0)
	cd.add_proto_wire("col_21_J", "rail_bot_pos_21", CircuitData.COLOR_VCC, 1, 9.0)
	cd.add_proto_wire("col_21_D", "rail_top_neg_21", CircuitData.COLOR_GND, 1, 9.0)
	cd.add_proto_wire("col_31_J", "rail_bot_pos_31", CircuitData.COLOR_VCC, 1, 9.0)
	cd.add_proto_wire("col_31_D", "rail_top_neg_31", CircuitData.COLOR_GND, 1, 9.0)

	# Potenciómetro P1 (10 kΩ) de 5 cuadritos: cols 01, 03, 05 (left=+12V, wiper=Vin, right=GND)
	var vin_color := CircuitData.COLOR_VCC
	cd.add_component("potentiometer", "10 kΩ", "P1", {
		"proto_pins": {"left": "col_01_G", "wiper": "col_03_G", "right": "col_05_G"},
	})
	cd.add_proto_wire("col_01_H", "rail_bot_pos_01", CircuitData.COLOR_VCC, 1, -8.0)
	cd.add_proto_wire("col_05_H", "rail_bot_neg_05", CircuitData.COLOR_GND, 1, 8.0)

	# Bus común del cursor de P1 (col 03) a las 10 entradas In- (IC1: 09,13; IC2: 19,23; IC3: 29,33)
	cd.add_proto_wire("col_03_I", "col_09_I", vin_color, 0, -6.0)
	cd.add_proto_wire("col_09_J", "col_13_J", vin_color, 0, -6.0)
	cd.add_proto_wire("col_13_I", "col_19_I", vin_color, 0, -6.0)
	cd.add_proto_wire("col_19_J", "col_23_J", vin_color, 0, -6.0)
	cd.add_proto_wire("col_23_I", "col_29_I", vin_color, 0, -6.0)
	cd.add_proto_wire("col_29_J", "col_33_J", vin_color, 0, -6.0)
	cd.add_proto_wire("col_03_H", "col_03_C", vin_color, 1, -9.0)
	cd.add_proto_wire("col_03_D", "col_09_D", vin_color, 0, -6.0)
	cd.add_proto_wire("col_09_C", "col_13_C", vin_color, 0, -6.0)
	cd.add_proto_wire("col_13_D", "col_19_D", vin_color, 0, -6.0)
	cd.add_proto_wire("col_19_C", "col_23_C", vin_color, 0, -6.0)

	# Escalera de 12 resistencias de 1 kΩ de +12V a GND (1.0 V por escalón: 10V down to 1V)
	var ref_color := CircuitData.COLOR_GND
	cd.add_component("resistor", "1 kΩ", "R1", {"proto_pins": {"a": "rail_top_pos_04", "b": "col_04_A"}})   # 11V
	cd.add_component("resistor", "1 kΩ", "R2", {"proto_pins": {"a": "col_04_B", "b": "col_06_B"}})
	cd.add_proto_wire("col_06_D", "col_06_G", ref_color, 1, 9.0)
	cd.add_proto_wire("col_06_H", "col_10_H", ref_color, 0, 8.0)                                             # -> 10V (IC1a In+)
	cd.add_component("resistor", "1 kΩ", "R3", {"proto_pins": {"a": "col_10_G", "b": "col_12_G"}})          # -> 9V (IC1b In+)
	cd.add_proto_wire("col_12_H", "col_15_H", ref_color, 0, 8.0)
	cd.add_component("resistor", "1 kΩ", "R4", {"proto_pins": {"a": "col_15_G", "b": "col_15_D"}})          # cruza zanja
	cd.add_proto_wire("col_15_C", "col_12_C", ref_color, 0, -8.0)                                           # -> 8V (IC1c In+)
	cd.add_component("resistor", "1 kΩ", "R5", {"proto_pins": {"a": "col_12_A", "b": "col_10_A"}})          # -> 7V (IC1d In+)
	cd.add_proto_wire("col_10_B", "col_16_B", ref_color, 0, -10.0)
	cd.add_component("resistor", "1 kΩ", "R6", {"proto_pins": {"a": "col_16_D", "b": "col_16_G"}})          # cruza zanja
	cd.add_proto_wire("col_16_H", "col_20_H", ref_color, 0, 10.0)                                           # -> 6V (IC2a In+)
	cd.add_component("resistor", "1 kΩ", "R7", {"proto_pins": {"a": "col_20_G", "b": "col_22_G"}})          # -> 5V (IC2b In+)
	cd.add_component("resistor", "1 kΩ", "R8", {"proto_pins": {"a": "col_22_H", "b": "col_25_H"}})
	cd.add_proto_wire("col_25_G", "col_25_C", ref_color, 1, 9.0)
	cd.add_proto_wire("col_25_B", "col_22_B", ref_color, 0, -8.0)                                           # -> 4V (IC2c In+)
	cd.add_component("resistor", "1 kΩ", "R9", {"proto_pins": {"a": "col_22_A", "b": "col_20_A"}})          # -> 3V (IC2d In+)
	cd.add_proto_wire("col_20_B", "col_26_B", ref_color, 0, -10.0)
	cd.add_component("resistor", "1 kΩ", "R10", {"proto_pins": {"a": "col_26_D", "b": "col_26_G"}})         # cruza zanja
	cd.add_proto_wire("col_26_H", "col_30_H", ref_color, 0, 8.0)                                            # -> 2V (IC3a In+)
	cd.add_component("resistor", "1 kΩ", "R11", {"proto_pins": {"a": "col_30_G", "b": "col_32_G"}})         # -> 1V (IC3b In+)
	cd.add_component("resistor", "1 kΩ", "R12", {"proto_pins": {"a": "col_32_H", "b": "rail_bot_neg_32"}})  # 1V -> GND

	cd.rebuild_nets_from_proto()
	CircuitConverter.proto_to_schematic(cd)
	return cd


func _build_func_gen_preset() -> CircuitData:
	var cd := CircuitData.new()
	cd.sim_p1_kohm = 5.0

	# Fuente dual: +12V en riel superior (+), GND en riel superior (-), -12V en riel inferior (-)
	cd.add_component("battery", "12V", "V1", {
		"proto_pins": {"pos": "rail_top_pos_01", "neg": "rail_top_neg_01"},
	})
	cd.add_component("battery", "-12V", "V2", {
		"is_vin": true,
		"proto_pins": {"pos": "rail_top_neg_02", "neg": "rail_bot_neg_02"},
	})
	cd.add_proto_wire("rail_top_pos_36", "rail_bot_pos_36", CircuitData.COLOR_VCC, 1, 9.0)

	# 1x LM324 cruzando la zanja central (cols 14..20)
	cd.add_component("lm324", "LM324", "IC1", {
		"proto_pins": {
			"p1": "col_14_F", "p2": "col_15_F", "p3": "col_16_F", "p4": "col_17_F",
			"p5": "col_18_F", "p6": "col_19_F", "p7": "col_20_F",
			"p8": "col_20_E", "p9": "col_19_E", "p10": "col_18_E", "p11": "col_17_E",
			"p12": "col_16_E", "p13": "col_15_E", "p14": "col_14_E",
		},
	})
	# Alimentación ±12V sin cruzar por encima del chip: Pin 4 abajo a +12V, Pin 11 rodeando por col 11 a -12V
	cd.add_proto_wire("col_17_J", "rail_bot_pos_17", CircuitData.COLOR_VCC, 1, 9.0)
	cd.add_proto_wire("col_17_D", "rail_bot_neg_11", CircuitData.COLOR_GND, 0, -8.0)

	# Etapa A (IC1a): Schmitt Trigger -> Onda Cuadrada en Pin 1 (col 14_F)
	cd.add_proto_wire("col_15_G", "rail_top_neg_12", CircuitData.COLOR_GND, 0, -10.0) # p2 -> GND por col 12 libre
	cd.add_component("resistor", "22 kΩ", "R2", {"proto_pins": {"a": "col_14_G", "b": "col_16_G"}})
	cd.add_component("resistor", "10 kΩ", "R1", {"proto_pins": {"a": "col_20_H", "b": "col_16_H"}})

	# Etapa B (IC1b): Integrador -> P_freq de 100 kΩ (5 cuadritos: cols 03, 05, 07)
	cd.add_proto_wire("col_18_G", "rail_top_neg_21", CircuitData.COLOR_GND, 0, -10.0) # p5 -> GND por col 21 libre
	cd.add_component("resistor", "1 kΩ", "R_min", {"proto_pins": {"a": "col_14_I", "b": "col_07_I"}})
	cd.add_component("potentiometer", "100 kΩ", "P_freq", {
		"proto_pins": {"left": "col_03_G", "wiper": "col_05_G", "right": "col_07_G"},
	})
	cd.add_proto_wire("col_03_H", "col_05_H", CircuitData.COLOR_GND, 0, -6.0)
	cd.add_proto_wire("col_05_I", "col_19_I", CircuitData.COLOR_GND, 0, 14.0)
	cd.add_component("capacitor", "100 nF", "C1", {"proto_pins": {"a": "col_19_J", "b": "col_20_J"}})

	# Etapa C (IC1c): Filtro Sallen-Key -> Onda Senoidal en Pin 8 (col 20_E)
	cd.add_proto_wire("col_20_G", "col_23_G", CircuitData.COLOR_VCC, 0, -8.0)
	cd.add_proto_wire("col_23_F", "col_23_D", CircuitData.COLOR_VCC, 1, 9.0)
	cd.add_component("resistor", "10 kΩ", "R_f1", {"proto_pins": {"a": "col_23_C", "b": "col_27_C"}})
	cd.add_component("resistor", "10 kΩ", "R_f2", {"proto_pins": {"a": "col_27_D", "b": "col_18_D"}})
	cd.add_component("capacitor", "22 nF", "C_f1", {"proto_pins": {"a": "col_27_B", "b": "col_20_B"}})
	cd.add_component("capacitor", "10 nF", "C_f2", {"proto_pins": {"a": "col_18_A", "b": "rail_top_neg_18"}})
	cd.add_proto_wire("col_19_C", "col_20_C", CircuitData.COLOR_VCC, 0, -8.0)

	# Etapa D (IC1d): P_amp de 10 kΩ (5 cuadritos: cols 29, 31, 33) + Buffer -> Salida Pin 14 (col 14_E)
	cd.add_component("potentiometer", "10 kΩ", "P_amp", {
		"proto_pins": {"left": "col_29_C", "wiper": "col_31_C", "right": "col_33_C"},
	})
	cd.add_proto_wire("col_20_A", "col_29_A", CircuitData.COLOR_VCC, 0, -10.0)
	cd.add_proto_wire("col_33_A", "rail_top_neg_33", CircuitData.COLOR_GND, 1, 8.0)
	cd.add_proto_wire("col_31_B", "col_16_B", CircuitData.COLOR_VCC, 0, -18.0)
	cd.add_proto_wire("col_15_D", "col_14_D", CircuitData.COLOR_VCC, 0, -8.0)

	cd.rebuild_nets_from_proto()
	CircuitConverter.proto_to_schematic(cd)
	return cd
