shader_type spatial;
// A calm painted sea. It breathes: a thin sheet of water runs up the sand and back, with foam
// along its edge, and farther out long strokes of light and a few white caps drift by.
render_mode specular_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "coast.gdshaderinc"

uniform vec3 shallow : source_color;
uniform vec3 deep : source_color;
uniform vec3 wet_sand : source_color;
uniform vec3 foam : source_color;
// The light that lies on the water toward the sun.
uniform vec3 glint : source_color;
uniform vec3 to_sun = vec3(1.0, 0.0, 0.0);

varying vec3 world;
varying float stroke;

float breath(float x) {
	return 0.022 * sin(TIME * 0.55 + x * 0.13) + 0.010 * sin(TIME * 0.83 + x * 0.41);
}

void vertex() {
	world = VERTEX;
	world.y += breath(world.x);
	VERTEX = world;
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	float out_to_sea = coast(at.x) - at.y;
	float deepness = breath(at.x) - sand(-out_to_sea);
	stroke = strokes(vec3(at.x * 0.5, TIME * 0.08, at.y), vec3(0.9, 1.0, 2.2), away);

	vec3 color = mix(shallow, deep, smoothstep(1.0, 22.0, out_to_sea + (stroke - 0.5) * 5.0));
	color = mix(wet_sand, color, smoothstep(0.0, 0.20, deepness) * 0.92);
	// Long low swell, wider with distance.
	float far = smoothstep(14.0, 90.0, out_to_sea);
	vec2 lie = at * mix(vec2(0.20, 0.75), vec2(0.045, 0.16), far);
	float swell = patches(vec3(lie.x + TIME * 0.05, TIME * 0.06, lie.y + TIME * 0.10));
	// So far out that waves are thinner than a pixel, it turns calm.
	float calm = smoothstep(45.0, 170.0, away);
	color *= mix(1.0, mix(0.90, 1.09, smoothstep(0.34, 0.66, swell)), 1.0 - calm);
	color = brushed(color, stroke, 0.05);
	// The low sun draws a broken warm road on it.
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float toward = max(dot(normalize(look.xz), normalize(to_sun.xz)), 0.0);
	float chips = noise3(vec3(at.x * mix(1.1, 0.25, far), TIME * 0.35, at.y * mix(4.2, 0.9, far)));
	color = mix(color, glint, smoothstep(0.70, 0.80, chips) * (0.16 + 0.5 * pow(toward, 3.0)) * smoothstep(3.0, 9.0, out_to_sea) * (1.0 - calm));

	// Foam: a ragged edge where the water ends, and two older lines behind it.
	float lace = noise3(vec3(at.x * 2.6, TIME * 0.25, at.y * 3.4)) - 0.5;
	float edge = 1.0 - smoothstep(0.010, 0.022, deepness + lace * 0.018);
	float second = 1.0 - smoothstep(0.03, 0.09, abs(out_to_sea - 1.15 - 0.35 * sin(TIME * 0.4 + at.x * 0.5) + lace * 0.5));
	float third = 1.0 - smoothstep(0.02, 0.07, abs(out_to_sea - 2.7 - 0.5 * sin(TIME * 0.33 + at.x * 0.37 + 2.0) + lace * 0.8));
	float broken = smoothstep(0.40, 0.56, noise3(vec3(at.x * 0.8, TIME * 0.1, 4.0)));
	float white = max(edge, max(second * (0.45 + 0.45 * broken), third * broken * 0.8));
	// White caps: short bent strokes that come and go.
	vec2 cell_size = mix(vec2(3.4, 1.9), vec2(9.0, 6.0), step(34.0, out_to_sea));
	vec2 cell = floor(at / cell_size);
	float when = fract(TIME * 0.10 + hash31(vec3(cell, 1.0)));
	vec2 place = (vec2(hash31(vec3(cell, 2.0)), hash31(vec3(cell, 3.0))) * 0.5 + 0.25) * cell_size;
	vec2 off = at - cell * cell_size - place;
	off.y += off.x * off.x * 0.35 / cell_size.x;
	float grown = sin(when * PI) * step(0.72, hash31(vec3(cell, floor(TIME * 0.10 + hash31(vec3(cell, 1.0))) + 5.0)));
	float cap = 1.0 - smoothstep(0.8, 1.0, length(off / (cell_size * vec2(0.20, 0.022) * max(grown, 0.001))));
	white = max(white, cap * grown * step(5.0, out_to_sea) * 0.9 * (1.0 - calm));
	color = mix(color, foam, white);

	ALBEDO = weathered(color, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
