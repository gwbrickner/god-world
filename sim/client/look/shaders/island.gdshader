shader_type spatial;
// The ground of the island: a meadow with patches, paths where people really walk, shade beside
// walls, and rain and snow on it.
render_mode specular_disabled;

#include "meadow.gdshaderinc"
#include "wind.gdshaderinc"
#include "traces.gdshaderinc"
#include "scorch.gdshaderinc"

uniform vec3 stone_color : source_color;
uniform vec3 wet_sand : source_color;
// Old leaves on the floor of a wood, and those that have just come down in autumn.
uniform vec3 litter : source_color;
uniform vec3 fallen : source_color;
uniform float sea_level = -0.6;
// How much lower than that it stands now, in metres.
uniform float low_tide = 0.0;
// Drifts of flowers: their colour, as strong as they stand there, and how many bloom now.
uniform sampler2D flower_map : hint_default_transparent, filter_linear, repeat_disable;
uniform float flower_area = 1.0;
// How much rain stands on it: from 0, dry, to 1, after a long rain.
uniform float puddles = 0.0;

global uniform vec4 day_light : source_color;
uniform float in_bloom = 0.0;

// How much of a surface the ground has: 0 is smooth.
uniform float relief = 1.0;

varying vec3 world;
varying float stroke;
// How much sun comes through the leaves here, where a crown has its shadow.
varying float spots;

// The heights of the ground as they are right now, a point for each one of the mesh. So a hill
// can grow without a new mesh.
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform float height_area = 0.0;
uniform float height_points = 2.0;

float height_of(ivec2 point) {
	return texelFetch(height_map, clamp(point, ivec2(0), ivec2(int(height_points) - 1)), 0).r;
}

void vertex() {
	if (height_area > 0.0) {
		ivec2 point = ivec2(round((VERTEX.xz / height_area + 0.5) * (height_points - 1.0)));
		VERTEX.y = height_of(point);
		float left = height_of(point - ivec2(1, 0));
		float right = height_of(point + ivec2(1, 0));
		float before = height_of(point - ivec2(0, 1));
		float behind = height_of(point + ivec2(0, 1));
		NORMAL = normalize(vec3(left - right, 2.0 * height_area / (height_points - 1.0), before - behind));
	}
	world = VERTEX;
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

// The small stone in this spot, if there is one: how much of it covers the point, how dark the
// ground is right beside it, and which way its side leans here. `many` of ten squares have one.
vec4 pebble(vec2 p, float many, float seed) {
	vec2 cell = floor(p);
	float own = hash31(vec3(cell, seed));
	if (own > many * 0.1) {
		return vec4(0.0);
	}
	own /= many * 0.1;
	float turn = own * 40.0;
	vec2 middle = vec2(hash31(vec3(cell, seed + 1.0)), hash31(vec3(cell, seed + 2.0))) * 0.4 + 0.3;
	vec2 off = (fract(p) - middle) * mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	off *= vec2(1.0, 1.25 + 0.5 * fract(own * 7.0));
	float size = 0.10 + 0.10 * fract(own * 13.0);
	float far = length(off) / size;
	// From the spot itself: `far` jumps from one square to the next.
	float soft = max(length(fwidth(p)) / size, 0.12);
	float inside = 1.0 - smoothstep(1.0 - soft, 1.0, far);
	vec2 lean = (fract(p) - middle) / size;
	return vec4(inside, (1.0 - smoothstep(1.0, 1.5, far)) * (1.0 - inside), lean * inside * far);
}

// The same number for the same whole spot, always. `hash31` rounds a little differently from one
// square to the next once the spot is far from the middle, and a surface shows that as cracks.
float lot(ivec2 cell) {
	uint n = uint(cell.x) * 1597334677u ^ uint(cell.y) * 3812015801u;
	n = (n ^ (n >> 15u)) * 2246822519u;
	n = (n ^ (n >> 13u)) * 3266489917u;
	return float((n ^ (n >> 16u)) & 65535u) / 65535.0;
}

// Even swells, for a surface: the noise of the paint has steps, which would look like cracks.
float swell(vec2 p) {
	ivec2 i = ivec2(floor(p));
	vec2 f = p - floor(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
			mix(lot(i), lot(i + ivec2(1, 0)), f.x),
			mix(lot(i + ivec2(0, 1)), lot(i + ivec2(1, 1)), f.x), f.y);
}

// The normal of a surface that's `high` metres higher here, from how that changes to the pixels
// beside it.
vec3 bumped(vec3 normal, vec3 spot, float high) {
	vec3 across = dFdx(spot);
	vec3 down = dFdy(spot);
	vec3 one = cross(down, normal);
	vec3 other = cross(normal, across);
	float area = dot(across, one);
	vec3 slope = sign(area) * (dFdx(high) * one + dFdy(high) * other);
	return normalize(abs(area) * normal - slope);
}

// Round spots of sun between the leaves, big and small ones. They sway a little.
float dapples(vec2 p) {
	float all = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 q = p * (0.80 + 0.75 * float(i)) + float(i) * 7.3;
		vec2 cell = floor(q);
		float own = hash31(vec3(cell, 40.0 + float(i)));
		vec2 middle = vec2(hash31(vec3(cell, 43.0)), hash31(vec3(cell, 47.0))) * 0.26 + 0.37;
		middle += 0.05 * vec2(sin(TIME * 0.9 + own * 40.0), cos(TIME * 0.7 + own * 31.0));
		float size = 0.09 + 0.19 * fract(own * 17.0);
		float soft = max(fwidth(p.x) + fwidth(p.y), 0.05);
		float off = length(q - cell - middle);
		all = max(all, (1.0 - smoothstep(size - soft, size + soft, off)) * step(0.30, own));
	}
	return all;
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	float level = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	// The small patterns know the height too, or a steep bank would pull them out into streaks.
	stroke = strokes(world, vec3(1.9, 1.7, 1.5), away);
	vec2 marks = even_marks_at(at);
	vec3 color = brushed(meadow_color(at, world.y, stroke, marks.g), stroke, 0.10);
	// Single blades of light and dark, only close by.
	float blades = noise3(world * vec3(17.0, 14.0, 11.0)) - 0.5;
	color *= 1.0 + blades * 0.22 * (1.0 - smoothstep(7.0, 24.0, away)) * (1.0 - snow_cover);

	// Flowers are too small to be seen from far away, so the ground has their colour there.
	vec4 drift = texture(flower_map, at / flower_area + 0.5);
	float dabs = smoothstep(0.54, 0.62, noise3(vec3(at.x * 2.7, 31.0, at.y * 2.7)));
	drift *= dabs * in_bloom * smoothstep(14.0, 38.0, away) * (1.0 - snow_cover) * 0.8;
	color = color * (1.0 - drift.a) + drift.rgb;
	// Bent grass shows its light side, so gusts are seen from far away too.
	float blows = gust(at) * min(wind * 4.0, 1.0);
	color *= 1.0 + (blows - 0.3) * 0.09 * (1.0 - snow_cover);

	// The floor of a wood: old leaves, moss in soft patches, and nearly no grass. It ends in tongues.
	float wood = wood_at(at);
	spots = 0.0;
	if (wood > 0.0) {
		float under = patches(vec3(at.x * 0.42, 71.0, at.y * 0.42)) - 0.5;
		float in_wood = smoothstep(0.24, 0.62, wood + under * 0.8 + (stroke - 0.5) * 0.10);
		float heaps = noise3(vec3(at.x * 1.3, 73.0, at.y * 1.3));
		vec3 soil = mix(litter * vec3(0.72, 0.70, 0.70), litter * 1.10, smoothstep(0.30, 0.70, heaps));
		soil = mix(soil, mix(litter, fallen, 0.72), turning * smoothstep(0.30, 0.62, heaps + (stroke - 0.5) * 0.3));
		float mossy = smoothstep(0.54, 0.64, patches(vec3(at.x * 0.55 + 5.0, 77.0, at.y * 0.61)) + (stroke - 0.5) * 0.06);
		soil = mix(soil, meadow * vec3(0.74, 0.86, 0.62), mossy * 0.85);
		// Single leaves, only close by.
		float leaves_seen = in_wood * (1.0 - smoothstep(9.0, 24.0, away)) * (1.0 - 0.8 * mossy);
		if (leaves_seen > 0.0) {
			vec4 one = pebble(at * 5.2, 8.0, 51.0);
			vec4 other = pebble(at.yx * 7.1 + 3.7, 7.0, 57.0);
			soil = mix(soil, mix(litter, fallen, turning * 0.8) * 1.28, one.x * leaves_seen);
			soil = mix(soil, litter * 0.62, other.x * leaves_seen * (1.0 - one.x));
			soil *= 1.0 - 0.22 * one.y * leaves_seen;
		}
		color = mix(color, brushed(soil, stroke, 0.10), in_wood * (1.0 - 0.75 * snow_cover));
		// From far off the spots are too small, and all of the shade is a little lighter.
		float seen = 1.0 - smoothstep(60.0, 110.0, away);
		spots = mix(0.10, dapples(at), seen) * smoothstep(0.1, 0.5, wood) * (1.0 - snow_cover);
	}

	// Trodden bare, with grass coming through at the edges and small stones along them.
	float wobble = patches(vec3(at.x, 0.0, at.y) * 1.7 + 11.0) - 0.5;
	float trail = marks.r * (1.0 + wobble * 0.9) + (stroke - 0.5) * 0.10 * step(0.02, marks.r);
	float near = relief * (1.0 - smoothstep(22.0, 60.0, away));
	// The edge is ragged: grass pushes into the path in small tongues.
	float ragged = noise3(world * 5.5 + vec3(0.0, 21.0, 0.0)) - 0.5;
	trail += ragged * 0.12 * relief * step(0.02, marks.r) * (1.0 - smoothstep(0.62, 0.95, trail));
	// For the surface the edge stays soft, or it would be a row of dark specks.
	float worn = smoothstep(0.36, 0.72, trail);
	// Close by, single blades of grass and crumbs of earth make the edge.
	float beside = 1.0 - smoothstep(5.0, 14.0, away);
	float crumbs_here = relief * beside * step(0.02, marks.r);
	trail += (noise3(world * 21.0 + vec3(0.0, 33.0, 0.0)) - 0.5) * 0.10 * crumbs_here;
	float on_path = smoothstep(0.50, mix(0.57, 0.525, crumbs_here), trail);
	// How high the surface lies. Feet have worn the path down between the grass, wheels have
	// worn two ruts into it, and it's all clods and dips.
	vec2 turned = vec2(at.x * 0.86 + at.y * 0.51, at.y * 0.86 - at.x * 0.51);
	float clods = swell(at * 1.15) * 0.6 + swell(turned * 2.1) * 0.4;
	float lumps = swell(turned * 5.5);
	float grain = swell(at * 19.0);
	float few = smoothstep(0.45, 0.75, swell(at * 0.4 + 9.0));
	float rut = (1.0 - smoothstep(0.0, 0.10, abs(marks.r - 0.80))) * smoothstep(0.1, 0.4, clods);
	float high = -0.09 * smoothstep(0.34, 0.74, marks.r + wobble * 0.12) - rut * 0.02;
	high += (clods - 0.5) * mix(0.10, 0.12, worn) + (lumps - 0.5) * mix(0.008, 0.010 + 0.020 * few, worn);
	high += (grain - 0.5) * 0.0045 * (1.0 - smoothstep(3.0, 9.0, away));
	color = mix(color, path_color, 0.32 * smoothstep(0.26, 0.46, trail));
	// Damp and dark where it's low and worn, pale and dusty where it's high.
	float damp = smoothstep(0.42, 0.70, patches(vec3(at.x * 0.36, 61.0, at.y * 0.36)) + (0.5 - clods) * 0.30 + rut * 0.25);
	vec3 earth = path_color * mix(vec3(1.03, 1.02, 1.0), vec3(0.66, 0.60, 0.55), damp * 0.75 * relief);
	earth *= 1.0 + (lumps - 0.5) * 0.10 * near + (grain - 0.5) * 0.09 * relief * (1.0 - smoothstep(6.0, 16.0, away));
	vec3 trodden = mix(earth, earth * vec3(0.62, 0.58, 0.56), max(wet, puddles * 0.75));
	trodden = mix(trodden, snow_color.rgb, snow_cover * (0.35 + 0.5 * smoothstep(0.35, 0.65, wobble + 0.5)));
	color = mix(color, brushed(trodden, stroke, 0.09), on_path);
	// A dark lip of soil where the grass ends.
	float lip = smoothstep(0.40, 0.49, trail) * (1.0 - smoothstep(0.53, 0.68, trail));
	color *= mix(vec3(1.0), vec3(0.50, 0.44, 0.40), lip * 0.50 * relief * (1.0 - snow_cover * 0.6));
	// Sand where the sea is close: dark where it has just been, a line of what it left, and
	// grass that thins out in tongues.
	float inland = (world.y - sea_level) * 5.0 + wobble * 1.1;
	float shore = 1.0 - smoothstep(1.7, 2.5, inland + (patches(vec3(at.x * 0.33, 9.0, at.y * 0.40)) - 0.5) * 2.4);
	if (shore > 0.0) {
		float fold = patches(vec3(at.x * 0.9 + at.y * 0.3, 5.0, at.y * 1.1));
		vec3 beach = path_color * mix(vec3(1.0), vec3(0.90, 0.87, 0.86), smoothstep(0.42, 0.66, fold) * 0.6);
		beach = mix(beach, wet_sand, (1.0 - smoothstep(0.25, 0.75, inland)) * 0.9);
		float left = 1.0 - smoothstep(0.0, 0.30, abs(inland - 0.95));
		float crumbs = noise3(world * vec3(9.0, 10.0, 11.0));
		beach = mix(beach, wet_sand * 0.72, smoothstep(0.62, 0.74, crumbs) * left * 0.7 * (1.0 - smoothstep(14.0, 40.0, away)));
		beach = mix(beach, snow_color.rgb, snow_cover * smoothstep(0.7, 1.2, inland) * 0.85);
		color = mix(color, brushed(beach, stroke, 0.07), shore);
	}
	// What low tide has laid bare: ribs that the waves have left, along the shore.
	float bare = low_tide > 0.0 ? smoothstep(0.0, 0.05, sea_level - world.y) * (1.0 - smoothstep(-0.02, 0.06, sea_level - low_tide - world.y)) : 0.0;
	if (bare > 0.0) {
		float rib = sin(length(at) * 23.0 + swell(at * 0.8) * 8.0 + swell(turned * 0.31) * 11.0);
		rib *= bare * smoothstep(0.25, 0.6, swell(at * 0.5 + 40.0)) * (1.0 - smoothstep(9.0, 26.0, away));
		high += rib * 0.010;
		color *= (1.0 + rib * 0.07) * (1.0 - 0.24 * bare);
		// Pools of the sea, with a dark wet edge.
		float hollow = swell(at * 0.62 + 17.0) * 0.6 + swell(turned * 1.7) * 0.4;
		hollow += (1.0 - bare) * -0.4;
		color *= 1.0 - 0.20 * smoothstep(0.55, 0.64, hollow);
		vec3 pool = mix(color, day_light.rgb * vec3(0.24, 0.47, 0.56), 0.45 + 0.35 * smoothstep(0.64, 0.80, hollow));
		pool = mix(pool, day_light.rgb * vec3(0.80, 0.90, 0.95), smoothstep(0.60, 0.70, swell(vec2(at.x * 1.1 + at.y * 0.6 + TIME * 0.05, at.y * 3.0))) * 0.35);
		float filled = smoothstep(0.64, 0.652, hollow);
		color = mix(color, pool, filled);
		high *= 1.0 - smoothstep(0.54, 0.64, hollow);
	}
	// Soot in the middle, and grass that the heat has dried around it.
	float black = scorches > 0 ? burnt(at) : 0.0;
	if (black > 0.0) {
		vec3 soot = path_color * mix(0.13, 0.24, lumps * 0.6 + grain * 0.4);
		color = mix(color, straw * 0.80, smoothstep(0.02, 0.30, black) * 0.75 * (1.0 - snow_cover));
		color = mix(color, soot, smoothstep(0.22, 0.62, black) * 0.92);
	}
	// Small stones that feet have pushed aside, and gravel here and there where they walk.
	NORMAL = bumped(NORMAL, VERTEX, high * near * (1.0 - 0.6 * snow_cover));
	if (away < 30.0 && marks.r > 0.05) {
		float edge = smoothstep(0.22, 0.34, trail) * (1.0 - smoothstep(0.62, 0.80, trail));
		float seen = (1.0 - smoothstep(16.0, 30.0, away)) * (1.0 - snow_cover);
		vec4 big = pebble(at * 3.6, 2.8, 4.0) * edge * seen;
		vec4 small = pebble(turned * 9.0, 1.0 + 4.0 * few, 14.0) * on_path * seen * relief * (1.0 - smoothstep(8.0, 16.0, away));
		vec4 lies = big + small * (1.0 - big.x);
		color *= 1.0 - 0.32 * lies.y;
		vec3 kind = mix(stone_color, path_color, 0.30 + 0.5 * hash31(vec3(floor(at * 3.6), 8.0)));
		color = mix(color, kind * (1.0 - 0.25 * max(wet, puddles)), lies.x * 0.9);
		// Round, so the sun finds one side of them.
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(lies.z, 0.0, lies.w, 0.0)).xyz * 0.75);
	}
	color *= 1.0 - 0.14 * wet;
	color += ripples(at) * wet * (1.0 - smoothstep(8.0, 26.0, away)) * 0.16;
	color *= mix(vec3(1.0), vec3(0.42, 0.53, 0.64), pow(marks.g, 1.4));

	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	vec3 mirrored = day_light.rgb * vec3(0.62, 0.76, 0.88);
	color = puddled(color, at, puddles * (1.0 - snow_cover) * (1.0 - shore), level, on_path, mirrored, look, wet, TIME, away);

	ALBEDO = clouded(weathered(color, 1.0), at);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float through = LIGHT_IS_DIRECTIONAL ? max(ATTENUATION, spots * 0.85) : ATTENUATION;
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), through, stroke) * LIGHT_COLOR / PI;
}
