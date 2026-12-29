shader_type spatial;
// Distant peaks: snow on the ledges, photographed rock on the faces, and a
// ragged belt of forest below the tree line.

#include "res://shaders/rock.gdshaderinc"
#include "res://shaders/scatter_light.gdshaderinc"
#include "res://shaders/cloud_shadow.gdshaderinc"

global uniform vec3 sun_direction;

uniform vec3 snow_tint : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 rock_color : source_color = vec3(0.33, 0.33, 0.36);
uniform float tree_line = -10000.0;  // World height where the forest stops.
uniform sampler2D rock_detail_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D depth_map : repeat_enable, filter_linear_mipmap;
uniform vec3 rock_channel = vec3(0.0, 1.0, 0.0);
uniform sampler2D variation : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world_pos;
varying vec3 world_normal;
const float SPECULAR_LEVEL = 0.75;  // 0.5 is stone; frozen, wet peaks shine more.
varying float cloud_sun;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec3 dx = dFdx(world_pos);
	vec3 dy = dFdy(world_pos);
	vec3 bump_a;
	vec3 bump_b;
	float tone_a;
	float tone_b;
	float rough_a;
	float rough_b;
	rock_detail(rock_detail_map, world_pos, dx, dy, n, 0.0045, bump_a, tone_a, rough_a);
	rock_detail(rock_detail_map, world_pos + 91.0, dx, dy, n, 0.017, bump_b, tone_b, rough_b);
	// Too far away for depth you can look into. The depth map decides where the
	// gullies are dark and where the snow stays.
	float mip = max(0.0, log2(0.0045 * 1024.0 * min(length(dx), length(dy)) + 1e-6) + 0.5);
	float high = rock_height(depth_map, rock_channel, world_pos, n, 0.0045, mip);
	vec3 bumped = normalize(n + bump_a * 1.1 + bump_b * 0.6);
	float tone = tone_a * 0.6 + tone_b * 0.4;

	float blotch = texture(variation, world_pos.xz * 0.0011).r;
	float gullies = texture(variation, vec2((world_pos.x + world_pos.z) * 0.004, world_pos.y * 0.0009)).r;
	float hold = n.y + (blotch - 0.5) * 0.22 + (gullies - 0.5) * 0.35 + (0.5 - high) * 0.34 + bumped.y * 0.12;
	float snow = smoothstep(0.70, 0.84, hold);
	vec3 color = mix(rock_color * tone * tone * mix(0.7, 1.15, blotch), snow_tint * mix(0.86, 1.0, tone), snow);

	float edge = tree_line + (blotch - 0.5) * 260.0 + (gullies - 0.5) * 120.0;
	float clumps = texture(variation, world_pos.xz * 0.0031).r * 0.45
		+ texture(variation, mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * world_pos.xz * 0.0117).r * 0.35
		+ texture(variation, mat2(vec2(0.28, 0.96), vec2(-0.96, 0.28)) * world_pos.xz * 0.043).r * 0.2;
	float forest = smoothstep(edge + 40.0, edge - 60.0, world_pos.y) * smoothstep(0.40, 0.50, clumps) * smoothstep(0.5, 0.7, n.y);
	color = mix(color, vec3(0.045, 0.075, 0.07) + snow_tint * 0.10 * smoothstep(0.5, 0.75, clumps), forest * 0.9);

	ALBEDO = clamp(color * mix(0.62, 1.06, smoothstep(0.05, 0.65, high)), 0.0, 1.0);
	// Roughness: from the photographed map on the rock, with meltwater frozen in
	// the gullies. Snow is dull where it is loose and shiny where wind packed it.
	float rock_rough = mix(0.30, 1.0, rough_a * 0.6 + rough_b * 0.4);
	float frozen = smoothstep(0.42, 0.15, high) * smoothstep(0.45, 0.62, gullies);
	rock_rough = mix(rock_rough, 0.18, frozen);
	float snow_rough = mix(0.34, 0.95, smoothstep(0.3, 0.65, blotch * 0.6 + tone_b * 0.5 * 0.4));
	ROUGHNESS = mix(mix(rock_rough, snow_rough, snow), 1.0, forest);
	SPECULAR = mix(SPECULAR_LEVEL, 0.1, forest);
	cloud_sun = cloud_light(world_pos, sun_direction);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(bumped, n, snow * 0.6)), 0.0)).xyz);
}

void light() {
	vec3 lit = LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? cloud_sun : 1.0);
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * lit / PI;
	SPECULAR_LIGHT += scatter_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.08 * SPECULAR_LEVEL)) * lit * SPECULAR_AMOUNT;
}
