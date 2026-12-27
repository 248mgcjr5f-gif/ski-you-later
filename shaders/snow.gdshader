shader_type spatial;

uniform vec3 snow_tint : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 rock_color : source_color = vec3(0.33, 0.33, 0.36);
// 1 on the course terrain. 0 on rock formations, which have no piste mask.
uniform float use_piste_mask = 1.0;
uniform float ice : hint_range(0.0, 1.0) = 0.0;
// Loose snow blowing across the ground, and how strongly drifts show.
uniform float spindrift : hint_range(0.0, 1.0) = 0.0;
uniform float sparkle : hint_range(0.0, 2.0) = 0.35;
uniform float scatter : hint_range(0.0, 1.0) = 0.25;
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D variation : repeat_enable, filter_linear_mipmap_anisotropic;

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float piste = COLOR.r * use_piste_mask;
	float dist = length(VERTEX);
	float large = texture(variation, world_pos.xz * 0.012).r;
	float small = texture(variation, world_pos.xz * 0.11).r;

	// Rock shows through where the slope is too steep to hold snow.
	float rock = (1.0 - smoothstep(0.62, 0.76, world_normal.y + (small - 0.5) * 0.25)) * (1.0 - piste);

	// Groomer corduroy: fine grooves running down the piste, faded by distance.
	// UV.x is metres from the centreline.
	float groove = sin(UV.x * 42.0) * piste * (1.0 - smoothstep(8.0, 30.0, dist));

	vec3 snow = snow_tint * mix(0.86, 1.0, large);
	snow = mix(snow, snow * vec3(0.80, 0.90, 1.0), ice * piste * smoothstep(0.35, 0.7, small));
	snow *= 1.0 + groove * 0.035;

	// Wind-packed drifts: the same noise, squeezed into long streaks.
	vec2 along = vec2(world_pos.x * 0.8 + world_pos.z * 0.6, world_pos.z * 0.8 - world_pos.x * 0.6);
	float streak = texture(variation, along * vec2(0.05, 0.012)).r;
	float ridge = 1.0 - abs(streak * 2.0 - 1.0);
	snow *= mix(1.0, mix(0.80, 1.04, ridge), mix(1.0, 0.35, piste));

	// Spindrift: two streaky layers sliding over each other.
	vec2 gust = along * vec2(0.035, 0.16) - vec2(TIME * 0.32, TIME * 0.03);
	float blow = texture(variation, gust).r * texture(variation, gust * 1.9 + 0.37).r;
	blow = smoothstep(0.24, 0.50, blow) * spindrift * (1.0 - smoothstep(40.0, 110.0, dist));
	snow = mix(snow, vec3(1.0), blow * 0.65);

	// Rock in noisy horizontal layers, with fine grain on top.
	float bed = texture(variation, vec2((world_pos.x + world_pos.z) * 0.006, world_pos.y * 0.055)).r;
	float grain = texture(variation, vec2(world_pos.x - world_pos.z, world_pos.y) * 0.21).r;
	vec3 stone = rock_color * mix(0.45, 1.35, smoothstep(0.25, 0.75, bed)) * mix(0.75, 1.2, grain);
	ALBEDO = mix(snow, stone, rock * (1.0 - blow * 0.5));

	NORMAL_MAP = texture(detail_normal, world_pos.xz * 0.16).xyz;
	NORMAL_MAP_DEPTH = mix(0.9, 0.35, piste);

	float snow_rough = mix(0.78, 0.92, small);
	float ice_rough = mix(0.18, 0.5, small);
	ROUGHNESS = mix(mix(snow_rough, ice_rough, ice * piste), 0.95, rock);
	SPECULAR = 0.35;
	AO = mix(1.0, mix(0.75, 1.0, small), 1.0 - piste);
	SSS_STRENGTH = scatter * (1.0 - rock);

	// Sparkle: rare bright cells that switch on with the view angle, near only.
	vec2 cell = floor(world_pos.xz * 55.0);
	float glint = step(0.985, hash(cell + floor(VIEW.xy * 14.0)));
	EMISSION = vec3(glint * sparkle * (1.0 - rock) * (1.0 - smoothstep(4.0, 22.0, dist)));
}
