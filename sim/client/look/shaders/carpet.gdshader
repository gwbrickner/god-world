shader_type spatial;
// The grass around the camera. Every instance belongs to a small square of the island: which one
// follows the camera, and how the tuft in it looks comes from the square alone. So it stands
// still while the camera moves, and costs the same everywhere. It gets lower and thinner with
// distance until it's gone, and there's no line where it ends.
render_mode specular_disabled, cull_disabled;

#include "meadow.gdshaderinc"
#include "wind.gdshaderinc"
#include "traces.gdshaderinc"
#include "scorch.gdshaderinc"

// Where nothing grows: any more than nothing.
uniform sampler2D taken_map : filter_linear, repeat_disable;
uniform float taken_area = 128.0;
uniform sampler2D height_map : filter_linear, repeat_disable;
// From the middle of the first point of the heights to that of the last one, in metres.
uniform float height_area = 1.0;
uniform float height_points = 2.0;
// The first of the squares that are drawn, how many there are in a row, and the camera.
uniform ivec2 first;
uniform int in_a_row = 1;
uniform vec3 camera_at;
uniform float spacing = 0.3;
uniform float reach = 22.0;
// How much of it there is in this season, and the strength from effects.json.
uniform float share = 1.0;
// 1 for the low, dense grass right in front of the camera. It has no gaps.
uniform float closed = 0.0;
// As for the ground: nothing stands in the water.
uniform float puddles = 0.0;

// The whole tuft has one colour, so it's mixed here and not for every pixel.
varying flat vec3 own_color;
varying flat vec3 cloud;
varying float tip;
varying flat float tone;
varying flat float shade;
varying flat float blows;

// No blade reaches farther from the middle of its tuft, in metres.
const float WIDEST = 0.8;

// Whether anything of a tuft here can be in the picture. Most tufts are beside or behind the
// camera, and needn't be worked out at all.
bool in_picture(vec3 spot, mat4 view, mat4 projection) {
	vec4 seen = projection * (view * vec4(spot, 1.0));
	vec2 edge = vec2(seen.w) + WIDEST * abs(vec2(projection[0][0], projection[1][1])) + WIDEST;
	return seen.w > -WIDEST && abs(seen.x) < edge.x && abs(seen.y) < edge.y;
}

void vertex() {
	vec2 cell = vec2(first + ivec2(INSTANCE_ID % in_a_row, INSTANCE_ID / in_a_row));
	float a = hash31(vec3(cell, 1.0));
	float b = hash31(vec3(cell, 2.0));
	float c = hash31(vec3(cell, 3.0));
	vec2 at = (cell + vec2(a, b)) * spacing;
	float far = length(vec3(at.x, camera_at.y - 1.0, at.y) - vec3(camera_at.x, 0.0, camera_at.z)) / reach;
	float size = 1.0 - smoothstep(0.35, 1.0, far + (a - 0.5) * 0.3);
	float up = texture(height_map, (at / height_area + 0.5) * (height_points - 1.0) / height_points + 0.5 / height_points).r;
	vec3 world = vec3(at.x, up, at.y);
	size *= float(in_picture(world, VIEW_MATRIX, PROJECTION_MATRIX));
	if (size > 0.0) {
		vec2 marks = marks_at(at);
		float taken = min(texture(taken_map, at / taken_area + 0.5).r * 255.0, 1.0);
		// Clumps of different height, with calmer grass between them.
		float clump = patches(vec3(at.x * 0.62, 4.0, at.y * 0.62));
		size *= step(c, max(closed, 0.30 + 0.70 * smoothstep(0.34, 0.60, clump)) * share);
		size *= 1.0 - smoothstep(0.05, 0.60, taken);
		size *= 1.0 - smoothstep(0.10, 0.40, marks.r);
		// In a wood only a tuft here and there finds light.
		float wood = wood_at(at);
		size *= wood > 0.0 ? 1.0 - wood * (1.0 - 0.75 * smoothstep(0.60, 0.72, clump)) : 1.0;
		size *= mix(0.60, mix(1.55, 1.10, closed), smoothstep(0.30, 0.72, patches(vec3(at.x * 0.23, 7.0, at.y * 0.23))));
		size *= 0.70 + 0.60 * b;
		size *= 1.0 - in_puddle(at, puddles * (1.0 - snow_cover), 1.0, 0.0);
		size *= scorches > 0 ? 1.0 - smoothstep(0.05, 0.30, burnt(at)) : 1.0;
		size *= step(0.12, size);
		shade = marks.g;
	}
	if (size == 0.0) {
		VERTEX = vec3(0.0, -99.0, 0.0);
	} else {
		float turn = c * 40.0;
		VERTEX.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xz;
		NORMAL = normalize(vec3(VERTEX.x * 1.6, 1.0, VERTEX.z * 1.6));
		tip = UV.y;
		tone = a;
		blows = gust(at) * min(wind * 4.0, 1.0);
		vec3 lean = vec3(0.0);
		lean.xz = WIND_WAY * min(wind * 0.36, 0.26) * leaning(at, blows) * tip * tip;
		lean.y = -length(lean.xz) * 0.35 * tip;  // it bends, and doesn't get longer
		VERTEX = world + (VERTEX + lean) * size;
		own_color = meadow_color(at, up, 0.5, shade);
		cloud = clouded(vec3(1.0), at);
	}
}

void fragment() {
	vec3 color = own_color;
	// Dark at the foot, like the ground, and lighter where the sun gets to it.
	color *= mix(0.80, 1.20, tip) * mix(0.90, 1.12, tone);
	color *= 1.0 + 0.16 * blows * tip * (1.0 - snow_cover);
	color = mix(color, color * vec3(1.14, 1.06, 0.72), step(0.72, tone) * tip * 0.7);
	color = mix(color, snow_color.rgb, snow_cover * smoothstep(0.25, 0.8, tip) * 0.8);
	color *= 1.0 - 0.14 * wet;
	color *= mix(vec3(1.0), vec3(0.42, 0.53, 0.64), pow(shade, 1.4));
	ALBEDO = weathered(color, 1.0) * cloud;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	// The same light on both sides of a blade, or half of them would be black.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.7 + NORMAL * (FRONT_FACING ? 0.3 : -0.3));
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, 0.5) * LIGHT_COLOR / PI;
}
