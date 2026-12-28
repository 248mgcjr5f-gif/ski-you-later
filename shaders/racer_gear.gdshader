shader_type spatial;
// Helmet, goggles, face, gloves, boots, bindings, skis and poles.
// Colour alpha marks the parts that take the team colour.

uniform vec3 team_color : source_color = vec3(1.0, 0.35, 0.12);
uniform vec3 skin_tone : source_color = vec3(1.0);
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic;

void fragment() {
	vec4 color = texture(color_map, UV);
	vec4 detail = texture(detail_map, UV);
	// Alpha is stored from 0.25 up, so image compression keeps the colour under it.
	color.a = clamp((color.a - 0.25) / 0.75, 0.0, 1.0);
	detail.a = clamp((detail.a - 0.25) / 0.75, 0.0, 1.0);
	ALBEDO = color.rgb * mix(vec3(1.0), team_color, color.a) * mix(vec3(1.0), skin_tone, COLOR.r);
	NORMAL_MAP = vec3(detail.rg, 1.0);
	ROUGHNESS = detail.b;
	METALLIC = detail.a;
	SPECULAR = 0.5;
}
