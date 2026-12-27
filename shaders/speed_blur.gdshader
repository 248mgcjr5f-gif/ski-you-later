shader_type canvas_item;
// Full-screen radial blur: a cheap, tunable stand-in for motion blur.
// The centre of the screen, where the player is looking, stays sharp.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 center = vec2(0.5, 0.45);

const int SAMPLES = 10;

void fragment() {
	vec2 dir = SCREEN_UV - center;
	float edge = smoothstep(0.18, 0.75, length(dir));
	vec2 stride = dir * edge * strength * 0.11 / float(SAMPLES);
	float jitter = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < SAMPLES; i++) {
		sum += textureLod(screen, SCREEN_UV - stride * (float(i) + jitter), 0.0).rgb;
	}
	vec3 col = sum / float(SAMPLES);
	col *= 1.0 - edge * strength * 0.25;
	COLOR = vec4(col, 1.0);
}
