shader_type spatial;

#include "res://shaders/rock.gdshaderinc"
#include "res://shaders/scatter_light.gdshaderinc"
#include "res://shaders/relief.gdshaderinc"

uniform vec3 snow_tint : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 rock_color : source_color = vec3(0.33, 0.33, 0.36);
// 1 on the course terrain. 0 on rock formations, which have no piste mask.
uniform float use_piste_mask = 1.0;
// Blue dye. 1 on the course terrain, whose UV2 holds the metres to each line.
uniform float blue_lines = 0.0;
uniform float cross_lines[16];
uniform float finish_line = -1000.0;
uniform float start_line = -1000.0;
// How flat a surface must be to keep its snow. Higher shows more rock.
uniform float snow_hold = 0.69;
uniform float rock_scale = 0.12;
uniform float ice : hint_range(0.0, 1.0) = 0.0;
// Loose snow blowing across the ground.
uniform float spindrift : hint_range(0.0, 1.0) = 0.0;
uniform float sparkle : hint_range(0.0, 2.0) = 0.35;
uniform float scatter : hint_range(0.0, 1.0) = 0.8;
uniform sampler2D snow_detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_detail_map : repeat_enable, filter_linear_mipmap_anisotropic;
// Red: snow. Green and blue: the two kinds of rock; rock_channel picks one.
uniform sampler2D depth_map : repeat_enable, filter_linear_mipmap;
uniform vec3 rock_channel = vec3(0.0, 1.0, 0.0);
// Metres between the lowest and the highest point.
uniform float snow_depth = 0.17;
uniform float drift_depth = 0.5;
uniform float piste_depth = 0.07;
uniform float groove_depth = 0.028;
uniform float rock_depth = 0.055;  // Per metre of texture.
uniform float relief_reach = 24.0;
uniform sampler2D variation : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world_pos;
varying vec3 world_normal;
varying float snowy;
varying float relief_sun;  // 1 in the sun, 0 behind a bump.

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

const mat2 TURN = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));

// Everything the snow is made of, in metres around the real surface. size:
// small lumps, drifts and groomer grooves. ribs: metres from the centreline.
float snow_height(vec2 at, vec2 mip, vec3 size, float ribs) {
	float h = (textureLod(depth_map, at * 0.42, mip.x).r - 0.5) * size.x;
	h += (textureLod(depth_map, TURN * at * 0.083, mip.y).r - 0.5) * size.y;
	return h + sin(ribs * 52.0) * 0.5 * size.z;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(world_normal);
	float piste = COLOR.r * use_piste_mask;
	float dist = length(VERTEX);
	float large = texture(variation, world_pos.xz * 0.012).r;
	float small = texture(variation, world_pos.xz * 0.11).r;

	// How the ground moves from pixel to pixel, taken before anything is shifted.
	vec3 dx = dFdx(world_pos);
	vec3 dy = dFdy(world_pos);
	// UV.x is metres from the centreline. to_side: how it grows along x and z.
	float area = dx.x * dy.z - dx.z * dy.x;
	vec2 to_side = vec2(dFdx(UV.x) * dy.z - dFdy(UV.x) * dx.z, dFdy(UV.x) * dx.x - dFdx(UV.x) * dy.x);
	to_side = abs(area) > 1e-9 ? clamp(to_side / area, vec2(-1.5), vec2(1.5)) : vec2(0.0);
	float ribs = piste * (1.0 - smoothstep(0.5, 1.7, fwidth(UV.x * 52.0))) * smoothstep(0.25, 0.55, large + 0.15);

	// One size of the depth map for the whole walk, which is much cheaper than
	// letting every step work it out. Sharper across the view than along it.
	float pixel = min(length(dx), length(dy)) * 1024.0;
	vec2 mip = max(vec2(0.0), log2(vec2(0.42, 0.083) * pixel + 1e-6) + 0.5);
	float rock_mip = max(0.0, log2(rock_scale * pixel + 1e-6) + 0.5);

	// Depth: walk along the view ray until it dips under the snow or the rock.
	vec3 p = world_pos;
	relief_sun = 1.0;
	float fade = relief_steps > 0 ? relief_fade(dist, relief_reach) : 0.0;
	if (fade > 0.0) {
		bool rocky = n.y < snow_hold && piste < 0.5;
		vec3 size = vec3(mix(snow_depth, piste_depth, piste), mix(drift_depth, piste_depth, piste), groove_depth * ribs) * fade;
		float rock_size = rock_depth / rock_scale * fade;
		float top = (rocky ? rock_size : size.x + size.y + size.z) * 0.5;
		vec3 slant = relief_slant(normalize(CAMERA_POSITION_WORLD - world_pos), n, 0.16);
		float stride = top * 2.0 / float(relief_steps);
		float level = top;
		float gap = 0.0;
		float h = 0.0;
		for (int i = 0; i <= relief_steps; i++) {
			vec3 q = world_pos + slant * level;
			h = rocky ? (rock_height(depth_map, rock_channel, q, n, rock_scale, rock_mip) - 0.5) * rock_size
				: snow_height(q.xz, mip, size, UV.x + dot(to_side, q.xz - world_pos.xz));
			if (h >= level) {
				break;
			}
			gap = level - h;
			level -= stride;
		}
		// The ray crossed between the last two stops. Meet it there.
		level += stride * clamp((h - level) / max(h - level + gap, 1e-5), 0.0, 1.0);
		p = world_pos + slant * level;

		float sun = dot(sun_direction, n);
		if (sun > 0.0) {
			vec3 to_sun = relief_slant(sun_direction, n, 0.2);
			int stops = 1 + relief_steps / 3;
			float hidden = 0.0;
			for (int i = 1; i <= stops; i++) {
				float rise = (top - level) * float(i) / float(stops + 1);
				vec3 q = p + to_sun * rise;
				float over = rocky ? (rock_height(depth_map, rock_channel, q, n, rock_scale, rock_mip) - 0.5) * rock_size
					: snow_height(q.xz, mip, size, UV.x + dot(to_side, q.xz - world_pos.xz));
				hidden = max(hidden, (over - level - rise) / top);
			}
			// Kept soft on the piste, more so under a low sun. Otherwise the grooves
			// turn into dark stripes and hide the blue lines.
			float strength = mix(0.85, 0.5 * smoothstep(0.15, 0.6, sun), piste);
			relief_sun = 1.0 - smoothstep(0.02, 0.35, hidden) * fade * strength;
		}
	}
	vec2 moved = p.xz - world_pos.xz;
	float side = dot(to_side, moved);
	vec2 course_at = UV + vec2(side, -moved.y);
	vec2 lines = UV2 + side;

	// Photographed snow at two sizes. The second is turned to hide the tiling.
	vec3 fine = textureGrad(snow_detail, p.xz * 0.42, dx.xz * 0.42, dy.xz * 0.42).rgb;
	vec3 broad = textureGrad(snow_detail, TURN * p.xz * 0.083, TURN * dx.xz * 0.083, TURN * dy.xz * 0.083).rgb;
	vec2 lumps = (fine.rg - 0.5) * mix(1.5, 0.7, piste) + (broad.rg - 0.5) * mix(2.4, 0.5, piste);
	float grit = fine.b * 0.55 + broad.b * 0.45;

	// How high this spot lies among its neighbours, 0 to 1. Hollows see less sky.
	float lie = snow_height(p.xz, mip, vec3(0.5, 0.5, 0.0), 0.0) + 0.5;
	float hollow = 1.0 - smoothstep(0.22, 0.56, lie);

	// Flat ground never shows rock, so do not look it up there.
	vec3 rock_bump = vec3(0.0);
	float rock_tone = 1.0;
	float rock_high = 0.5;
	if (piste < 1.0 && n.y < snow_hold + 0.35) {
		rock_high = rock_height(depth_map, rock_channel, p, n, rock_scale, rock_mip);
		rock_detail(rock_detail_map, p, dx, dy, n, rock_scale, rock_bump, rock_tone);
	}

	// Rock shows through where the slope is too steep to hold snow. Snow stays
	// longest in the deep parts of the rock.
	float hold = n.y + (small - 0.5) * 0.25 + (0.5 - rock_high) * 0.30;
	float rock = (1.0 - smoothstep(snow_hold - 0.06, snow_hold + 0.06, hold)) * (1.0 - piste);

	// Groomer corduroy: ridges running down the piste, faded out before
	// they get finer than a pixel.
	float groove = sin(course_at.x * 52.0);

	vec3 snow = snow_tint * mix(0.88, 1.0, large) * mix(0.84, 1.10, grit);
	snow = mix(snow, snow * vec3(0.80, 0.90, 1.0), ice * piste * smoothstep(0.35, 0.7, small));
	snow *= 1.0 + groove * ribs * 0.07;
	snow *= mix(vec3(1.0), vec3(0.66, 0.78, 0.92), hollow * mix(0.75, 0.5, piste));

	// Wind-packed drifts: noise squeezed into long streaks.
	vec2 along = vec2(world_pos.x * 0.8 + world_pos.z * 0.6, world_pos.z * 0.8 - world_pos.x * 0.6);
	float streak = texture(variation, along * vec2(0.05, 0.012)).r;
	float ridge = 1.0 - abs(streak * 2.0 - 1.0);
	snow *= mix(1.0, mix(0.84, 1.03, ridge), mix(1.0, 0.35, piste));

	// A raced course is not clean. Scraped, icier patches lie across it and the
	// tracks of earlier skiers run along it. Both also show how fast you go.
	float raced = piste * blue_lines * smoothstep(-2.0, 1.5, lines.x) * smoothstep(2.0, -1.5, lines.y)
		* smoothstep(start_line, start_line + 25.0, course_at.y);
	float scraped = texture(variation, vec2(lines.x * 0.035, course_at.y * 0.085)).r;
	float ruts = texture(variation, vec2(lines.x * 0.42, course_at.y * 0.004)).r;
	float rut_edge = texture(variation, vec2((lines.x + 0.05) * 0.42, course_at.y * 0.004)).r - ruts;
	snow *= mix(vec3(1.0), vec3(0.60, 0.74, 0.88), raced * smoothstep(0.45, 0.62, scraped) * 0.8);
	snow *= mix(vec3(1.0), vec3(0.62, 0.75, 0.88), raced * smoothstep(0.48, 0.62, ruts) * 0.55);

	// Blue dye along the course and across it, sprayed by hand: uneven, a bit
	// ragged, and soaked in rather than painted on.
	float spray = (small - 0.5) * 0.30 + (grit - 0.5) * 0.18;
	float wide = 0.17 + dist * 0.0022;
	float edge = min(abs(lines.x + spray), abs(lines.y + spray));
	float dye = 1.0 - smoothstep(wide * 0.45, wide, edge);
	dye *= step(start_line + 4.0, course_at.y) * step(course_at.y, finish_line);
	float across = 1000.0;
	for (int i = 0; i < 16; i++) {
		across = min(across, abs(course_at.y - cross_lines[i]) + (1.0 - step(1.0, cross_lines[i])) * 1000.0);
	}
	float inside = step(-0.4, lines.x) * step(lines.y, 0.4);
	dye = max(dye, (1.0 - smoothstep(wide * 0.45, wide, across + spray * 0.6)) * inside);
	dye *= blue_lines * smoothstep(0.08, 0.35, small + 0.12);
	snow = mix(snow, vec3(0.02, 0.33, 0.80), dye * 0.82);
	// The finish: a red line right across.
	float red = (1.0 - smoothstep(0.35, 0.5, abs(course_at.y - finish_line) + spray * 0.4)) * piste * blue_lines;
	snow = mix(snow, vec3(0.78, 0.03, 0.03), red * 0.85);

	// Spindrift: two streaky layers sliding over each other.
	vec2 gust = along * vec2(0.035, 0.16) - vec2(TIME * 0.32, TIME * 0.03);
	float blow = texture(variation, gust).r * texture(variation, gust * 1.9 + 0.37).r;
	blow = smoothstep(0.24, 0.50, blow) * spindrift * (1.0 - smoothstep(40.0, 110.0, dist));
	snow = mix(snow, vec3(1.0), blow * 0.6);

	// Rock in noisy horizontal beds, with the photographed grain on top.
	float bed = texture(variation, vec2((world_pos.x + world_pos.z) * 0.006, world_pos.y * 0.055)).r;
	vec3 stone = rock_color * mix(0.6, 1.3, smoothstep(0.25, 0.75, bed)) * rock_tone * rock_tone;
	ALBEDO = clamp(mix(snow, stone, rock * (1.0 - blow * 0.5)), 0.0, 1.0);

	vec3 snow_bump = vec3(lumps.x + cos(course_at.x * 52.0) * ribs * 0.22 * mix(0.5, 1.0, smoothstep(0.15, 0.6, dot(sun_direction, n))), 0.0, -lumps.y) * (1.0 - blow * 0.7);
	vec3 bumped = normalize(n + mix(snow_bump * mix(0.85, 0.55, piste), rock_bump * 1.3, rock));
	// Ruts are pressed in, so their sides catch the light.
	bumped = normalize(bumped + vec3(to_side.x, 0.0, to_side.y) * rut_edge * raced * mix(0.8, 1.9, smoothstep(0.15, 0.6, dot(sun_direction, n))) * (1.0 - dye));
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);

	float snow_rough = mix(0.72, 0.92, small);
	float ice_rough = mix(0.18, 0.5, small);
	ROUGHNESS = mix(mix(snow_rough, ice_rough, ice * piste), 0.92, rock);
	SPECULAR = 0.35;
	AO = mix(mix(0.78, 1.0, smoothstep(0.2, 0.6, grit)), clamp(rock_tone, 0.45, 1.0) * mix(0.55, 1.0, smoothstep(0.1, 0.6, rock_high)), rock);
	snowy = 1.0 - rock;
	SSS_STRENGTH = scatter * snowy;

	// Sparkle: rare bright cells that switch on with the view angle, near only.
	vec2 cell = floor(world_pos.xz * 55.0);
	float glint = step(0.985, hash(cell + floor(VIEW.xy * 14.0)));
	EMISSION = vec3(glint * sparkle * (1.0 - rock) * (1.0 - smoothstep(4.0, 22.0, dist)));
}

void light() {
	vec3 reach = vec3(0.10, 0.22, 0.42) * scatter * snowy;
	float lit_part = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? relief_sun : 1.0);
	vec3 lit = scatter_shadow(lit_part, reach) * LIGHT_COLOR;
	DIFFUSE_LIGHT += scatter_diffuse(dot(NORMAL, LIGHT), reach) * lit / PI;
	SPECULAR_LIGHT += scatter_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.02)) * lit_part * LIGHT_COLOR * SPECULAR_AMOUNT;
}
