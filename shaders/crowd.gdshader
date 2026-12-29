shader_type spatial;
render_mode cull_disabled;
// One draw call per crowd block. UV.x says which body part a vertex is in:
// 0 legs, 1 jacket, 2 head, 3 left arm, 4 right arm, 5 hat, 6 flag, 7 flagpole.
// INSTANCE_CUSTOM: r = phase, g = liveliness, b = carries a flag, a = skin.

#include "res://shaders/bump.gdshaderinc"

uniform float cheer = 0.4;

varying flat vec3 tint;
varying vec2 cloth;
varying float quilt;  // Metres up the body, for the padded jackets.
varying flat float padded;

void vertex() {
	int part = int(UV.x + 0.5);
	float phase = INSTANCE_CUSTOM.r * TAU;
	float lively = INSTANCE_CUSTOM.g;
	float beat = TIME * (3.5 + lively * 3.0) + phase;
	cloth = UV2;
	quilt = VERTEX.y;
	padded = part == 1 || part == 3 || part == 4 ? 1.0 : 0.0;

	vec3 jacket = pow(COLOR.rgb, vec3(2.2));
	tint = jacket;
	if (part == 0) tint = mix(vec3(0.05, 0.06, 0.09), jacket.bgr * 0.35, step(0.6, INSTANCE_CUSTOM.a));
	if (part == 2) tint = mix(vec3(0.80, 0.58, 0.47), vec3(0.28, 0.17, 0.11), INSTANCE_CUSTOM.a * INSTANCE_CUSTOM.a);
	if (part == 5) tint = jacket.gbr * 0.9;
	if (part == 6) tint = jacket.brg;
	if (part == 7) tint = vec3(0.7);

	bool flag = part >= 6;
	if (flag && INSTANCE_CUSTOM.b < 0.78) {
		VERTEX = vec3(0.0);
	} else if (part >= 3 && part != 5) {
		// Arms hang down, and swing up over the head as the cheering grows.
		float side = part == 3 ? -1.0 : 1.0;
		float up = clamp(cheer * (0.55 + lively), 0.0, 1.0);
		if (flag) up = max(up, 0.62);
		float a = side * (0.12 + up * (2.35 + 0.35 * sin(beat)));
		vec3 shoulder = vec3(side * 0.23, 1.36, 0.0);
		if (part == 6) VERTEX.z += sin(UV2.x * 6.0 - TIME * 9.0 + phase) * 0.07 * UV2.x;
		mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec3 v = VERTEX - shoulder;
		VERTEX = vec3(turn * v.xy, v.z) + shoulder;
		NORMAL.xy = turn * NORMAL.xy;
	}
	VERTEX.y += abs(sin(beat)) * 0.22 * cheer * lively;
	VERTEX.x += sin(TIME * 1.7 + phase) * 0.05 * VERTEX.y;
}

void fragment() {
	ALBEDO = tint * (cloth.y > 0.5 ? 1.25 : 1.0);
	ROUGHNESS = 0.9;
	// Down jackets: rolls with a seam every 9 cm. Gone before they get too fine.
	float roll = abs(sin(quilt * PI / 0.09));
	float seen = padded * (1.0 - smoothstep(0.2, 0.7, fwidth(quilt) / 0.09));
	float high = sqrt(roll) * 0.014 * seen;
	NORMAL = bump_normal(NORMAL, dFdx(VERTEX), dFdy(VERTEX), dFdx(high), dFdy(high));
	ALBEDO *= mix(1.0, mix(0.6, 1.05, smoothstep(0.0, 0.5, roll)), seen);
	SPECULAR = 0.2;
}
