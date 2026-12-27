shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float brightness = 1.6;

void fragment() {
	float wave = texture(noise, vec2(UV.x * 1.3 + TIME * 0.006, TIME * 0.004)).r;
	float rays = texture(noise, vec2(UV.x * 9.0 - TIME * 0.02, 0.3 + UV.y * 0.05)).r;
	float up = 1.0 - UV.y;
	float body = smoothstep(0.0, 0.12, up) * pow(1.0 - up, 1.6);
	float ends = smoothstep(0.0, 0.15, UV.x) * smoothstep(1.0, 0.85, UV.x);
	float a = body * ends * smoothstep(0.35, 0.75, wave) * mix(0.35, 1.3, rays);
	ALBEDO = mix(vec3(0.1, 1.0, 0.45), vec3(0.55, 0.2, 0.9), smoothstep(0.15, 0.8, up)) * brightness;
	ALPHA = clamp(a, 0.0, 1.0);
}
