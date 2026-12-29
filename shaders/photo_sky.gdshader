shader_type sky;
// Two versions of one photographed sky: a small HDR one that lights the scene,
// and a sharp one for the camera. Only the upper half is ever visible.

uniform sampler2D panorama : source_color, repeat_enable, filter_linear;
uniform sampler2D light_panorama : repeat_enable, filter_linear;
uniform float turn = 0.0;            // Lines the photographed sun up with the light.
uniform float visible_part = 0.51953;  // Share of the full panorama in the sharp image.
uniform float energy = 1.0;
uniform float highlights : hint_range(0.0, 1.0) = 1.0;  // How much HDR range the visible sky gets.
uniform float sun_glow = 2.0;
uniform vec3 sun_color : source_color = vec3(1.0);
// Not taken from the light itself: that changes when a cloud passes, and every
// change of the light would make Godot bake all reflections again.
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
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
		// The sharp photo is cut off at white. Take the missing brightness of the
		// sun and the cloud edges from the HDR version.
		vec3 hdr = texture(light_panorama, vec2(u, min(v, 0.5))).rgb * energy;
		float white = min(c.r, min(c.g, c.b)) / max(energy, 0.01);  // Leaves blue sky alone.
		float gain = max(hdr.r, max(hdr.g, hdr.b)) / max(max(c.r, max(c.g, c.b)), 0.01);
		c *= mix(1.0, clamp(gain, 1.0, 12.0), smoothstep(0.62, 0.95, white) * highlights);
		float near_sun = max(dot(EYEDIR, to_sun), 0.0);
		c += sun_color * sun_glow * (pow(near_sun, 900.0) * 6.0 + pow(near_sun, 60.0) * 0.18);
		COLOR = mix(haze, c, smoothstep(-0.01, haze_height, EYEDIR.y));
	}
}
