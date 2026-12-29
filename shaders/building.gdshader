shader_type spatial;
// Boards, masonry or shingles on plain boxes, prisms and posts. The pattern is
// laid over the shape in metres, so no mesh needs UVs of its own.

#include "res://shaders/scatter_light.gdshaderinc"
#include "res://shaders/relief.gdshaderinc"

uniform vec3 color : source_color = vec3(0.5);
uniform float roughness = 0.85;
// Red: boards. Green: stone. Blue: shingles.
uniform sampler2D depth_map : repeat_enable, filter_linear_mipmap;
uniform vec3 channel = vec3(1.0, 0.0, 0.0);
uniform float depth = 0.05;       // Metres from joint to face.
uniform float tile = 2.0;         // Metres covered by the depth map.
uniform float turned = 0.0;       // 1 = boards stand up instead of lying down.
uniform float round_radius = 0.0; // Above 0 the pattern goes round a post.
uniform float relief_reach = 60.0;

varying vec3 at;       // Metres in the axes of the building.
varying vec3 facing;
varying vec3 eye;
varying vec3 sun;
varying float relief_sun;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	mat3 axes = mat3(MODEL_MATRIX[0].xyz / size.x, MODEL_MATRIX[1].xyz / size.y, MODEL_MATRIX[2].xyz / size.z);
	at = VERTEX * size;
	facing = NORMAL / size;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	eye = (CAMERA_POSITION_WORLD - world) * axes;
	sun = sun_direction * axes;
}

float height(vec2 uv, float mip) {
	return dot(textureLod(depth_map, uv, mip).rgb, channel);
}

void fragment() {
	vec3 n = normalize(facing);
	// Which way the pattern runs: right goes along it, down goes down the wall.
	vec3 right;
	vec3 down;
	vec2 uv;
	if (round_radius > 0.0) {
		vec2 out_dir = normalize(at.xz + vec2(1e-5));
		right = vec3(out_dir.y, 0.0, -out_dir.x);
		down = vec3(0.0, -1.0, 0.0);
		uv = vec2(atan(at.x, at.z) * round_radius, -at.y);
	} else if (abs(n.y) > max(abs(n.x), abs(n.z))) {
		right = vec3(0.0, 0.0, 1.0);
		down = vec3(at.x < 0.0 ? -1.0 : 1.0, 0.0, 0.0);
		uv = vec2(at.z, abs(at.x));
	} else {
		right = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		down = vec3(0.0, -1.0, 0.0);
		uv = vec2(dot(at, right), -at.y);
	}
	if (turned > 0.5) {
		uv = uv.yx;
		vec3 swap = right;
		right = down;
		down = swap;
	}
	uv /= tile;
	// Taken from the position, not from uv, which jumps at the edges.
	vec2 dx = vec2(dot(dFdx(at), right), dot(dFdx(at), down)) / tile;
	vec2 dy = vec2(dot(dFdy(at), right), dot(dFdy(at), down)) / tile;

	float mip = max(0.0, log2(512.0 * min(length(dx), length(dy)) + 1e-6) + 0.5);

	relief_sun = 1.0;
	float fade = relief_steps > 0 ? relief_fade(length(eye), relief_reach) : 0.0;
	if (fade > 0.0) {
		float size = depth * fade / tile;
		vec3 slant3 = relief_slant(normalize(eye), n, 0.2);
		vec2 slant = vec2(dot(slant3, right), dot(slant3, down)) * size;
		// Joints are cut into the wall, so the walk only goes inwards.
		float stride = 1.0 / float(relief_steps);
		float level = 1.0;
		float gap = 0.0;
		float h = 0.0;
		for (int i = 0; i <= relief_steps; i++) {
			h = height(uv + slant * (level - 1.0), mip);
			if (h >= level) {
				break;
			}
			gap = level - h;
			level -= stride;
		}
		level += stride * clamp((h - level) / max(h - level + gap, 1e-5), 0.0, 1.0);
		uv += slant * (level - 1.0);

		vec3 sun3 = relief_slant(normalize(sun), n, 0.2);
		vec2 to_sun = vec2(dot(sun3, right), dot(sun3, down)) * size;
		int stops = 1 + relief_steps / 3;
		float hidden = 0.0;
		for (int i = 1; i <= stops; i++) {
			float rise = (1.0 - level) * float(i) / float(stops + 1);
			hidden = max(hidden, height(uv + to_sun * rise, mip) - level - rise);
		}
		relief_sun = 1.0 - smoothstep(0.03, 0.25, hidden) * fade * 0.9;
	}

	float h = height(uv, mip);
	// The slope of the depth map, measured over at least one pixel.
	float reach = max(0.004, max(length(dx), length(dy)));
	float along = height(uv + vec2(reach, 0.0), mip) - height(uv - vec2(reach, 0.0), mip);
	float across = height(uv + vec2(0.0, reach), mip) - height(uv - vec2(0.0, reach), mip);
	vec3 bumped = normalize(n - (right * along + down * across) * depth / (2.0 * reach * tile));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(MODEL_NORMAL_MATRIX * bumped), 0.0)).xyz);

	float open = smoothstep(0.1, 0.7, h);
	ALBEDO = color * mix(0.35, 1.08, open);
	AO = mix(0.4, 1.0, open);
	ROUGHNESS = roughness;
	SPECULAR = 0.3;
}

void light() {
	float lit = ATTENUATION * (LIGHT_IS_DIRECTIONAL ? relief_sun : 1.0);
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * lit * LIGHT_COLOR / PI;
	SPECULAR_LIGHT += scatter_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, vec3(0.03)) * lit * LIGHT_COLOR * SPECULAR_AMOUNT;
}
