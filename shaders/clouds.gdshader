shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
// Drifting clouds on a dome around the camera, made from layered noise.
// A dome is used instead of a sky shader because a sky that changes every
// frame makes Godot redo its reflections every frame too.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float cover : hint_range(0.0, 1.0) = 0.45;
uniform vec2 drift = vec2(0.004, 0.0015);
uniform vec3 lit_color : source_color = vec3(1.0);
uniform vec3 shade_color : source_color = vec3(0.7, 0.76, 0.85);
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

varying vec3 direction;

void vertex() {
	direction = VERTEX;
}

float density(vec2 uv) {
	vec2 warp = texture(noise, uv * 0.31).rg - 0.5;
	float n = texture(noise, uv * 0.17 + drift * TIME + warp * 0.05).r * 0.62;
	n += texture(noise, uv * 0.47 + drift * TIME * 1.7).r * 0.26;
	n += texture(noise, uv * 1.30 + drift * TIME * 2.6).r * 0.12;
	return n;
}

void fragment() {
	vec3 d = normalize(direction);
	// Project onto a flat layer, so clouds bunch up towards the horizon.
	vec2 uv = d.xz / (max(d.y, 0.0) + 0.16);
	float n = density(uv);
	float edge = mix(0.72, 0.30, cover);
	float a = smoothstep(edge, edge + 0.16, n);
	// A second sample towards the sun fakes light and shadow inside the cloud.
	float towards = density(uv + sun_direction.xz * 0.12);
	float light = clamp(0.62 + (n - towards) * 3.0, 0.0, 1.0);
	ALBEDO = mix(shade_color, lit_color, light);
	ALPHA = a * 0.9 * smoothstep(0.02, 0.22, d.y);
}
