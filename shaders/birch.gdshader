shader_type spatial;
// Pale bark with dark bands, and snow lying on whatever faces up.
// UV2 is not needed: COLOR.r is 1 on the trunk and 0 on twigs.

#include "res://shaders/bump.gdshaderinc"

uniform sampler2D variation : repeat_enable, filter_linear_mipmap;

varying vec3 local_pos;
varying vec3 world_normal;
varying float seed;

void vertex() {
	local_pos = VERTEX;
	seed = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9, 78.2))) * 43758.5);
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float around = atan(local_pos.x, local_pos.z) * 0.16;
	float marks = texture(variation, vec2(around + seed, local_pos.y * 1.1 + seed * 7.0)).r;
	float grime = texture(variation, vec2(around * 0.7, local_pos.y * 0.13 + seed)).r;
	vec3 bark = mix(vec3(0.10, 0.09, 0.09), vec3(0.80, 0.77, 0.72), smoothstep(0.36, 0.44, marks));
	bark *= mix(0.65, 1.0, smoothstep(0.3, 0.6, grime)) * mix(0.45, 1.0, smoothstep(0.0, 1.6, local_pos.y));
	vec3 wood = mix(vec3(0.17, 0.12, 0.11), bark, COLOR.r);
	float snow = smoothstep(0.25, 0.6, world_normal.y + (marks - 0.5) * 0.5);
	ALBEDO = mix(wood, vec3(0.9, 0.93, 0.98), snow);
	ROUGHNESS = 0.9;
	// The dark bands are cracks in the bark, the snow lies on top of it.
	float high = smoothstep(0.30, 0.48, marks) * 0.012 * COLOR.r + snow * 0.02;
	NORMAL = bump_normal(NORMAL, dFdx(VERTEX), dFdy(VERTEX), dFdx(high), dFdy(high));
	AO = mix(1.0, mix(0.55, 1.0, smoothstep(0.30, 0.48, marks)), COLOR.r);
}
