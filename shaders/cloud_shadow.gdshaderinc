// Shadows of clouds that drift over the course and the mountains. The same sum
// is worked out in track/track_mood.gd, so keep the two equal.

// Where the clouds are now (x, y), how dark their shadow is (z), and how much
// sun gets through at the camera (w). The sun lamp itself is dimmed by w, which
// covers everything without this file, so here it is divided out again.
global uniform vec4 cloud_shadow;

float cloud_light(vec3 p, vec3 to_sun) {
	vec2 q = (p.xz - to_sun.xz / max(to_sun.y, 0.3) * p.y + cloud_shadow.xy) * 0.016;
	q += 0.9 * sin(q.yx * vec2(1.3, 1.1) + vec2(1.0, 0.0));
	float f = sin(q.x) + sin(q.y * 1.17 + 2.0) + 0.45 * sin(q.x * 2.3 + q.y * 1.9);
	return (1.0 - cloud_shadow.z * smoothstep(-0.1, 1.0, f)) / max(cloud_shadow.w, 0.1);
}
