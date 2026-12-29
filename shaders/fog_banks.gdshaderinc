// Where the mist lies: banks that hug the course and drift with the wind. Used
// by both kinds of fog, so desktop and browser show the same banks.

// Height of the snow and position of the centreline, one texel per 2 metres.
uniform sampler2D valley : filter_nearest, repeat_disable;
uniform float valley_start = 40.0;  // Metres of course before the first texel.
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 eye;                   // The camera, in world space.
uniform float bank_density = 0.03;
uniform float bank_height = 6.0;    // Metres in which the mist thins out.
uniform float cover = 0.5;          // Share of the course under mist.
uniform vec2 drift = vec2(1.0, 0.4);

// step_size: metres between two samples. Wisps smaller than that are blurred
// away, or they would flicker.
float bank_at(vec3 p, float time, float step_size) {
	float at = clamp((valley_start - p.z) * 0.5, 0.0, float(textureSize(valley, 0).x) - 1.001);
	int i = int(at);
	vec2 ground = mix(texelFetch(valley, ivec2(i, 0), 0).rg, texelFetch(valley, ivec2(i + 1, 0), 0).rg, at - float(i));
	float height = p.y - ground.r;
	if (height > bank_height * 3.5) {
		return 0.0;
	}
	vec2 q = p.xz + drift * time;
	// Large banks, broken up by smaller wisps that lean over with height.
	float bank = textureLod(noise, q * 0.0042, clamp(log2(step_size * 1.1), 0.0, 4.0)).r;
	float wisp = textureLod(noise, (q + vec2(height * 1.7, height)) * 0.023, clamp(log2(step_size * 5.9), 0.0, 5.0)).r;
	float shape = bank * 0.68 + wisp * 0.32;
	float edge = 1.0 - cover;
	shape = smoothstep(edge - 0.1, edge + 0.3, shape * 1.6 - 0.3);
	// The tops billow. Along the sides of the valley the mist lies thicker.
	float top = bank_height * (0.55 + 0.9 * wisp);
	// Down to nothing at the top, or the mist ends in a hard line there.
	float layer = exp(-max(height, 0.0) / top) * smoothstep(3.5, 2.0, height / bank_height);
	float side = 1.0 + 0.8 * smoothstep(12.0, 45.0, abs(p.x - ground.g));
	// Clear air around the camera, so the skier and the snow ahead stay sharp.
	float near = smoothstep(7.0, 32.0, distance(p, eye));
	return bank_density * shape * layer * side * near;
}
