shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 smudge_color : source_color = vec4(0.97, 0.96, 0.94, 1.0);
uniform vec4 ink_color : source_color = vec4(0.10, 0.12, 0.16, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	return vec2(hash21(p), hash21(p + vec2(37.2, 19.7)));
}

float smooth_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

// Voronoi con distancia al borde para trozos de papel rasgado
void voronoi_tear(vec2 x, out float edge_dist, out vec2 cell_id, out vec2 cell_center) {
	vec2 n = floor(x);
	vec2 f = fract(x);

	vec2 mg, mr;
	float md = 8.0;
	vec2 best_id = n;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 id = n + g;
			vec2 o = 0.15 + 0.70 * hash22(id);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md) {
				md = d;
				mr = r;
				mg = g;
				best_id = id;
			}
		}
	}

	md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = mg + vec2(float(i), float(j));
			vec2 o = 0.15 + 0.70 * hash22(n + g);
			vec2 r = g + o - f;
			if (dot(mr - r, mr - r) > 0.00001) {
				md = min(md, dot(0.5 * (mr + r), normalize(r - mr)));
			}
		}
	}

	edge_dist = md;
	cell_id = best_id;
	cell_center = best_id + 0.15 + 0.70 * hash22(best_id);
}

void fragment() {
	if (progress <= 0.001) {
		COLOR = texture(TEXTURE, UV);
	} else if (progress >= 0.999) {
		COLOR = vec4(0.0);
	} else {
		vec2 uv = UV;
		vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
		float aspect = screen_size.x / screen_size.y;

		// 1. Arrugas poligonales sobre la hoja antes/mientras se rasga
		float crumple_amt = smoothstep(0.0, 0.24, progress);
		vec2 crease_uv = vec2(uv.x * aspect, uv.y) * 5.2;
		float ce;
		vec2 cid_c, cc_c;
		voronoi_tear(crease_uv, ce, cid_c, cc_c);

		// Sombra/luz por faceta de arruga
		float facet_shade = (hash21(cid_c + vec2(11.3, 7.1)) - 0.5) * 0.24 * crumple_amt;
		float crease_highlight = (1.0 - smoothstep(0.0, 0.09, ce)) * 0.14 * crumple_amt;

		// 2. Trozos grandes de papel rasgado (~10-12 trozos en pantalla)
		vec2 tear_grid = vec2(uv.x * aspect, uv.y) * 2.15;
		// Distorsión fibrosa en los bordes del rasgado
		float fiber = (smooth_noise(uv * 22.0) - 0.5) * 0.16
			+ (smooth_noise(uv * 64.0) - 0.5) * 0.055;
		float edge_dist;
		vec2 cell_id, cell_center;
		voronoi_tear(tear_grid + vec2(fiber * 0.55, fiber * 0.45), edge_dist, cell_id, cell_center);

		// Tiempo escalonado por trozo (arrancado progresivo)
		float rand_delay = hash21(cell_id);
		float t_start = rand_delay * 0.42;
		float t_dur = 0.52;
		float s = clamp((progress - t_start) / t_dur, 0.0, 1.0);

		// Movimiento de cada trozo al ser arrancado (cae y se desplaza ligeramente)
		float fall = s * s;
		float drift_x = (hash21(cell_id + vec2(3.1, 9.7)) - 0.5) * 0.18 * fall;
		float drop_y = 0.28 * fall;

		// Deformación sutil por arrugado + caída del trozo
		vec2 warp = (vec2(hash21(cid_c), hash21(cid_c + 4.2)) - 0.5) * 0.018 * crumple_amt;
		vec2 sample_uv = clamp(uv + warp - vec2(drift_x, drop_y), vec2(0.0), vec2(1.0));
		vec4 src = texture(TEXTURE, sample_uv);

		// Aplicar sombreado de arrugas de papel
		vec3 paper_rgb = clamp(src.rgb + vec3(facet_shade + crease_highlight), 0.0, 1.0);

		// Grietas visibles antes de que se desprenda el trozo
		float rip_open = smoothstep(0.05, 0.35, progress - t_start * 0.5);
		float rip_gap = mix(0.0, 0.065, rip_open) + mix(0.0, 0.18, fall);

		// Borde blanco fibroso de papel rasgado + contorno de tinta/sombra
		float tear_edge = edge_dist + fiber * 0.32;
		float piece_mask = smoothstep(rip_gap - 0.012, rip_gap + 0.012, tear_edge) * (1.0 - smoothstep(0.72, 0.98, s));

		float white_fiber = smoothstep(rip_gap + 0.048, rip_gap + 0.010, tear_edge)
			* smoothstep(rip_gap - 0.010, rip_gap + 0.012, tear_edge)
			* rip_open * (1.0 - smoothstep(0.72, 0.98, s));

		float ink_rim = smoothstep(rip_gap + 0.016, rip_gap + 0.002, tear_edge)
			* smoothstep(rip_gap - 0.014, rip_gap + 0.002, tear_edge)
			* rip_open * (1.0 - smoothstep(0.72, 0.98, s));

		vec3 final_rgb = mix(paper_rgb, smudge_color.rgb, white_fiber * 0.85);
		final_rgb = mix(final_rgb, ink_color.rgb, ink_rim * 0.78);

		float final_alpha = clamp(max(src.a * piece_mask, ink_rim * 0.85), 0.0, 1.0);
		final_alpha *= (1.0 - smoothstep(0.92, 0.998, progress));

		COLOR = vec4(final_rgb, final_alpha);
	}
}
