shader_type spatial;

#include "res://shaders/rock.gdshaderinc"
#include "res://shaders/scatter_light.gdshaderinc"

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
uniform sampler2D variation : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world_pos;
varying vec3 world_normal;
varying float snowy;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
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

	// Photographed snow at two sizes. The second is turned to hide the tiling.
	vec3 fine = texture(snow_detail, world_pos.xz * 0.42).rgb;
	vec3 broad = texture(snow_detail, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * world_pos.xz * 0.083).rgb;
	vec2 lumps = (fine.rg - 0.5) * mix(1.5, 0.7, piste) + (broad.rg - 0.5) * mix(2.4, 0.5, piste);
	float grit = fine.b * 0.55 + broad.b * 0.45;

	vec3 rock_bump;
	float rock_tone;
	rock_detail(rock_detail_map, world_pos, n, rock_scale, rock_bump, rock_tone);

	// Rock shows through where the slope is too steep to hold snow.
	float hold = n.y + (small - 0.5) * 0.25 + (1.0 - rock_tone) * 0.10;
	float rock = (1.0 - smoothstep(snow_hold - 0.06, snow_hold + 0.06, hold)) * (1.0 - piste);

	// Groomer corduroy: ridges running down the piste, faded out before
	// they get finer than a pixel.
	// UV.x is metres from the centreline.
	float ribs = piste * (1.0 - smoothstep(0.5, 1.7, fwidth(UV.x * 52.0))) * smoothstep(0.25, 0.55, large + 0.15);
	float groove = sin(UV.x * 52.0);

	vec3 snow = snow_tint * mix(0.88, 1.0, large) * mix(0.84, 1.10, grit);
	snow = mix(snow, snow * vec3(0.80, 0.90, 1.0), ice * piste * smoothstep(0.35, 0.7, small));
	snow *= 1.0 + groove * ribs * 0.05;

	// Wind-packed drifts: noise squeezed into long streaks.
	vec2 along = vec2(world_pos.x * 0.8 + world_pos.z * 0.6, world_pos.z * 0.8 - world_pos.x * 0.6);
	float streak = texture(variation, along * vec2(0.05, 0.012)).r;
	float ridge = 1.0 - abs(streak * 2.0 - 1.0);
	snow *= mix(1.0, mix(0.84, 1.03, ridge), mix(1.0, 0.35, piste));

	// A raced course is not clean. Scraped, icier patches lie across it and the
	// tracks of earlier skiers run along it. Both also show how fast you go.
	float raced = piste * blue_lines * smoothstep(-2.0, 1.5, UV2.x) * smoothstep(2.0, -1.5, UV2.y)
		* smoothstep(start_line, start_line + 25.0, UV.y);
	float scraped = texture(variation, vec2(UV2.x * 0.035, UV.y * 0.085)).r;
	float ruts = texture(variation, vec2(UV2.x * 0.42, UV.y * 0.004)).r;
	snow *= mix(vec3(1.0), vec3(0.60, 0.74, 0.88), raced * smoothstep(0.45, 0.62, scraped) * 0.8);
	snow *= mix(vec3(1.0), vec3(0.62, 0.75, 0.88), raced * smoothstep(0.48, 0.62, ruts) * 0.8);

	// Blue dye along the course and across it, sprayed by hand: uneven, a bit
	// ragged, and soaked in rather than painted on.
	float spray = (small - 0.5) * 0.30 + (grit - 0.5) * 0.18;
	float wide = 0.17 + dist * 0.0022;
	float edge = min(abs(UV2.x + spray), abs(UV2.y + spray));
	float dye = 1.0 - smoothstep(wide * 0.45, wide, edge);
	dye *= step(start_line + 4.0, UV.y) * step(UV.y, finish_line);
	float across = 1000.0;
	for (int i = 0; i < 16; i++) {
		across = min(across, abs(UV.y - cross_lines[i]) + (1.0 - step(1.0, cross_lines[i])) * 1000.0);
	}
	float inside = step(-0.4, UV2.x) * step(UV2.y, 0.4);
	dye = max(dye, (1.0 - smoothstep(wide * 0.45, wide, across + spray * 0.6)) * inside);
	dye *= blue_lines * smoothstep(0.08, 0.35, small + 0.12);
	snow = mix(snow, vec3(0.02, 0.33, 0.80), dye * 0.82);
	// The finish: a red line right across.
	float red = (1.0 - smoothstep(0.35, 0.5, abs(UV.y - finish_line) + spray * 0.4)) * piste * blue_lines;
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

	vec3 snow_bump = vec3(lumps.x + cos(UV.x * 52.0) * ribs * 0.22, 0.0, -lumps.y) * (1.0 - blow * 0.7);
	vec3 bumped = normalize(n + mix(snow_bump * 0.55, rock_bump * 1.3, rock));
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);

	float snow_rough = mix(0.72, 0.92, small);
	float ice_rough = mix(0.18, 0.5, small);
	ROUGHNESS = mix(mix(snow_rough, ice_rough, ice * piste), 0.92, rock);
	SPECULAR = 0.35;
	AO = mix(mix(0.78, 1.0, smoothstep(0.2, 0.6, grit)), clamp(rock_tone, 0.45, 1.0), rock);
	snowy = 1.0 - rock;
	SSS_STRENGTH = scatter * snowy;

	// Sparkle: rare bright cells that switch on with the view angle, near only.
	vec2 cell = floor(world_pos.xz * 55.0);
	float glint = step(0.985, hash(cell + floor(VIEW.xy * 14.0)));
	EMISSION = vec3(glint * sparkle * (1.0 - rock) * (1.0 - smoothstep(4.0, 22.0, dist)));
}

void light() {
	vec3 reach = vec3(0.10, 0.22, 0.42) * scatter * snowy;
	vec3 lit = scatter_shadow(ATTENUATION, reach) * LIGHT_COLOR;
	DIFFUSE_LIGHT += scatter_diffuse(dot(NORMAL, LIGHT), reach) * lit / PI;
	SPECULAR_LIGHT += scatter_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.02)) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
}
