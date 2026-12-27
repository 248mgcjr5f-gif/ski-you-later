shader_type sky;
// Two versions of one photographed sky: a small HDR one that lights the scene,
// and a sharp one for the camera. Only the upper half is ever visible.

uniform sampler2D panorama : source_color, repeat_enable, filter_linear;
uniform sampler2D light_panorama : repeat_enable, filter_linear;
uniform float turn = 0.0;            // Lines the photographed sun up with the light.
uniform float visible_part = 0.51953;  // Share of the full panorama in the sharp image.
uniform float energy = 1.0;
uniform float sun_glow = 2.0;
uniform vec3 haze : source_color = vec3(0.8);
uniform float haze_height = 0.12;

void sky() {
	float u = atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.5 + turn;
	float v = acos(clamp(EYEDIR.y, -1.0, 1.0)) / PI;
	if (AT_CUBEMAP_PASS) {
		vec3 light = texture(light_panorama, vec2(u, min(v, 0.5))).rgb * energy;
		// The snow below throws light back up.
		COLOR = mix(light, haze * 0.75, smoothstep(0.02, -0.12, EYEDIR.y));
	} else {
		vec3 c = textureLod(panorama, vec2(u, min(v / visible_part, 0.998)), 0.0).rgb * energy;
		float near_sun = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		c += LIGHT0_COLOR * sun_glow * (pow(near_sun, 900.0) * 6.0 + pow(near_sun, 60.0) * 0.18);
		COLOR = mix(haze, c, smoothstep(-0.01, haze_height, EYEDIR.y));
	}
}
