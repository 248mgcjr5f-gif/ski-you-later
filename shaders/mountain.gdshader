shader_type spatial;
// Distant peaks: snow on the ledges, photographed rock on the faces, and a
// ragged belt of forest below the tree line.

#include "res://shaders/rock.gdshaderinc"

uniform vec3 snow_tint : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 rock_color : source_color = vec3(0.33, 0.33, 0.36);
uniform float tree_line = -10000.0;  // World height where the forest stops.
uniform sampler2D rock_detail_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D depth_map : repeat_enable, filter_linear_mipmap;
uniform vec3 rock_channel = vec3(0.0, 1.0, 0.0);
uniform sampler2D variation : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world_pos;
varying vec3 world_normal;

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
	rock_detail(rock_detail_map, world_pos, dx, dy, n, 0.0045, bump_a, tone_a);
	rock_detail(rock_detail_map, world_pos + 91.0, dx, dy, n, 0.017, bump_b, tone_b);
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
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(bumped, n, snow * 0.6)), 0.0)).xyz);
}
