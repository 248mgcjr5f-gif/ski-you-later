#include "res://shaders/relief.gdshaderinc"

// Depth for a model with its own UVs. Seams, folds and buckles are a few
// millimetres deep, so three tries are enough to find what the eye hits.
vec2 skin_relief(sampler2D depth_map, vec3 channel, vec2 uv, vec3 tangent, vec3 binormal, vec3 n, vec3 view, float depth) {
	if (relief_steps == 0 || depth <= 0.0) {
		return uv;
	}
	vec2 slide = vec2(dot(view, tangent), -dot(view, binormal)) / max(dot(view, n), 0.35);
	vec2 at = uv;
	for (int i = 0; i < 3; i++) {
		at = uv - slide * (dot(texture(depth_map, at).rgb, channel) - 0.5) * depth;
	}
	return at;
}
