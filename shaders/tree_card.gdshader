shader_type spatial;
render_mode cull_disabled;

#include "res://shaders/relief.gdshaderinc"

// Snowy firs rendered from a scanned tree onto three crossed cards. The second
// texture stores which way the branches faced, so they still catch the sun.

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_map : filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_map : filter_linear_mipmap, repeat_disable;
// How far the branches stand out, as a part of the width of one card.
uniform float crown_depth = 0.26;
uniform vec2 texture_size = vec2(2040.0, 2048.0);

varying vec3 card_front;
varying vec3 card_right;
varying vec3 world_pos;
varying float shade;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	shade = fract(sin(dot(origin.xz, vec2(12.9, 78.2))) * 43758.5);
	VERTEX.x += sin(TIME * 1.3 + origin.x) * 0.0015 * VERTEX.y * VERTEX.y;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	card_front = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	card_right = normalize(cross(vec3(0.0, 1.0, 0.0), card_front));
}

void fragment() {
	// Small copies of the texture average the twigs away. Win them back.
	vec2 texel = UV * texture_size;
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel)))));
	vec3 to_camera = normalize(CAMERA_POSITION_WORLD - world_pos);
	float facing = abs(dot(card_front, normalize(vec3(to_camera.x, 0.0, to_camera.z))));
	vec3 front = dot(card_front, to_camera) < 0.0 ? -card_front : card_front;
	vec2 cell = floor(UV * vec2(3.0, 2.0));
	// Slide each branch by how far it stands out from the card, so the crown
	// turns as you pass it. Three tries settle on the branch in front.
	vec2 uv = UV;
	if (relief_steps > 0) {
		vec2 slide = vec2(dot(to_camera, card_right), -to_camera.y * 0.5) / max(dot(to_camera, front), 0.35);
		for (int i = 0; i < 3; i++) {
			float high = max(texture(depth_map, uv).r - 0.35, 0.0);
			uv = UV - slide * high * crown_depth * vec2(1.0 / 3.0, 1.0 / 3.0);
			uv = clamp(uv, (cell + 0.006) / vec2(3.0, 2.0), (cell + 0.994) / vec2(3.0, 2.0));
		}
	}
	vec2 uv_dx = dFdx(UV);
	vec2 uv_dy = dFdy(UV);
	vec4 c = textureGrad(albedo_map, uv, uv_dx, uv_dy);
	float high = textureGrad(depth_map, uv, uv_dx, uv_dy).r;
	ALPHA = c.a * (1.0 + mip * 0.3) * smoothstep(0.10, 0.34, facing);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALBEDO = c.rgb * mix(vec3(0.82, 0.90, 0.92), vec3(1.08, 1.05, 0.98), shade);
	vec3 t = textureGrad(normal_map, uv, uv_dx, uv_dy).rgb * 2.0 - 1.0;
	vec3 n = normalize(card_right * t.x + vec3(0.0, 1.0, 0.0) * t.y + front * t.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	// Little daylight reaches the gaps between the branches.
	float open = smoothstep(0.15, 0.75, high);
	ALBEDO *= mix(0.62, 1.05, open);
	AO = mix(0.45, 1.0, open);
	BACKLIGHT = vec3(0.12, 0.13, 0.11);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
