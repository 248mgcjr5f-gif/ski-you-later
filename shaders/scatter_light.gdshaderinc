// Direct light for materials that let light in, such as snow and skin.
// Light that enters comes out again a little further on, so it wraps round the
// curve and creeps into the edge of a shadow. Each colour travels its own
// distance: blue goes furthest in snow, red in skin.
// This works in every renderer. Forward+ adds Godot's screen-space scattering.

vec3 scatter_diffuse(float n_dot_l, vec3 reach) {
	vec3 wrapped = clamp((vec3(n_dot_l) + reach) / (1.0 + reach), 0.0, 1.0);
	return wrapped / (1.0 + reach);  // Spread out, not added.
}

vec3 scatter_shadow(float lit, vec3 reach) {
	return pow(vec3(max(lit, 0.0001)), 1.0 / (1.0 + reach * 2.0));
}

// The usual GGX highlight, which a light() function has to add itself.
vec3 scatter_highlight(vec3 n, vec3 l, vec3 v, float roughness, vec3 f0) {
	vec3 h = normalize(l + v);
	float a = max(roughness * roughness, 0.002);
	float n_l = clamp(dot(n, l), 0.0, 1.0);
	float n_v = max(dot(n, v), 0.001);
	float n_h = clamp(dot(n, h), 0.0, 1.0);
	float d = (n_h * a * a - n_h) * n_h + 1.0;
	float ndf = a * a / (PI * d * d);
	float vis = 0.5 / mix(2.0 * n_l * n_v, n_l + n_v, a);
	vec3 fresnel = f0 + (1.0 - f0) * pow(1.0 - clamp(dot(l, h), 0.0, 1.0), 5.0);
	return ndf * vis * fresnel * n_l;
}
