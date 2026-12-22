shader_type spatial;
// Grass that turns into near hills and then far hills with distance, a trodden
// path with an uneven edge, and a soft dark patch under whatever stands on it.
render_mode specular_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"

const int PATH_POINTS = 24;
const int FOOTPRINTS = 32;

uniform vec3 grass : source_color;
uniform vec3 near_hills : source_color;
uniform vec3 far_hills : source_color;
uniform vec3 path_color : source_color;
uniform vec2 path_points[PATH_POINTS];
uniform float path_width = 0.62;
// Half the house's width and depth, and how far its contact shade reaches.
uniform vec2 house_half = vec2(2.1, 2.6);
uniform float house_reach = 1.5;
// Where round things stand: x, z and radius.
uniform vec3 footprints[FOOTPRINTS];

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

void fragment() {
	vec2 at = world.xz;
	float r = length(at);
	float away = -VERTEX.z;
	// Long soft drifts that lie along the land and follow its height.
	vec3 lie = vec3(dot(at, vec2(0.89, 0.45)) * 0.13, world.y * 0.35, dot(at, vec2(-0.45, 0.89)) * 0.42);
	float drift = noise3(lie) * 0.6 + noise3(lie * 2.1 + 5.0) * 0.4;
	stroke = strokes(vec3(at.x, 0.0, at.y), vec3(1.9, 1.0, 1.5), away);

	vec3 color = mix(grass, near_hills, smoothstep(0.30, 0.80, drift) * 0.30);
	color = mix(color, near_hills, smoothstep(24.0, 66.0, r + (drift - 0.5) * 20.0));
	color = mix(color, far_hills, smoothstep(95.0, 170.0, r + (drift - 0.5) * 30.0));
	color = brushed(color, stroke, 0.085);

	float wobble = patches(vec3(at.x, 0.0, at.y) * 1.7 + 11.0) - 0.5;
	float d = path_distance(at) + wobble * 0.26 + (stroke - 0.5) * 0.10;
	float on_path = 1.0 - smoothstep(path_width - 0.04, path_width + 0.04, d);
	float worn = 1.0 - smoothstep(path_width + 0.06, path_width + 0.18, d);
	color = mix(color, mix(color, path_color, 0.20), worn);
	// Feet keep the path half clear of snow, and rain turns it to mud.
	vec3 trodden = mix(path_color, path_color * vec3(0.62, 0.58, 0.56), wet);
	trodden = mix(trodden, snow_color.rgb, snow_cover * (0.35 + 0.5 * smoothstep(0.35, 0.65, wobble + 0.5)));
	color = mix(color, brushed(trodden, stroke, 0.09), on_path);
	color *= 1.0 - 0.14 * wet;

	color *= mix(vec3(1.0), vec3(0.42, 0.53, 0.64), contact(at));

	ALBEDO = weathered(color, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
