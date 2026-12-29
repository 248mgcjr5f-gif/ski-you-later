// Depth maps. A ray from the camera is followed down into the depth map, so
// bumps hide what lies behind them and slide past each other as you move. A
// second, shorter walk towards the sun gives them a shadow.
//
// Heights are in metres around the real surface: half goes up, half goes down,
// so skis neither float nor sink. Everything fades out with distance, and past
// that distance the walks are skipped and cost nothing.

// Set from the graphics quality in autoload/settings.gd. 0 = no depth.
global uniform int relief_steps;
// Points at the sun. Set in race/track_mood.gd.
global uniform vec3 sun_direction;

// Metres to go sideways for each metre up along a direction. steepest keeps
// very flat views from smearing.
vec3 relief_slant(vec3 direction, vec3 n, float steepest) {
	float up = dot(direction, n);
	return (direction - n * up) / max(up, steepest);
}

float relief_fade(float dist, float reach) {
	return 1.0 - smoothstep(reach * 0.5, reach, dist);
}
