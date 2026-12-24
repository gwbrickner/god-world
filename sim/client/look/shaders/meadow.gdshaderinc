// The colour of the open ground, shared by the ground itself and the grass that stands on it,
// so that the two grow into each other. It began as the look test's ground.gdshader.
#include "paint.gdshaderinc"
#include "world.gdshaderinc"

uniform vec3 grass : source_color;
uniform vec3 near_hills : source_color;
uniform vec3 path_color : source_color;
// Longer grass in patches, a little greener in every season.
uniform vec3 meadow : source_color;
// What grass turns into in autumn, and in a drought.
uniform vec3 straw : source_color;
uniform float parched = 0.0;
global uniform float turning;
// Marks from the world: red is worn by feet, green the shade beside walls and under trees.
uniform sampler2D marks_map : hint_default_black, filter_linear, repeat_disable;
// The middle of the marks, x and z, and how wide they reach.
uniform vec3 marks_area = vec3(0.0, 0.0, 1.0);

// Where trees stand close, from 0 to 1 (forest_floor.gd), and how wide that picture reaches.
uniform sampler2D wood_map : hint_default_black, filter_linear, repeat_disable;
uniform float wood_area = 1.0;

float wood_at(vec2 at) {
	return texture(wood_map, at / wood_area + 0.5).r;
}

vec2 marks_at(vec2 at) {
	return texture(marks_map, (at - marks_area.xy) / marks_area.z + 0.5).rg;
}

// The same, for a surface that has a slope from it. The texture unit goes from one point to the
// next in 256 steps, and in low sun each of them was a line on the ground.
vec2 even_marks_at(vec2 at) {
	ivec2 size = textureSize(marks_map, 0);
	vec2 spot = ((at - marks_area.xy) / marks_area.z + 0.5) * vec2(size) - 0.5;
	ivec2 i = ivec2(floor(spot));
	vec2 f = spot - floor(spot);
	ivec2 last = size - 1;
	vec2 a = texelFetch(marks_map, clamp(i, ivec2(0), last), 0).rg;
	vec2 b = texelFetch(marks_map, clamp(i + ivec2(1, 0), ivec2(0), last), 0).rg;
	vec2 c = texelFetch(marks_map, clamp(i + ivec2(0, 1), ivec2(0), last), 0).rg;
	vec2 d = texelFetch(marks_map, clamp(i + ivec2(1, 1), ivec2(0), last), 0).rg;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 meadow_color(vec2 at, float height, float stroke, float shade) {
	float open_grass = 1.0 - snow_cover;
	// Long soft drifts that lie along the land and follow its height.
	vec3 lie = vec3(dot(at, vec2(0.89, 0.45)) * 0.13, height * 0.35, dot(at, vec2(-0.45, 0.89)) * 0.42);
	float drift = noise3(lie) * 0.6 + noise3(lie * 2.1 + 5.0) * 0.4;
	vec3 color = mix(grass, near_hills, smoothstep(0.30, 0.80, drift) * 0.34);
	// Wide darker and lighter land, which shows from high up.
	float land = noise3(vec3(at.x * 0.045 + 3.0, 12.0, at.y * 0.055));
	color *= mix(vec3(0.86, 0.92, 0.90), vec3(1.10, 1.06, 0.98), smoothstep(0.25, 0.75, land));
	// Meadow and drier spots, in big uneven shapes with a painted edge. Smaller spots break
	// them up, or they'd lie there like a rug.
	float broken = patches(vec3(at.x * 0.52, 21.0, at.y * 0.61)) - 0.5;
	float field = patches(vec3(at.x * 0.085, 3.0, at.y * 0.11)) + (stroke - 0.5) * 0.05 + broken * 0.20;
	float dry = patches(vec3(at.x * 0.13 + 40.0, 8.0, at.y * 0.10)) + (stroke - 0.5) * 0.05 + broken * 0.42;
	color = mix(color, meadow, smoothstep(0.46, 0.58, field) * 0.95 * open_grass);
	color = mix(color, mix(near_hills, path_color, 0.22), smoothstep(0.60, 0.72, dry - 0.04) * 0.75 * open_grass);
	// Clover: low, dark and round, in spots of a few steps across.
	float clover = patches(vec3(at.x * 0.31 + 9.0, 15.0, at.y * 0.29)) + broken * 0.22;
	float leaves = noise3(vec3(at.x * 7.0, 2.0, at.y * 7.0));
	vec3 low = mix(meadow * vec3(0.72, 0.86, 0.80), meadow * vec3(0.90, 1.02, 0.86), smoothstep(0.42, 0.62, leaves));
	color = mix(color, low, smoothstep(0.57, 0.64, clover) * 0.75 * open_grass);
	// Autumn turns it in patches, some to straw and some only to olive. A drought gets it all.
	float turned = patches(vec3(at.x * 0.21 + 17.0, 27.0, at.y * 0.24)) + broken * 0.30 + (stroke - 0.5) * 0.06;
	vec3 olive = mix(color, straw, 0.35) * vec3(0.92, 0.88, 0.74);
	color = mix(color, mix(olive, straw, smoothstep(0.48, 0.64, turned)), turning * 0.80 * open_grass);
	color = mix(color, straw * mix(0.88, 1.08, turned), parched * (0.62 + 0.38 * smoothstep(0.35, 0.60, turned)) * open_grass);
	// Moss, where the sun hardly comes.
	float moss = smoothstep(0.18, 0.75, shade + broken * 0.5);
	color = mix(color, meadow * vec3(0.70, 0.80, 0.62), moss * 0.60 * open_grass);
	return color;
}
