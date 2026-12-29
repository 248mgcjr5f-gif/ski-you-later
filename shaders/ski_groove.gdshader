shader_type spatial;
render_mode cull_disabled;
// The two grooves a skier leaves. UV.x runs across one groove from -1 to 1. Its
// depth is worked out here: a rounded channel with a small bank on each side.

#include "res://shaders/relief.gdshaderinc"

uniform vec3 color : source_color = vec3(0.42, 0.52, 0.68);
uniform float half_width = 0.05;  // Metres.
uniform float depth = 0.035;

// Where the snow itself is pressed in: middle x and z, and radius.
global uniform vec3 pressed_circle;

varying vec3 world_pos;
varying vec3 across;

void vertex() {
	world_pos = VERTEX;  // The mesh is built in world space.
	across = TANGENT;
}

float bed(float x) {
	return -smoothstep(0.85, 0.35, abs(x));
}

void fragment() {
	float x = UV.x;
	vec3 view = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec3 side = normalize(across);
	float slide = dot(view, side) / max(view.y, 0.2) * depth / half_width;
	if (relief_steps > 0) {
		for (int i = 0; i < 3; i++) {
			x = UV.x + slide * bed(x);
		}
	}
	float deep = -bed(x);
	float slope = (bed(x + 0.08) - bed(x - 0.08)) / 0.16 * depth / half_width;
	vec3 n = normalize(vec3(0.0, 1.0, 0.0) - side * slope);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(vec3(0.9, 0.94, 1.0), color, deep);
	ALPHA = mix(0.75 * smoothstep(1.0, 0.7, abs(UV.x)), 0.6, deep) * smoothstep(1.02, 0.95, abs(UV.x));
	ALPHA *= smoothstep(pressed_circle.z * 0.84, pressed_circle.z, distance(world_pos.xz, pressed_circle.xy) + 0.001);
	ROUGHNESS = 0.6;
}
