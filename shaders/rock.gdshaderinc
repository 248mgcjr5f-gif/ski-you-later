// Photographed rock projected from the two sides, so cliffs never stretch.
// Texture channels: red and green hold the surface bumps, blue the brightness,
// alpha the roughness, stored from 0.25 (polished) to 1 (dull).
// dx and dy: how p changes from one pixel to the next, dFdx(p) and dFdy(p).
void rock_detail(sampler2D tex, vec3 p, vec3 dx, vec3 dy, vec3 n, float scale, out vec3 bump, out float tone, out float rough) {
	vec2 w = n.zx * n.zx;
	w /= w.x + w.y + 0.0001;
	vec2 flip = vec2(1.0, -1.0) * scale;
	vec4 front = textureGrad(tex, p.xy * flip, dx.xy * flip, dy.xy * flip);
	vec4 side = textureGrad(tex, p.zy * flip, dx.zy * flip, dy.zy * flip);
	tone = (front.b * w.x + side.b * w.y) * 2.0;
	rough = clamp(((front.a * w.x + side.a * w.y) - 0.25) / 0.75, 0.0, 1.0);
	vec2 a = (front.rg * 2.0 - 1.0) * w.x;
	vec2 b = (side.rg * 2.0 - 1.0) * w.y;
	bump = vec3(a.x, a.y + b.y, b.x);
}

// Height of the rock, 0 to 1, seen from the side it faces most. channel picks
// the kind of rock in the depth map, mip the size of the map to read.
float rock_height(sampler2D depth_map, vec3 channel, vec3 p, vec3 n, float scale, float mip) {
	vec2 uv = abs(n.z) > abs(n.x) ? p.xy : p.zy;
	return dot(textureLod(depth_map, uv * vec2(1.0, -1.0) * scale, mip).rgb, channel);
}
