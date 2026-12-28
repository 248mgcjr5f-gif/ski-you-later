shader_type canvas_item;
// Motion blur. For every pixel it works out how far that bit of scenery moved
// across the screen while the shutter was open, and smears the picture along
// that path. Snow at your feet streaks, the mountains stay sharp, and so does
// the skier, because the camera travels along.
//
// The scenery is approximated as a sloping plane with a wall on each side, so
// it needs no depth buffer and also works in the browser and on nets and spray.
// race/motion_blur.gd fills in the uniforms. All positions are in view space.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float shutter = 0.0;          // Seconds.
uniform float darken = 0.0;           // At the edges, 0..1.
uniform int samples = 12;
uniform vec2 focal = vec2(1.0);       // Projection scale, x and y.
uniform vec3 camera_move;             // m/s
uniform vec3 camera_turn;             // rad/s
uniform vec3 ground_point;
uniform vec3 ground_normal = vec3(0.0, 1.0, 0.0);
uniform vec3 to_right = vec3(1.0, 0.0, 0.0);
uniform vec2 walls = vec2(20.0);      // Metres to the scenery left and right.
uniform vec3 feet;                    // The skier, who stays sharp.
uniform vec3 head;

const float FAR = 500.0;
const float LONGEST = 0.10;           // Longest streak, as a share of the height.

vec2 project(vec3 p) {
	return vec2(0.5) + vec2(p.x, -p.y) / max(-p.z, 0.25) * focal * 0.5;
}

float scenery_distance(vec3 ray) {
	float near = 1.0 / FAR;  // One over the distance, so mixing looks even.
	float down = dot(ray, ground_normal);
	float below = dot(ground_point, ground_normal);
	if (down < -0.0001) {
		near = max(near, down / below);
	}
	float side = dot(ray, to_right);
	float wall = abs(side) / (side > 0.0 ? walls.y : walls.x);
	float height = dot(ray / max(wall, 0.0001), ground_normal) - below;
	return 1.0 / max(near, wall * smoothstep(16.0, 6.0, height));
}

// 0 on the skier, 1 well away from them.
float off_skier(vec2 uv, vec2 a, vec2 b, float radius, float aspect) {
	vec2 stretch = vec2(aspect, 1.0);
	vec2 p = (uv - a) * stretch;
	vec2 along = (b - a) * stretch;
	float t = clamp(dot(p, along) / max(dot(along, along), 0.000001), 0.0, 1.0);
	return smoothstep(radius * 0.85, radius * 1.6, length(p - along * t));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = focal.y / focal.x;
	vec3 ray = vec3((uv.x - 0.5) * 2.0 / focal.x, (0.5 - uv.y) * 2.0 / focal.y, -1.0);
	vec3 p = ray * scenery_distance(ray);
	vec3 moved = (camera_move + cross(camera_turn, p)) * shutter * 0.5;
	vec2 path = project(p - moved) - project(p + moved);
	float size = length(path * vec2(aspect, 1.0));
	path *= min(1.0, LONGEST / max(size, 0.00001));

	vec2 a = project(feet);
	vec2 b = project(head);
	float radius = 0.64 / max(-feet.z, 0.5) * focal.y * 0.5;
	path *= off_skier(uv, a, b, radius, aspect);

	vec3 col = textureLod(screen, uv, 0.0).rgb;
	if (length(path) > 0.0008) {
		float jitter = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
		vec4 sum = vec4(col, 1.0) * 0.05;
		for (int i = 0; i < samples; i++) {
			vec2 at = uv + path * ((float(i) + jitter) / float(samples) - 0.5);
			float weight = off_skier(at, a, b, radius, aspect);  // Never smear the skier.
			sum += vec4(textureLod(screen, at, 0.0).rgb, 1.0) * weight;
		}
		col = sum.rgb / sum.a;
	}
	col *= 1.0 - darken * smoothstep(0.3, 0.85, length(uv - vec2(0.5)));
	COLOR = vec4(col, 1.0);
}
