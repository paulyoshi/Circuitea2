shader_type canvas_item;
render_mode world_vertex_coords;

group_uniforms Squiggle;
uniform vec2 scale = vec2(1.0, 1.0);
uniform float strength = 1.0;
uniform float fps = 6.0;
uniform sampler2D noise : filter_linear, repeat_enable;
group_uniforms;

// Permite leer lo que hay detrás del ColorRect en Godot 4
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

varying vec2 noise_uv;

void vertex() {
	noise_uv = (VERTEX - MODEL_MATRIX[3].xy) / (vec2(textureSize(noise, 0)) * scale);
}

#define offset_multiplier vec2(PI, E)

void fragment() {
	vec2 noise_offset = vec2(floor(TIME * fps)) * offset_multiplier;
	float noise_sample = texture(noise, noise_uv + noise_offset).r * 4.0 * PI;
	
	vec2 direction = vec2(cos(noise_sample), sin(noise_sample));
	// Usamos SCREEN_UV para distorsionar la pantalla entera
	vec2 squiggle_uv = SCREEN_UV + direction * strength * 0.005; 
	
	COLOR = texture(screen_texture, squiggle_uv);
}
