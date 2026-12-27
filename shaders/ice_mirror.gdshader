shader_type spatial;

uniform sampler2D reflection : source_color, repeat_disable, filter_linear;
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap;
uniform float mirror_on = 0.0;
uniform vec3 ice_color : source_color = vec3(0.10, 0.20, 0.27);
uniform float distortion = 0.012;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 wobble = texture(detail_normal, world_pos.xz * 0.05).xy - 0.5;
	// A mirrored camera cannot also be left-handed, so its image comes out
	// flipped left to right. Undo that here.
	vec2 uv = vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + wobble * distortion;
	vec3 mirror = texture(reflection, uv).rgb;
	float fresnel = mix(0.12, 1.0, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0));
	ALBEDO = ice_color;
	ROUGHNESS = mix(0.25, 0.6, 1.0 - mirror_on);
	SPECULAR = mix(0.5, 0.1, mirror_on);
	EMISSION = mirror * fresnel * 0.8 * mirror_on;
}
