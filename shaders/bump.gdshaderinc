// Tilts a normal to follow a height that is worked out in the shader itself.
// dx, dy: how the view position changes from pixel to pixel. h_x, h_y: the same
// for the height, in metres.
vec3 bump_normal(vec3 n, vec3 dx, vec3 dy, float h_x, float h_y) {
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 slope = sign(det) * (h_x * r1 + h_y * r2);
	return normalize(max(abs(det), 1e-9) * n - slope);
}
