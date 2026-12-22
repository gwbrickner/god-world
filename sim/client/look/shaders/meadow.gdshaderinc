// The colour of the open ground, shared by the ground itself and the grass that stands on it,
// so that the two grow into each other. It began as the look test's ground.gdshader.
#include "paint.gdshaderinc"
#include "world.gdshaderinc"

uniform vec3 grass : source_color;
uniform vec3 near_hills : source_color;
uniform vec3 path_color : source_color;
// Longer grass in patches, a little greener in every season.
uniform vec3 meadow : source_color;
// Marks from the world: red is worn by feet, green the shade beside walls and under trees.
uniform sampler2D marks_map : hint_default_black, filter_linear, repeat_disable;
// The middle of the marks, x and z, and how wide they reach.
uniform vec3 marks_area = vec3(0.0, 0.0, 1.0);

vec2 marks_at(vec2 at) {
	return texture(marks_map, (at - marks_area.xy) / marks_area.z + 0.5).rg;
}

vec3 meadow_color(vec2 at, float height, float stroke, float shade) {
	float open_grass = 1.0 - snow_cover;
	// Long soft drifts that lie along the land and follow its height.
	vec3 lie = vec3(dot(at, vec2(0.89, 0.45)) * 0.13, height * 0.35, dot(at, vec2(-0.45, 0.89)) * 0.42);
	float drift = noise3(lie) * 0.6 + noise3(lie * 2.1 + 5.0) * 0.4;
	vec3 color = mix(grass, near_hills, smoothstep(0.30, 0.80, drift) * 0.34);
	// Meadow and drier spots, in big uneven shapes with a painted edge. Smaller spots break
	// them up, or they'd lie there like a rug.
	float broken = patches(vec3(at.x * 0.52, 21.0, at.y * 0.61)) - 0.5;
	float field = patches(vec3(at.x * 0.085, 3.0, at.y * 0.11)) + (stroke - 0.5) * 0.05 + broken * 0.20;
	float dry = patches(vec3(at.x * 0.13 + 40.0, 8.0, at.y * 0.10)) + (stroke - 0.5) * 0.05 + broken * 0.42;
	color = mix(color, meadow, smoothstep(0.46, 0.58, field) * 0.85 * open_grass);
	color = mix(color, mix(near_hills, path_color, 0.22), smoothstep(0.60, 0.72, dry - 0.04) * 0.58 * open_grass);
	// Clover: low, dark and round, in spots of a few steps across.
	float clover = patches(vec3(at.x * 0.31 + 9.0, 15.0, at.y * 0.29)) + broken * 0.22;
	float leaves = noise3(vec3(at.x * 7.0, 2.0, at.y * 7.0));
	vec3 low = mix(meadow * vec3(0.72, 0.86, 0.80), meadow * vec3(0.90, 1.02, 0.86), smoothstep(0.42, 0.62, leaves));
	color = mix(color, low, smoothstep(0.57, 0.64, clover) * 0.75 * open_grass);
	// Moss, where the sun hardly comes.
	float moss = smoothstep(0.18, 0.75, shade + broken * 0.5);
	color = mix(color, meadow * vec3(0.70, 0.80, 0.62), moss * 0.60 * open_grass);
	return color;
}
