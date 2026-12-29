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
uniform float daylight = 1.0;           // Less when a cloud passes.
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

	// The samples lie on fixed shells around the camera, further apart as detail
	// shrinks, and the last one on whatever the ray hits. Between two samples the
	// mist is taken to grow or thin out evenly, by a constant factor per metre.
	// So the sum changes smoothly from pixel to pixel: no bands where the number
	// of samples changes, and no need for a dither pattern to hide them.
	const float NEAR = 7.0;
	float thick = 0.0;
	float from = NEAR;
	float before = 0.0;  // The air at the camera is clear.
	for (int i = 1; i <= steps && from < far; i++) {
		float share = float(i) / float(steps);
		float shell = NEAR + (reach - NEAR) * share * share;
		float to = min(shell, far);
		float now = bank_at(eye + way * to, TIME, shell - from);
		float a = before + 1e-5;
		float b = now + 1e-5;
		float ratio = log(b / a);
		thick += (abs(ratio) < 0.02 ? (a + b) * 0.5 : (b - a) / ratio) * (to - from);
		before = now;
		from = to;
	}
	float towards = max(dot(way, to_sun), 0.0);
	ALBEDO = mist_color * daylight + glow_color * daylight * (pow(towards, 6.0) + 0.25 * towards);
	// A screen shows 256 greys. One grey of random grain hides those steps too.
	float grain = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	ALPHA = clamp(1.0 - exp(-thick) + grain / 160.0 * min(thick * 20.0, 1.0), 0.0, 1.0);
}
