// Photographed rock projected from the two sides, so cliffs never stretch.
// Texture channels: red and green hold the surface bumps, blue the brightness.
void rock_detail(sampler2D tex, vec3 p, vec3 n, float scale, out vec3 bump, out float tone) {
	vec2 w = n.zx * n.zx;
	w /= w.x + w.y + 0.0001;
	vec3 front = texture(tex, vec2(p.x, -p.y) * scale).rgb;
	vec3 side = texture(tex, vec2(p.z, -p.y) * scale).rgb;
	tone = (front.b * w.x + side.b * w.y) * 2.0;
	vec2 a = (front.rg * 2.0 - 1.0) * w.x;
	vec2 b = (side.rg * 2.0 - 1.0) * w.y;
	bump = vec3(a.x, a.y + b.y, b.x);
}
