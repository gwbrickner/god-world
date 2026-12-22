shader_type spatial;
// The sea around the island. It's the look test's calm painted sea (sea.gdshader in art/), for
// a coast that goes all the way round: how far out a spot is comes from how deep it is there.
// A thin sheet of water runs up the sand and back, with foam along its edge. Farther out there
// are a slow swell, strokes of light and a few white caps.
render_mode specular_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "wind.gdshaderinc"

uniform vec3 shallow : source_color;
uniform vec3 deep : source_color;
uniform vec3 wet_sand : source_color;
uniform vec3 foam : source_color;
// The light that lies on the water toward the sun.
uniform vec3 glint : source_color;
uniform vec3 to_sun = vec3(1.0, 0.0, 0.0);
// How much of the foam, the light and the caps there is, from effects.json.
uniform float lively = 1.0;

// The heights of the ground, as for the carpet, and the level of the calm sea.
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform float height_area = 1.0;
uniform float height_points = 2.0;
uniform float sea_level = -0.6;
// How far the sheet of water runs up, in metres of height. The mesh lies this much higher.
uniform float runs_up = 0.05;
// Metres out to sea for each metre of depth, and how far out the ground's own map ends.
const float SLOPE = 5.0;
uniform float map_ends = 70.0;

varying vec3 world;
varying float stroke;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ground_at(vec2 at) {
	return texture(height_map, (at / height_area + 0.5) * (height_points - 1.0) / height_points + 0.5 / height_points).r;
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	// Along the coast, waves come in one after the other and not all at once.
	float turn = atan(at.y, at.x) * 40.0;
	float breath = 0.028 * sin(TIME * 0.55 + turn * 0.13) + 0.014 * sin(TIME * 0.83 + turn * 0.41);
	float deepness = sea_level + breath - ground_at(at);
	if (deepness < 0.0 || deepness > 90.0) {
		discard;
	}
	float out_to_sea = max(deepness * SLOPE, length(at) - map_ends);
	stroke = strokes(vec3(at.x * 0.5, TIME * 0.08, at.y), vec3(0.9, 1.0, 2.2), away);

	vec3 color = mix(shallow, deep, smoothstep(1.0, 22.0, out_to_sea + (stroke - 0.5) * 5.0));
	color = mix(wet_sand, color, smoothstep(0.0, 0.20, deepness) * 0.92);
	// Long low swell, wider with distance. So far out that waves are thinner than a pixel, it
	// turns calm.
	float far = smoothstep(14.0, 90.0, out_to_sea);
	vec2 lie = at * mix(vec2(0.20, 0.75), vec2(0.045, 0.16), far);
	float swell = patches(vec3(lie.x + TIME * 0.05, TIME * 0.06, lie.y + TIME * 0.10));
	float calm = smoothstep(45.0, 180.0, away);
	color *= mix(1.0, mix(0.90, 1.09, smoothstep(0.34, 0.66, swell)), 1.0 - calm);
	// Gusts ruffle it, and it gets darker there.
	color *= 1.0 - 0.07 * gust(at) * min(wind * 4.0, 1.0) * (1.0 - calm);
	color = brushed(color, stroke, 0.05);
	// The sun draws a broken warm road on it.
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float toward = max(dot(normalize(look.xz), normalize(to_sun.xz)), 0.0);
	float chips = noise3(vec3(at.x * mix(1.9, 0.35, far), TIME * 0.35, at.y * mix(6.0, 1.2, far)));
	float glitter = smoothstep(0.70, 0.80, chips) * (0.10 + 0.42 * pow(toward, 4.0));
	glitter *= smoothstep(3.0, 9.0, out_to_sea) * smoothstep(3.0, 20.0, away) * (1.0 - calm) * (1.0 - weather_fade);
	// White at noon, and gold when the sun is low.
	color = mix(color, mix(glint, foam, smoothstep(0.25, 0.48, to_sun.y)), glitter * lively);

	// Foam: a ragged edge where the water ends, and two older lines behind it.
	float lace = noise3(vec3(at.x * 2.6, TIME * 0.25, at.y * 3.4)) - 0.5;
	float near = 1.0 - smoothstep(50.0, 110.0, away);
	float edge = 1.0 - smoothstep(0.018, 0.040, deepness + lace * 0.030);
	float second = 1.0 - smoothstep(0.03, 0.11, abs(out_to_sea - 1.15 - 0.35 * sin(TIME * 0.4 + turn * 0.5) + lace * 0.5));
	float third = 1.0 - smoothstep(0.02, 0.09, abs(out_to_sea - 2.7 - 0.5 * sin(TIME * 0.33 + turn * 0.37 + 2.0) + lace * 0.8));
	float broken = smoothstep(0.40, 0.56, noise3(vec3(at * 0.6, TIME * 0.1)));
	float lines = max(second * (0.45 + 0.45 * broken), third * broken * 0.8) * near;
	float white = max(edge * 0.9, lines * lively);
	// White caps: short bent strokes that come and go, and more of them in a storm.
	vec2 cell_size = mix(vec2(3.4, 1.9), vec2(9.0, 6.0), step(34.0, out_to_sea));
	vec2 cell = floor(at / cell_size);
	float own = hash31(vec3(cell, 1.0));
	float when = fract(TIME * 0.10 + own);
	vec2 place = (vec2(hash31(vec3(cell, 2.0)), hash31(vec3(cell, 3.0))) * 0.5 + 0.25) * cell_size;
	vec2 off = at - cell * cell_size - place;
	off.y += off.x * off.x * 0.35 / cell_size.x;
	float few = mix(0.90, 0.45, smoothstep(0.2, 1.0, wind));
	float grown = sin(when * PI) * step(few, hash31(vec3(cell, floor(TIME * 0.10 + own) + 5.0)));
	float cap = 1.0 - smoothstep(0.8, 1.0, length(off / (cell_size * vec2(0.20, 0.022) * max(grown, 0.001))));
	white = max(white, cap * grown * step(5.0, out_to_sea) * 0.9 * (1.0 - calm) * lively);
	color = mix(color, foam, white);

	ALBEDO = clouded(weathered(color, 1.0), at);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
