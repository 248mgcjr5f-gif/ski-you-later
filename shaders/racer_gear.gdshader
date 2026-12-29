shader_type spatial;
render_mode sss_mode_skin;

#include "res://shaders/scatter_light.gdshaderinc"
#include "res://shaders/skin_relief.gdshaderinc"

// Helmet, goggles, face, gloves, boots, bindings, skis and poles.
// Colour alpha marks the paint that can be changed, and the vertex colour says
// whose it is: helmet, gloves and poles, boots, skis.

uniform vec3 part_colors[4] : source_color;
uniform vec3 skin_tone : source_color = vec3(1.0);
uniform float scatter : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic;

uniform sampler2D depth_map : filter_linear_mipmap;
uniform float relief_depth = 0.0024;  // In texture widths.

varying float skin;
varying flat vec3 paint;

void vertex() {
	skin = COLOR.r;
	paint = part_colors[clamp(int(COLOR.g * 8.0 + 0.5), 0, 3)];
}

void fragment() {
	vec2 uv = skin_relief(depth_map, vec3(0.0, 1.0, 0.0), UV, TANGENT, BINORMAL, NORMAL, VIEW, relief_depth * (1.0 - skin));
	float high = texture(depth_map, uv).g;
	vec4 color = texture(color_map, uv);
	vec4 detail = texture(detail_map, uv);
	// Alpha is stored from 0.25 up, so image compression keeps the colour under it.
	color.a = clamp((color.a - 0.25) / 0.75, 0.0, 1.0);
	detail.a = clamp((detail.a - 0.25) / 0.75, 0.0, 1.0);
	ALBEDO = color.rgb * mix(vec3(1.0), paint, color.a) * mix(vec3(1.0), skin_tone, skin);
	NORMAL_MAP = vec3(detail.rg, 1.0);
	ROUGHNESS = detail.b;
	METALLIC = detail.a;
	SPECULAR = 0.5;
	AO = mix(mix(0.5, 1.0, smoothstep(0.2, 0.5, high)), 1.0, skin);
	SSS_STRENGTH = 0.45 * skin * scatter;
}

void light() {
	vec3 reach = vec3(0.34, 0.17, 0.12) * skin * scatter;
	vec3 lit = scatter_shadow(ATTENUATION, reach) * LIGHT_COLOR;
	DIFFUSE_LIGHT += scatter_diffuse(dot(NORMAL, LIGHT), reach) * lit * (1.0 - METALLIC) / PI;
	vec3 f0 = mix(vec3(0.04), ALBEDO, METALLIC);
	SPECULAR_LIGHT += scatter_highlight(NORMAL, LIGHT, VIEW, ROUGHNESS, f0) * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
}
