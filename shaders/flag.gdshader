shader_type spatial;
render_mode cull_disabled;
// A hanging cloth pinned along its left edge. UV.x = distance from the pole.

uniform vec3 color_a : source_color = vec3(0.85, 0.12, 0.1);
uniform vec3 color_b : source_color = vec3(1.0);
uniform float strength = 0.4;

void vertex() {
	float free = UV.x;
	float phase = MODEL_MATRIX[3].x + MODEL_MATRIX[3].z;
	VERTEX.z += sin(free * 7.0 - TIME * (5.0 + strength * 9.0) + phase) * 0.16 * free;
	VERTEX.y -= free * free * (1.0 - strength) * 0.7;
}

void fragment() {
	ALBEDO = mix(color_a, color_b, step(0.5, fract(UV.y * 1.5)));
	ROUGHNESS = 0.9;
}
