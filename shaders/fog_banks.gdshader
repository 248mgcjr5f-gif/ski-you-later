shader_type fog;
// The mist for Forward+. Godot lights it, so trees throw shafts through it.

#include "res://shaders/fog_banks.gdshaderinc"

uniform vec3 mist_color : source_color = vec3(0.95);

void fog() {
	DENSITY = bank_at(WORLD_POSITION, TIME, 2.5);
	ALBEDO = mist_color;
}
