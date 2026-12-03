shader_type canvas_item;

uniform float intensity : hint_range(0.0, 20.0) = 2.0;
uniform float speed : hint_range(1.0, 60.0) = 12.0;
uniform float noise_scale = 10.0;

// Simple 2D noise function
vec2 random2(vec2 p) {
    return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

void vertex() {
    // Escalonamos el tiempo basado en la velocidad
    float t = floor(TIME * speed);
    
    // Generamos un vector de ruido basado en la posición original del vértice y el tiempo escalonado
    vec2 noise = random2(VERTEX * noise_scale + vec2(t)) * 2.0 - 1.0;
    
    // Desplazamos el vértice
    VERTEX += noise * intensity;
}
