shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 bg_color : source_color = vec4(0.96, 0.96, 0.97, 1.0);
uniform vec4 ink_color : source_color = vec4(0.10, 0.12, 0.16, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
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

void fragment() {
	if (progress <= 0.001) {
		COLOR = bg_color;
	} else if (progress >= 0.999) {
		COLOR = vec4(bg_color.rgb, 0.0);
	} else {
		vec2 uv = UV;
		vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
		float aspect = screen_size.x / screen_size.y;

		// Boil suave estilo animación tradicional (8 fps)
		float boil = floor(TIME * 8.0) * 0.618;

		// Coordenada diagonal con ligera curvatura de muñeca/mano
		vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5);
		float diag = uv.x * 0.62 + uv.y * 0.38;
		float perp = (uv.x - uv.y) * 0.7;

		// Arco orgánico + ondulación dibujada a mano
		float arc = sin(uv.y * 3.14159) * 0.065;
		float hand_wave = sin(perp * 9.0 + boil) * 0.008
			+ cos(perp * 17.0 - boil * 1.3) * 0.004
			+ (smooth_noise(vec2(perp * 12.0, boil)) - 0.5) * 0.012;

		float front = mix(-0.14, 1.14, progress);
		float d = (diag + arc + hand_wave) - front;

		// d > 0 => lado cubierto por el papel/borrador; d < 0 => escena visible
		// Difuminado suave de goma/grafito justo en el borde
		float paper_mask = smoothstep(-0.018, 0.016, d);
		float smudge = smoothstep(-0.065, 0.015, d) * (1.0 - paper_mask);

		// Dos líneas finas de lápiz/tinta ligeramente desfasadas (efecto boceto)
		float w1 = sin(perp * 23.0 + boil * 1.7) * 0.003;
		float w2 = cos(perp * 19.0 - boil * 1.1) * 0.004;

		float line1 = smoothstep(0.0055, 0.001, abs(d - 0.002 + w1));
		float line2 = smoothstep(0.0045, 0.001, abs(d + 0.014 + w2)) * 0.65;

		// Pequeños trazos de grafito cerca del borde
		float stroke_fade = smoothstep(0.09, 0.0, abs(d));
		float paper_grain = (smooth_noise(p * 180.0) - 0.5) * 0.018;
		vec3 paper_rgb = clamp(bg_color.rgb + vec3(paper_grain), 0.0, 1.0);

		float ink_amount = clamp(max(line1, line2) * 0.85 + smudge * 0.18 * stroke_fade, 0.0, 1.0);
		vec3 final_rgb = mix(paper_rgb, ink_color.rgb, ink_amount);
		float final_alpha = clamp(max(paper_mask, max(smudge * 0.45, max(line1, line2) * 0.9)), 0.0, 1.0);

		COLOR = vec4(final_rgb, final_alpha);
	}
}
