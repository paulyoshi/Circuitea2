shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 bg_color : source_color = vec4(0.96, 0.96, 0.97, 1.0);
uniform vec4 ink_color : source_color = vec4(0.10, 0.12, 0.16, 1.0);

void fragment() {
	vec2 uv = UV;
	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	float aspect = screen_size.x / screen_size.y;

	// Fondo de hoja lisa sin cuadrícula ni líneas
	vec4 paper = bg_color;

	// Transición circular sketchy desde el centro
	vec2 centered = (uv - vec2(0.5)) * vec2(aspect, 1.0);
	float dist = length(centered);
	float angle = atan(centered.y, centered.x);

	// Borde orgánico dibujado a mano que "hierve" suavemente
	float t = floor(TIME * 9.0) * 0.7;
	float wobble = sin(angle * 7.0 + t) * 0.006
		+ cos(angle * 13.0 - t * 1.3) * 0.004
		+ sin(angle * 21.0 + t * 0.5) * 0.002;

	float max_radius = length(vec2(aspect * 0.5, 0.5)) + 0.08;
	float radius = progress * max_radius;
	float edge = dist + wobble;

	if (progress <= 0.001) {
		COLOR = paper;
	} else {
		// Trazo de tinta alrededor del círculo que se abre
		float ring_width = 0.009 * (1.0 - progress * 0.5);
		float ring = smoothstep(radius - ring_width, radius, edge)
			* (1.0 - smoothstep(radius, radius + ring_width * 1.4, edge));

		float alpha = smoothstep(radius - 0.003, radius + 0.003, edge);
		vec3 final_rgb = mix(paper.rgb, ink_color.rgb, ring * 0.85);
		float final_alpha = clamp(alpha + ring * 0.85, 0.0, 1.0);
		COLOR = vec4(final_rgb, final_alpha);
	}
}
