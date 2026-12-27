shader_type spatial;
// One draw call per crowd block. INSTANCE_CUSTOM.r = phase, .g = excitement.

uniform float cheer = 0.4;
varying float height;

void vertex() {
	height = VERTEX.y;
	float hop = abs(sin(TIME * (3.0 + INSTANCE_CUSTOM.g * 3.0) + INSTANCE_CUSTOM.r * 6.28));
	VERTEX.y += hop * 0.25 * cheer * INSTANCE_CUSTOM.g;
	VERTEX.x += sin(TIME * 2.0 + INSTANCE_CUSTOM.r * 6.28) * 0.08 * VERTEX.y;
}

void fragment() {
	vec3 skin = vec3(0.72, 0.52, 0.42);
	vec3 trousers = vec3(0.08, 0.09, 0.12);
	ALBEDO = height > 1.38 ? skin : (height < 0.55 ? trousers : COLOR.rgb);
	ROUGHNESS = 0.9;
}
