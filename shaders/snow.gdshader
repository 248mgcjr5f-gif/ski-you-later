shader_type spatial;

uniform vec3 snow_tint : source_color = vec3(0.93, 0.96, 1.0);
uniform vec3 rock_color : source_color = vec3(0.33, 0.33, 0.36);
// 1 on the course terrain. 0 on rock formations, which have no piste mask.
uniform float use_piste_mask = 1.0;
uniform float ice : hint_range(0.0, 1.0) = 0.0;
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
	ALBEDO = mix(snow, rock_color * mix(0.6, 1.2, small), rock);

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
