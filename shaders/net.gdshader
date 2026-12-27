shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Race safety netting. UV is in metres; far away the mesh blends to a tint.

uniform vec3 color : source_color = vec3(0.85, 0.08, 0.07);
uniform float cell = 0.13;

void fragment() {
	vec2 diagonal = vec2(UV.x + UV.y, UV.x - UV.y) / (cell * 1.414);
	vec2 near_line = abs(fract(diagonal) - 0.5);
	float width = fwidth(diagonal.x) + fwidth(diagonal.y);
	float line = smoothstep(0.5 - 0.09 - width, 0.5 - 0.05, max(near_line.x, near_line.y));
	float blur = smoothstep(0.35, 1.0, width);
	float hem = max(step(UV.y, 0.06), step(1.44, UV.y));
	ALPHA = max(mix(line, 0.2, blur), hem * 0.95);
	ALBEDO = color;
	ROUGHNESS = 0.8;
	BACKLIGHT = color * 0.4;
}
