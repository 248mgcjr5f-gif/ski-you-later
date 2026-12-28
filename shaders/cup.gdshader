shader_type spatial;
render_mode unshaded, cull_disabled;
// Polished metal. Snow all around would reflect as one even colour, so the cup
// reflects a small studio instead: bright snow, a dark treeline, two tall lamps.

uniform vec3 metal : source_color = vec3(0.97, 0.74, 0.27);

void fragment() {
	vec3 n = normalize(FRONT_FACING ? NORMAL : -NORMAL);
	vec3 r = reflect(-VIEW, n);
	// Snow below, a dark line of forest at eye height, sky above.
	float horizon = mix(0.95, 0.12, smoothstep(-0.55, -0.12, r.y));
	horizon = mix(horizon, 0.9, smoothstep(0.02, 0.3, r.y));
	float lamp = smoothstep(0.10, 0.03, abs(r.x + 0.62)) + 0.7 * smoothstep(0.07, 0.02, abs(r.x - 0.48));
	float edge = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 4.0);
	vec3 deep = metal * metal * 0.22;
	vec3 color = mix(deep, metal, horizon * 0.85);
	color += metal * edge * 0.35 + mix(metal, vec3(1.0), 0.75) * lamp;
	ALBEDO = FRONT_FACING ? color : color * 0.45;
}
