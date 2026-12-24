shader_type spatial;
// The sea around the island, on one flat disc. It looks at what's behind it to know how deep
// it is, so there's foam along every shore, rock and post by itself, wherever they are.
render_mode specular_disabled, shadows_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "wind.gdshaderinc"
#include "rings.gdshaderinc"

uniform sampler2D behind : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 shallow : source_color;
uniform vec3 deep : source_color;
uniform vec3 foam : source_color;
uniform vec3 glint : source_color;
// Toward the sun. The glitter lies on that side.
uniform vec3 to_sun = vec3(1.0, 0.0, 0.0);
// 0 at night.
uniform float glitter = 1.0;
// The heights of the ground, if the land has a map of them. What's behind the water is made of
// triangles, and close to the shore their corners would show in the foam. Without a map the
// width is 0.
uniform sampler2D height_map : hint_default_black, filter_linear, repeat_disable;
uniform float height_area = 0.0;
uniform float height_points = 2.0;

varying vec3 world;
varying float stroke;

// The corners of the ground's triangles stand out of the water in front of the edge that the foam
// follows, and would bite pieces out of it. So the water is drawn as if it were this much closer
// to the camera, and what's really in front of it is found out for every pixel.
const float CLOSER = 0.12;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	POSITION.z += PROJECTION_MATRIX[3][2] * (1.0 / (1.0 - CLOSER) - 1.0);
}

// Each wave takes so many seconds, from the time that it reaches the sand until the next one does.
// By then it has run up in a third of them, and has slid back.
const float EACH_WAVE = 7.5;
const float RUNS_UP = 0.36;
// How high it gets up the shore, in metres: on a calm day, and how much more in a storm.
const vec2 WAVE_HIGH = vec2(0.045, 0.085);
// Between two waves the water stands a little lower than the sea.
const float DRAWN_BACK = 0.035;

// Which wave is here right now, and how far through it is: never the same along the shore.
float wave_at(vec2 at) {
	return TIME / EACH_WAVE + 2.6 * noise3(vec3(at.x * 0.055, 71.0, at.y * 0.055)) + 0.5 * noise3(vec3(at.x * 0.21, 73.0, at.y * 0.21));
}

// How high that wave gets here, over the sea. Some come far and some hardly at all.
float wave_high(vec2 at, float number) {
	float own = noise3(vec3(at.x * 0.11 + number * 5.3, number * 3.7, at.y * 0.11));
	return mix(WAVE_HIGH.x, WAVE_HIGH.x + WAVE_HIGH.y, wind) * mix(0.25, 1.25, smoothstep(0.25, 0.75, own));
}

// It runs up fast and gets slower, and slides back the other way round.
float wave_shape(float gone) {
	float up = 1.0 - pow(1.0 - clamp(gone / RUNS_UP, 0.0, 1.0), 2.0);
	float back = clamp((gone - RUNS_UP) / (0.94 - RUNS_UP), 0.0, 1.0);
	return up * (1.0 - back * back * (3.0 - 2.0 * back));
}

// Bent and turned, or the threads would show the squares that the noise is made of.
vec2 web_at(vec2 at) {
	at += 0.34 * vec2(sin(at.y * 1.7 + TIME * 0.31), sin(at.x * 1.3 - TIME * 0.23));
	return vec2(at.x * 0.88 + at.y * 0.47, at.y * 0.88 - at.x * 0.47);
}

float web_of(vec2 at) {
	return noise3(vec3(at.x * 0.95, TIME * 0.20, at.y * 1.25));
}

float point_at(ivec2 point) {
	return texelFetch(height_map, clamp(point, ivec2(0), ivec2(int(height_points) - 1)), 0).r;
}

// The height of the land, on a smooth curve through the map's points. Straight from one point to
// the next, the ground would be suddenly steeper at every one, and the foam suddenly thinner.
float land_at(vec2 at) {
	vec2 on_map = (at / height_area + 0.5) * (height_points - 1.0);
	vec2 point = floor(on_map);
	vec2 past = on_map - point;
	vec2 w0 = (1.0 - past) * (1.0 - past) * (1.0 - past) / 6.0;
	vec2 w1 = (4.0 - 6.0 * past * past + 3.0 * past * past * past) / 6.0;
	vec2 w3 = past * past * past / 6.0;
	vec2 left = w0 + w1;
	vec2 low = (point - 0.5 + w1 / left) / height_points;
	vec2 high = (point + 1.5 + w3 / (1.0 - left)) / height_points;
	float one = mix(texture(height_map, vec2(high.x, low.y)).r, texture(height_map, low).r, left.x);
	float two = mix(texture(height_map, high).r, texture(height_map, vec2(low.x, high.y)).r, left.x);
	float land = mix(two, one, left.y);
	// The texture unit goes from one point to the next in 256 steps, and on a steep bank each of
	// them was a rib in the foam. So by the edge it's added up exactly.
	if (abs(land - world.y) < 0.35) {
		vec4 across = vec4(w0.x, w1.x, 1.0 - left.x - w3.x, w3.x);
		vec4 along = vec4(w0.y, w1.y, 1.0 - left.y - w3.y, w3.y);
		land = 0.0;
		for (int row = 0; row < 4; row++) {
			ivec2 first = ivec2(point) + ivec2(-1, row - 1);
			land += along[row] * dot(across, vec4(point_at(first), point_at(first + ivec2(1, 0)),
					point_at(first + ivec2(2, 0)), point_at(first + ivec2(3, 0))));
		}
	}
	return land;
}

// The height of the ground as it's drawn, with two flat triangles in every square of the map.
float drawn_at(vec2 at) {
	vec2 on_map = (at / height_area + 0.5) * (height_points - 1.0);
	ivec2 point = ivec2(floor(on_map));
	vec2 past = on_map - floor(on_map);
	float right = point_at(point + ivec2(1, 0));
	float below = point_at(point + ivec2(0, 1));
	if (past.x + past.y <= 1.0) {
		float corner = point_at(point);
		return corner + (right - corner) * past.x + (below - corner) * past.y;
	}
	float opposite = point_at(point + ivec2(1, 1));
	return opposite + (below - opposite) * (1.0 - past.x) + (right - opposite) * (1.0 - past.y);
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(behind, SCREEN_UV).r, 1.0);
	vec3 hit = (INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).xyz;
	float ground = hit.y;
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	// How high the wave stands here, and the spot where one looks at it: a thin sheet on the sand
	// lies higher than the sea, and so a little closer to the camera.
	float wave = wave_at(at);
	float number = floor(wave);
	float gone = wave - number;
	float highest = wave_high(at, number);
	float sheet = highest * wave_shape(gone) - DRAWN_BACK;
	at += look.xz * max(sheet / min(look.y, -0.12), -1.5);
	float top = world.y + sheet;
	if (height_area > 0.0) {
		float land = land_at(at);
		// A post or a rock isn't on the map, and stands out of it. The ground itself does only
		// where it's a real rise and not the corner of a triangle beside the edge.
		float thing = smoothstep(0.02, 0.06, hit.y - drawn_at(hit.xz));
		float rise = smoothstep(0.06, 0.12, hit.y - top) * smoothstep(0.35, 0.60, distance(hit.xz, at));
		float over = smoothstep(0.0, 0.02, hit.y - top);
		ground = mix(land, hit.y, mix(thing * smoothstep(0.15, 0.30, hit.y - land), max(thing, rise), over));
		// The land ends with its map, under water. Nobody should see where, least of all at low tide.
		float to_end = height_area * 0.5 - length(at) + 0.7 * sin(at.x * 0.31 + 1.0) * sin(at.y * 0.27) - 0.7;
		ground = mix(min(ground, -4.0), ground, smoothstep(0.0, 2.0, to_end));
	}
	float still = max(world.y - ground, 0.0);
	// Less than 0 on land that the wave doesn't reach.
	float deepness = top - ground;
	stroke = strokes(vec3(at.x * 0.5, TIME * 0.08, at.y), vec3(0.9, 1.0, 2.2), away);
	float calm = smoothstep(45.0, 200.0, away);

	vec3 color = mix(shallow, deep, smoothstep(0.25, 1.7, still + (stroke - 0.5) * 0.4));
	// Long low swell.
	float swell = patches(vec3(at.x * 0.09 + TIME * 0.05, TIME * 0.06, at.y * 0.21 + TIME * 0.07));
	color *= mix(1.0, mix(0.91, 1.08, smoothstep(0.34, 0.66, swell)), 1.0 - calm);
	// Gusts ruffle it, and it gets darker there.
	color *= 1.0 - 0.07 * gust(at) * min(wind * 4.0, 1.0) * (1.0 - calm);
	color = brushed(color, stroke, 0.05);

	// Light on the water, short flat strokes that come and go, most of them toward the sun.
	float toward = max(dot(normalize(look.xz + 0.0001), normalize(to_sun.xz + 0.0001)), 0.0);
	// Two sizes, near and far: stretching one of them with the distance would bend it.
	// Near, thin bent threads of light, and far off short strokes.
	float near_light = 0.0;
	if (glitter > 0.0 && away < 30.0) {
		vec2 threads = web_at(at);
		// How far from the thread, in metres: divided by how steep it is, so that it's as wide
		// everywhere. Where it's flat there would be a blot, so there's nothing.
		float web = web_of(threads);
		vec2 steep = vec2(web_of(threads + vec2(0.05, 0.0)), web_of(threads + vec2(0.0, 0.05))) - web;
		float slope = length(steep) / 0.05;
		float off = abs(web - 0.5) / max(slope, 0.2);
		float wide = mix(0.016, 0.036, smoothstep(2.0, 12.0, away));
		// Never thinner than what the screen can show, only fainter.
		float shown = max(wide, fwidth(off) * 0.9);
		near_light = (1.0 - smoothstep(shown * 0.5, shown, off)) * min(wide / shown * 1.5, 1.0) * smoothstep(0.12, 0.34, slope);
		near_light *= smoothstep(0.48, 0.70, noise3(vec3(at.x * 0.55, TIME * 0.16 + 5.0, at.y * 0.55))) * (0.32 + 0.4 * toward);
	}
	// Two turned layers, so the strokes have no corners.
	vec2 turned = vec2(at.x * 0.94 + at.y * 0.34, at.y * 0.94 - at.x * 0.34);
	float chips = noise3(vec3(at.x * 0.55, TIME * 0.35 + 9.0, at.y * 2.7)) * 0.6 + noise3(vec3(turned.x * 0.9, TIME * 0.3 + 3.0, turned.y * 3.6)) * 0.4;
	float far_light = smoothstep(0.66, 0.78, chips) * (0.06 + 0.34 * toward * toward);
	float lit = mix(near_light, far_light, smoothstep(12.0, 30.0, away)) * glitter;
	color = mix(color, glint, lit * smoothstep(0.3, 1.0, still) * (1.0 - calm));

	// Foam: a ragged edge where the water ends, and low waves that roll in toward it.
	float lace = noise3(vec3(at.x * 2.6, TIME * 0.25, at.y * 2.6)) - 0.5;
	// The front of a wave carries foam up the sand. Sliding back it's only a thin broken line.
	float rushes = 1.0 - smoothstep(RUNS_UP * 0.75, RUNS_UP + 0.25, gone);
	float edge = 1.0 - smoothstep(0.016, mix(0.026, 0.050, rushes), deepness + lace * mix(0.030, 0.045, rushes));
	edge *= mix(smoothstep(-0.12, 0.10, lace), 1.0, rushes);
	// The next one, on its way in: a crest that gets to the shore just when this one is gone.
	float coming = (gone - 0.66) / 0.34;
	float crest_at = 0.34 * (1.0 - coming) * (1.0 - 0.3 * coming);
	float crest = 1.0 - smoothstep(0.02, 0.055, abs(still + lace * 0.06 - crest_at));
	crest *= smoothstep(0.0, 0.35, coming) * smoothstep(0.04, 0.09, wave_high(at, number + 1.0));
	float bend = noise3(vec3(at.x * 0.16, TIME * 0.05, at.y * 0.16));
	float roll = fract(still * 1.9 + TIME * (0.075 + 0.05 * wind) + bend * 1.6);
	float line = smoothstep(0.80, 0.93, roll + lace * 0.10) * (1.0 - smoothstep(0.95, 0.985, roll));
	float broken = smoothstep(0.36, 0.56, noise3(vec3(at.x * 0.7, TIME * 0.10, at.y * 0.7)));
	line *= broken * smoothstep(0.02, 0.10, still) * (1.0 - smoothstep(0.35, 0.95, still));
	float white = max(max(edge * 0.92, crest * 0.80), line * 0.55);
	// Where it can't run up, at a steep bank or a post, the wave slaps against it: foam springs up
	// all at once, is thrown back a little and breaks up.
	float steep = min(fwidth(still) / max(length(fwidth(at)), 0.0001), 1.5);
	float slaps = smoothstep(0.0, 0.05, gone) * (1.0 - smoothstep(0.08, 0.42, gone));
	slaps *= smoothstep(0.35, 0.80, steep) * smoothstep(0.03, 0.09, highest);
	float thrown = still / max(steep, 0.1) + lace * 0.30 + gone * 0.35;
	white = max(white, slaps * (1.0 - smoothstep(0.16, 0.26, thrown)));
	// White caps far out, more of them in a wind.
	vec2 cell_size = vec2(7.0, 4.6);
	vec2 cell = floor(at / cell_size);
	float when = TIME * 0.10 + hash31(vec3(cell, 1.0));
	vec2 place = (vec2(hash31(vec3(cell, 2.0)), hash31(vec3(cell, 3.0))) * 0.5 + 0.25) * cell_size;
	vec2 off = at - cell * cell_size - place;
	off.y += off.x * off.x * 0.05;
	float grown = sin(fract(when) * PI) * step(0.86 - 0.35 * wind, hash31(vec3(cell, floor(when) + 5.0)));
	float cap = 1.0 - smoothstep(0.7, 1.0, length(off / (cell_size * vec2(0.17, 0.020) * max(grown, 0.001))));
	white = max(white, cap * grown * step(1.6, still) * 0.75 * (1.0 - calm));
	// Drops make rings on it.
	float drops = 0.0;
	if (wet > 0.01 && away < 60.0) {
		drops = drop_rings(at, 0.25 + 0.75 * wet, 0.50, TIME).z * (1.0 - smoothstep(25.0, 60.0, away));
	}
	white = max(white, drops * 0.55 * smoothstep(0.0, 0.1, deepness));
	color = mix(color, foam, white * (1.0 - smoothstep(120.0, 320.0, away)));

	ALBEDO = clouded(weathered(color, 1.0), at);
	// The sand shows through at the edge, and the edge itself is a pixel wide, without steps.
	float inside = clamp((deepness + 0.012 - lace * 0.02) / max(fwidth(deepness), 0.0001) + 0.5, 0.0, 1.0);
	ALPHA = clamp(max(smoothstep(-0.01, 0.30, deepness) * 0.62 + smoothstep(0.2, 0.9, still) * 0.38, white) * inside, 0.0, 1.0);
	// Where it has been, the sand is dark and shines, and dries slowly. The last wave has left
	// crumbs of its foam where it turned round.
	if (inside < 1.0 && ground - world.y < 0.3) {
		float over_sea = ground - world.y + DRAWN_BACK + lace * 0.012;
		float reached = gone > RUNS_UP ? highest : 0.0;
		float wet_sand = (1.0 - smoothstep(reached - 0.012, reached, over_sea)) * (1.0 - gone / 4.0);
		float crumbs = (1.0 - smoothstep(0.004, 0.012, abs(over_sea - reached))) * smoothstep(0.02, 0.16, lace) * smoothstep(1.0, RUNS_UP, gone) * step(RUNS_UP, gone);
		for (int i = 1; i < 4; i++) {
			float before = wave_high(at, number - float(i));
			float dries = 1.0 - (float(i) + gone) / 4.0;
			wet_sand = max(wet_sand, (1.0 - smoothstep(before - 0.012, before, over_sea)) * dries);
		}
		// Thin water mirrors the sky for whoever looks along the beach.
		float shine = pow(1.0 - clamp(-look.y, 0.0, 1.0), 2.0) * smoothstep(0.60, 0.92, wet_sand);
		vec3 film = mix(vec3(0.13, 0.10, 0.08), glint * 0.8, shine * 0.55);
		film = mix(film, foam, crumbs);
		float shown = max(wet_sand * mix(0.34, 0.50, shine), crumbs * 0.8) * (1.0 - snow_cover * 0.5);
		// Not on a rock or a post that stands there.
		shown *= 1.0 - smoothstep(0.05, 0.12, abs(ground - hit.y)) * step(0.5, height_area);
		ALBEDO = mix(weathered(film, 1.0), ALBEDO, inside);
		ALPHA = max(ALPHA, shown * (1.0 - inside));
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
