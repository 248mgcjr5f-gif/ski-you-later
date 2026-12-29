shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The same mist for the browser and for low quality, where Godot has no
// volumetric fog. One rectangle over the screen walks along each view ray and
// adds up the mist on the way. No shadows, so no shafts of light.

#include "res://shaders/fog_banks.gdshaderinc"

uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 mist_color : source_color = vec3(0.95);
uniform vec3 glow_color = vec3(0.3);   // Added when looking towards the sun.
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform float reach = 130.0;
uniform int steps = 8;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float z = textureLod(depth, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, z) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, z);
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	// The sky has no end, so walk the full reach there.
	vec3 ray = view.xyz / view.w;
	float far = min(length(ray), reach);
	vec3 way = normalize((INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz);

	// Nothing to see in the first metres. Steps grow, as detail shrinks.
	const float NEAR = 7.0;
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float thick = 0.0;
	float span = max(far - NEAR, 0.0);
	for (int i = 0; i < steps; i++) {
		float a = float(i) / float(steps);
		float b = float(i + 1) / float(steps);
		float from = a * a * span;
		float size = b * b * span - from;
		thick += bank_at(eye + way * (NEAR + from + size * mix(0.5, jitter, 0.4)), TIME) * size;
	}
	float towards = max(dot(way, to_sun), 0.0);
	ALBEDO = mist_color + glow_color * (pow(towards, 6.0) + 0.25 * towards);
	ALPHA = 1.0 - exp(-thick);
}
