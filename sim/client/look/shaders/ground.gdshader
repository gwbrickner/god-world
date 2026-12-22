shader_type spatial;
// Grass that turns into near hills and then far hills with distance, a trodden
// path with an uneven edge, and a soft dark patch under whatever stands on it.
render_mode specular_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "traces.gdshaderinc"

global uniform vec4 day_light : source_color;

const int PATH_POINTS = 24;
const int FOOTPRINTS = 32;

uniform vec3 grass : source_color;
uniform vec3 near_hills : source_color;
uniform vec3 far_hills : source_color;
uniform vec3 path_color : source_color;
// Longer grass in patches, a little greener in every season.
uniform vec3 meadow : source_color;
uniform vec2 path_points[PATH_POINTS];
uniform float path_width = 0.62;
// Half the house's width and depth, and how far its contact shade reaches.
uniform vec2 house_half = vec2(2.3, 2.1);
uniform float house_reach = 1.5;
// Where round things stand: x, z and radius.
uniform vec3 footprints[FOOTPRINTS];
// Marks round a village (GroundMap): red is worn by feet, green the shade beside walls.
uniform sampler2D marks_map : hint_default_black, filter_linear, repeat_disable;
// The middle of the marks, x and z, and how wide they reach.
uniform vec3 marks_area = vec3(0.0, 0.0, 1.0);

// How much rain stands on it: from 0, dry, to 1, after a long rain.
uniform float puddles = 0.0;

varying vec3 world;
varying float stroke;

void vertex() {
	world = VERTEX;
}

float path_distance(vec2 p) {
	float best = 1e6;
	for (int i = 0; i < PATH_POINTS - 1; i++) {
		vec2 a = path_points[i];
		vec2 ab = path_points[i + 1] - a;
		vec2 ap = p - a;
		best = min(best, length(ap - ab * clamp(dot(ap, ab) / dot(ab, ab), 0.0, 1.0)));
	}
	return best;
}

float contact(vec2 p) {
	vec2 q = abs(p) - house_half;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	float dark = 1.0 - smoothstep(-0.2, house_reach, d);
	for (int i = 0; i < FOOTPRINTS; i++) {
		float r = max(footprints[i].z, 0.001);
		float round_dark = 1.0 - smoothstep(0.25, 1.0, length(p - footprints[i].xy) / r);
		dark = max(dark, round_dark * 0.8 * step(0.01, footprints[i].z));
	}
	return pow(dark, 1.4);
}

// Drops landing: small rings that open and fade, a new place every time.
float ripples(vec2 p) {
	float all = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 cell = floor(p * 3.2 + float(i) * 0.5);
		float t = TIME * 1.5 + hash31(vec3(cell, float(i))) * 7.0;
		vec2 middle = vec2(hash31(vec3(cell, floor(t))), hash31(vec3(cell, floor(t) + 9.0))) * 0.6 + 0.2;
		float d = length(fract(p * 3.2 + float(i) * 0.5) - middle);
		float ring = fract(t) * 0.2;
		all += (1.0 - smoothstep(0.0, 0.035, abs(d - ring))) * (1.0 - fract(t));
	}
	return all;
}

void fragment() {
	vec2 at = world.xz;
	float r = length(at);
	float away = -VERTEX.z;
	// Long soft drifts that lie along the land and follow its height.
	vec3 lie = vec3(dot(at, vec2(0.89, 0.45)) * 0.13, world.y * 0.35, dot(at, vec2(-0.45, 0.89)) * 0.42);
	float drift = noise3(lie) * 0.6 + noise3(lie * 2.1 + 5.0) * 0.4;
	stroke = strokes(vec3(at.x, 0.0, at.y), vec3(1.9, 1.0, 1.5), away);

	vec3 color = mix(grass, near_hills, smoothstep(0.30, 0.80, drift) * 0.30);
	// Meadow and drier spots, in big uneven shapes with a painted edge.
	float field = patches(vec3(at.x * 0.085, 3.0, at.y * 0.11)) + (stroke - 0.5) * 0.05;
	float dry = patches(vec3(at.x * 0.13 + 40.0, 8.0, at.y * 0.10)) + (stroke - 0.5) * 0.05;
	// Smaller spots break the big ones up, or they'd lie there like a rug.
	float broken = patches(vec3(at.x * 0.52, 21.0, at.y * 0.61)) - 0.5;
	field += broken * 0.16;
	dry += broken * 0.42 - 0.04;
	float open_grass = 1.0 - snow_cover;
	color = mix(color, meadow, smoothstep(0.51, 0.59, field) * 0.65 * open_grass);
	color = mix(color, mix(near_hills, path_color, 0.22), smoothstep(0.58, 0.70, dry) * 0.42 * open_grass);
	color = mix(color, near_hills, smoothstep(24.0, 66.0, r + (drift - 0.5) * 20.0));
	color = mix(color, far_hills, smoothstep(95.0, 170.0, r + (drift - 0.5) * 30.0));
	color = brushed(color, stroke, 0.085);

	float wobble = patches(vec3(at.x, 0.0, at.y) * 1.7 + 11.0) - 0.5;
	float d = path_distance(at) + wobble * 0.26 + (stroke - 0.5) * 0.10;
	float on_path = 1.0 - smoothstep(path_width - 0.04, path_width + 0.04, d);
	// Earth trodden bare round the house.
	vec2 q = abs(at) - house_half;
	float yard = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) + wobble * 1.5;
	color = mix(color, path_color * 0.90, (1.0 - smoothstep(0.15, 0.75, yard)) * 0.70 * (1.0 - snow_cover * 0.75));
	float worn = 1.0 - smoothstep(path_width + 0.06, path_width + 0.18, d);
	// Trails between the doors: thin and uneven, with grass coming through.
	vec2 marks = texture(marks_map, (at - marks_area.xy) / marks_area.z + 0.5).rg;
	float trail = marks.r * (1.0 + wobble * 0.9) + (stroke - 0.5) * 0.10 * step(0.02, marks.r);
	on_path = max(on_path, smoothstep(0.50, 0.57, trail));
	worn = max(worn, smoothstep(0.26, 0.46, trail) * 1.6);
	color = mix(color, path_color, 0.20 * worn);
	// Feet keep the path half clear of snow, and rain turns it to mud.
	vec3 trodden = mix(path_color, path_color * vec3(0.62, 0.58, 0.56), wet);
	trodden = mix(trodden, snow_color.rgb, snow_cover * (0.35 + 0.5 * smoothstep(0.35, 0.65, wobble + 0.5)));
	color = mix(color, brushed(trodden, stroke, 0.09), on_path);
	color *= 1.0 - 0.14 * wet;
	color += ripples(at) * wet * (1.0 - smoothstep(8.0, 26.0, away)) * 0.16;

	color *= mix(vec3(1.0), vec3(0.42, 0.53, 0.64), max(contact(at), pow(marks.g, 1.4)));
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float level = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec3 mirrored = day_light.rgb * vec3(0.62, 0.76, 0.88);
	color = puddled(color, at, puddles * (1.0 - snow_cover), level, on_path, mirrored, look, wet, TIME, away);

	ALBEDO = weathered(color, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
