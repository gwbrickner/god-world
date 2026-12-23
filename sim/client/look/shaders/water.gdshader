shader_type spatial;
// The sea around the island, on one flat disc. It looks at what's behind it to know how deep
// it is, so there's foam along every shore, rock and post by itself, wherever they are.
render_mode specular_disabled, shadows_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "wind.gdshaderinc"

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
	// How deep it is, with a slow breath that runs up the shore and back.
	if (height_area > 0.0) {
		float land = land_at(at);
		// A post or a rock isn't on the map, and stands out of it. The ground itself does only
		// where it's a real rise and not the corner of a triangle beside the edge.
		float thing = smoothstep(0.02, 0.06, hit.y - drawn_at(hit.xz));
		float rise = smoothstep(0.06, 0.12, hit.y - world.y) * smoothstep(0.35, 0.60, distance(hit.xz, at));
		float over = smoothstep(0.0, 0.02, hit.y - world.y);
		ground = mix(land, hit.y, mix(thing * smoothstep(0.15, 0.30, hit.y - land), max(thing, rise), over));
		// The land ends with its map, under water. Nobody should see where, least of all at low tide.
		float to_end = height_area * 0.5 - length(at) + 0.7 * sin(at.x * 0.31 + 1.0) * sin(at.y * 0.27) - 0.7;
		ground = mix(min(ground, -4.0), ground, smoothstep(0.0, 2.0, to_end));
	}
	float still = max(world.y - ground, 0.0);
	float breath = 0.034 * sin(TIME * 0.55 + at.x * 0.07 + at.y * 0.05) + 0.016 * sin(TIME * 0.83 - at.x * 0.21 + at.y * 0.17);
	// Less than 0 on land: at the top of its breath it would be foam up to the hills otherwise.
	float deepness = world.y - ground + breath - 0.05;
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
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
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
	float edge = 1.0 - smoothstep(0.028, 0.052, deepness + lace * 0.05);
	float bend = noise3(vec3(at.x * 0.16, TIME * 0.05, at.y * 0.16));
	float roll = fract(still * 1.9 + TIME * (0.075 + 0.05 * wind) + bend * 1.6);
	float line = smoothstep(0.80, 0.93, roll + lace * 0.10) * (1.0 - smoothstep(0.95, 0.985, roll));
	float broken = smoothstep(0.36, 0.56, noise3(vec3(at.x * 0.7, TIME * 0.10, at.y * 0.7)));
	line *= broken * smoothstep(0.02, 0.10, still) * (1.0 - smoothstep(0.35, 0.95, still));
	float white = max(edge * 0.92, line * 0.75);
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
	color = mix(color, foam, white * (1.0 - smoothstep(120.0, 320.0, away)));

	ALBEDO = clouded(weathered(color, 1.0), at);
	// The sand shows through at the edge, and the edge itself is a pixel wide, without steps.
	float inside = clamp((deepness + 0.012 - lace * 0.02) / max(fwidth(deepness), 0.0001) + 0.5, 0.0, 1.0);
	ALPHA = clamp(max(smoothstep(-0.01, 0.30, deepness) * 0.62 + smoothstep(0.2, 0.9, still) * 0.38, white) * inside, 0.0, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
