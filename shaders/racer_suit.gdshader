shader_type spatial;
// Skin-tight race suit and start bib. The zone map says which panel each spot
// belongs to (red = team colour, green = dark, blue = bib, rest = white), so
// one set of textures dresses every racer.

#include "res://shaders/skin_relief.gdshaderinc"

uniform vec3 team_color : source_color = vec3(1.0, 0.35, 0.12);
uniform vec3 dark_color : source_color = vec3(0.03, 0.04, 0.07);
uniform int number = 1;
uniform sampler2D zone_map : filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic;
uniform sampler2D depth_map : filter_linear_mipmap;
uniform float relief_depth = 0.0024;  // In texture widths.
uniform sampler2D bib_prints : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D knit : repeat_enable, filter_linear_mipmap_anisotropic;

void fragment() {
	vec2 uv = skin_relief(depth_map, vec3(1.0, 0.0, 0.0), UV, TANGENT, BINORMAL, NORMAL, VIEW, relief_depth);
	float high = texture(depth_map, uv).r;
	vec4 zone = texture(zone_map, uv);
	zone.a = (zone.a - 0.25) / 0.75;
	vec3 detail = texture(detail_map, uv).rgb;
	float light = clamp(1.0 - zone.r - zone.g - zone.b, 0.0, 1.0);

	int cell = clamp(number - 1, 0, 11);
	vec2 at = clamp(UV2, vec2(0.004), vec2(0.996));
	vec2 print_uv = (at + vec2(float(cell % 4), float(cell / 4))) * vec2(0.25, 1.0 / 3.0);
	vec3 bib = textureGrad(bib_prints, print_uv, dFdx(UV2) * vec2(0.25, 1.0 / 3.0), dFdy(UV2) * vec2(0.25, 1.0 / 3.0)).rgb;

	vec3 color = team_color * zone.r + dark_color * zone.g + bib * zone.b + vec3(0.86) * light;
	ALBEDO = color * mix(0.55, 1.0, zone.a);
	AO = zone.a * mix(0.55, 1.0, smoothstep(0.2, 0.5, high));

	vec2 weave = (texture(knit, uv * 46.0).rg - 0.5) * mix(0.55, 0.25, zone.b);
	NORMAL_MAP = vec3(clamp(detail.rg + weave, 0.0, 1.0), 1.0);
	ROUGHNESS = detail.b;
	SPECULAR = 0.45;
	// Stretch fabric catches light at grazing angles.
	RIM = 0.35 * (1.0 - zone.b);
	RIM_TINT = 0.6;
}
