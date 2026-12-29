shader_type canvas_item;
// Paints one ski's trench into the picture that shapes the snow: slope in red
// and green, height in blue. UV.x runs across, -1 to 1. COLOR holds the direction
// across (red, green) and the depth (blue); UV.y is half the painted width.

const float NEUTRAL = 128.0 / 255.0;

// A flat bottom, steep sides and a bank of pushed-up snow. The trench takes up
// the middle half of the painted width.
float profile(float x, float depth) {
	x = abs(x);
	float bank = smoothstep(0.42, 0.62, x) * smoothstep(1.0, 0.66, x);
	return depth * (bank * 0.55 - smoothstep(0.52, 0.34, x));
}

varying flat vec3 made;

void vertex() {
	made = COLOR.rgb;
}

void fragment() {
	float x = UV.x;
	float depth = made.b * 0.2;
	float height = profile(x, depth);
	float slope = (profile(x + 0.04, depth) - profile(x - 0.04, depth)) / (0.08 * max(UV.y, 0.05));
	vec2 across = made.rg * 2.0 - 1.0;
	COLOR = vec4(clamp(across * slope / 4.0, -0.5, 0.49) + NEUTRAL, height / 0.4 + NEUTRAL, 1.0 - smoothstep(0.88, 1.0, abs(x)));
}
