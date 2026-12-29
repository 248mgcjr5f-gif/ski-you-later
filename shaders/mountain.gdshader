shader_type spatial;
// Distant peaks. Their shape comes from the erosion in tools/mountains; the
// mesh carries the large forms, a map the gullies that are too fine for it.
// Snow lies where it can, rock shows where it is too steep, peaks throw shadows
// on each other, and the air in between turns them bluer and paler.

#include "res://shaders/rock.gdshaderinc"
#include "res://shaders/scatter_light.gdshaderinc"
#include "res://shaders/cloud_shadow.gdshaderinc"

global uniform vec3 sun_direction;

uniform vec3 snow_tint : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 rock_color : source_color = vec3(0.33, 0.33, 0.36);
uniform float tree_line = -10000.0;  // World height where the forest stops.
uniform float bedded = 0.0;          // 1 for rock in horizontal layers.
uniform sampler2D rock_detail_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D variation : repeat_enable, filter_linear_mipmap_anisotropic;
// Slope along x and z, openness to the sky, gullies. See make_mountains.py.
uniform sampler2D detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D heights : repeat_enable, filter_linear;
// The same numbers that TrackProps._build_backdrop() used for the mesh.
uniform vec3 middle;
uniform vec4 shape;                  // First ring, width of the slope up to full height, height, unused.
uniform vec4 turn;                   // Cosine and sine of the turned map, and its offset.
uniform float tile = 8192.0;

uniform vec3 haze_color : source_color = vec3(0.8, 0.84, 0.9);
uniform float haze = 0.00016;        // Per metre.

varying vec3 world_pos;
varying vec3 world_normal;
varying float sunlit;
varying float cloud_sun;

const float SPECULAR_LEVEL = 0.6;

vec2 on_map(vec2 p) {
	p -= middle.xz;
	return vec2(p.x * turn.x - p.y * turn.y, p.x * turn.y + p.y * turn.x) / tile + turn.zw;
}

float ground(vec2 p) {
	float rise = smoothstep(0.0, 1.0, (distance(p, middle.xz) - shape.x) / shape.y);
	return middle.y + rise * textureLod(heights, on_map(p), 0.0).r * shape.z;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Too far away for shadow maps. Look towards the sun and see what is in the way.
	sunlit = 1.0;
	float far = 45.0;
	for (int i = 0; i < 11; i++) {
		vec3 p = world_pos + sun_direction * far;
		sunlit = min(sunlit, (p.y - ground(p.xz)) / (far * 0.07 + 8.0) + 0.6);
		far *= 1.42;
	}
	sunlit = clamp(sunlit, 0.0, 1.0);
}

void fragment() {
	vec3 n = normalize(world_normal);
	vec2 at = on_map(world_pos.xz);
	vec4 found = texture(detail, at);
	float open = found.b;
	float gully = (found.a - 0.25) / 0.75;
	float rise = smoothstep(0.0, 1.0, (distance(world_pos.xz, middle.xz) - shape.x) / shape.y) * shape.z / 1250.0;
	vec2 slope = (found.rg - 0.5) * 3.0 * rise;
	slope = vec2(slope.x * turn.x + slope.y * turn.y, slope.y * turn.x - slope.x * turn.y);
	n = normalize(n / max(n.y, 0.2) - vec3(slope.x, 0.0, slope.y));

	vec3 dx = dFdx(world_pos);
	vec3 dy = dFdy(world_pos);
	vec3 bump_a;
	vec3 bump_b;
	float tone_a;
	float tone_b;
	float rough_a;
	float rough_b;
	rock_detail(rock_detail_map, world_pos, dx, dy, n, 0.0031, bump_a, tone_a, rough_a);
	rock_detail(rock_detail_map, world_pos + 91.0, dx, dy, n, 0.013, bump_b, tone_b, rough_b);
	float tone = tone_a * 0.5 + tone_b * 0.5;
	float blotch = texture(variation, world_pos.xz * 0.0011).r;
	float patches = texture(variation, world_pos.xz * 0.0047).r;

	// Snow slides off steep faces, gathers in the gullies and is blown off ridges.
	float hold = n.y + (gully - 0.3) * 0.42 - open * 0.08 + (patches - 0.5) * 0.26 + (tone - 1.0) * 0.08;
	float snow = smoothstep(0.50, 0.60, hold);
	// Even bare rock has a dusting on its small ledges.
	float dust = smoothstep(0.25, 0.9, bump_a.y + bump_b.y + n.y * 0.6) * 0.22;

	vec3 rock = rock_color * mix(0.34, 0.72, blotch) * tone * mix(0.75, 1.15, tone_b * 0.5);
	float bed = texture(variation, vec2((world_pos.x + world_pos.z) * 0.0006, world_pos.y * 0.011)).r;
	rock *= mix(1.0, mix(0.55, 1.35, smoothstep(0.3, 0.7, bed)), bedded);
	vec3 white = snow_tint * mix(0.60, 0.80, patches * 0.6 + tone * 0.2);
	vec3 color = mix(rock, white, max(snow, dust * (1.0 - snow)));

	float edge = tree_line + (blotch - 0.5) * 220.0 + (gully - 0.4) * -120.0;
	float clumps = texture(variation, world_pos.xz * 0.0052).r * 0.7 + texture(variation, world_pos.zx * 0.019).r * 0.3;
	float forest = smoothstep(edge + 40.0, edge - 60.0, world_pos.y) * smoothstep(0.30, 0.46, clumps + (tone_b - 1.0) * 0.30 - gully * 0.12 + 0.05) * smoothstep(0.42, 0.6, n.y);
	color = mix(color, vec3(0.035, 0.055, 0.05) + snow_tint * 0.10 * tone_b * tone_b, forest * 0.92);

	// Less light reaches the bottom of a gully, from the sky or from the snow.
	ALBEDO = clamp(color, 0.0, 1.0);
	AO = mix(0.30, 1.0, open);
	AO_LIGHT_AFFECT = 0.35;

	// Roughness: from the photographed map on the rock, with meltwater frozen in
	// the gullies. Snow is dull where it is loose and shiny where wind packed it.
	float rock_rough = mix(0.45, 1.0, rough_a * 0.6 + rough_b * 0.4);
	rock_rough = mix(rock_rough, 0.25, smoothstep(0.55, 0.85, gully) * 0.7);
	float snow_rough = mix(0.5, 0.95, smoothstep(0.3, 0.6, blotch * 0.6 + tone_b * 0.2));
	ROUGHNESS = mix(mix(rock_rough, snow_rough, snow), 1.0, forest);
	SPECULAR = mix(SPECULAR_LEVEL, 0.1, forest);
	cloud_sun = cloud_light(world_pos, sun_direction) * sunlit;
	vec3 bumped = normalize(n + (bump_a * 0.9 + bump_b * 0.5) * mix(1.0, 0.18, snow));
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);

	// Thin mountain air. The game's own fog is meant for the valley and would
	// bleach everything this far away. It lies thicker near the ground.
	float far = length(VERTEX);
	float low = exp(-max(world_pos.y - middle.y, 0.0) / 200.0);
	FOG = vec4(haze_color, 1.0 - exp(-far * haze * (1.0 + 1.8 * low)));
}

void light() {
	vec3 lit = LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? cloud_sun : 1.0);
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * lit / PI;
	SPECULAR_LIGHT += scatter_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.04)) * lit * SPECULAR_AMOUNT;
}
