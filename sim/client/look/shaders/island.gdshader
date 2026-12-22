shader_type spatial;
// The ground of the island: a meadow with patches, paths where people really walk, shade beside
// walls, and rain and snow on it.
render_mode specular_disabled;

#include "meadow.gdshaderinc"
#include "wind.gdshaderinc"

uniform vec3 stone_color : source_color;
uniform vec3 wet_sand : source_color;
uniform float sea_level = -0.6;
// Drifts of flowers: their colour, as strong as they stand there, and how many bloom now.
uniform sampler2D flower_map : hint_default_transparent, filter_linear, repeat_disable;
uniform float flower_area = 1.0;
// How much water still stands on the ground from the last rain, and the sky in it.
uniform float puddles = 0.0;
uniform vec3 puddle_sky : source_color;
uniform float in_bloom = 0.0;

varying vec3 world;
varying float stroke;

void vertex() {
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

// The small stone in this spot: whether it covers the point, and how light it is there.
vec3 pebble(vec2 p) {
	vec2 cell = floor(p * 3.6);
	float own = hash31(vec3(cell, 4.0));
	vec2 middle = vec2(hash31(vec3(cell, 5.0)), hash31(vec3(cell, 6.0))) * 0.5 + 0.25;
	vec2 off = (fract(p * 3.6) - middle) * vec2(1.0, 0.75 + own);
	float size = 0.07 + 0.10 * own;
	float inside = 1.0 - smoothstep(size * 0.85, size, length(off));
	// Lit from above on one side, like the rocks.
	return vec3(inside * step(0.62, own), 0.88 + 0.9 * dot(off, vec2(-0.7, -0.7)), 0.0);
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	stroke = strokes(vec3(at.x, 0.0, at.y), vec3(1.9, 1.0, 1.5), away);
	vec2 marks = marks_at(at);
	vec3 color = brushed(meadow_color(at, world.y, stroke, marks.g), stroke, 0.10);
	// Single blades of light and dark, only close by.
	float blades = noise3(vec3(at.x * 17.0, 1.0, at.y * 11.0)) - 0.5;
	color *= 1.0 + blades * 0.22 * (1.0 - smoothstep(7.0, 24.0, away)) * (1.0 - snow_cover);

	// Flowers are too small to be seen from far away, so the ground has their colour there.
	vec4 drift = texture(flower_map, at / flower_area + 0.5);
	float dabs = smoothstep(0.54, 0.62, noise3(vec3(at.x * 2.7, 31.0, at.y * 2.7)));
	drift *= dabs * in_bloom * smoothstep(14.0, 38.0, away) * (1.0 - snow_cover) * 0.8;
	color = color * (1.0 - drift.a) + drift.rgb;
	// Bent grass shows its light side, so gusts are seen from far away too.
	float blows = gust(at) * min(wind * 4.0, 1.0);
	color *= 1.0 + (blows - 0.3) * 0.09 * (1.0 - snow_cover);

	// Trodden bare, with grass coming through at the edges and small stones along them.
	float wobble = patches(vec3(at.x, 0.0, at.y) * 1.7 + 11.0) - 0.5;
	float trail = marks.r * (1.0 + wobble * 0.9) + (stroke - 0.5) * 0.10 * step(0.02, marks.r);
	float on_path = smoothstep(0.50, 0.57, trail);
	color = mix(color, path_color, 0.32 * smoothstep(0.26, 0.46, trail));
	vec3 trodden = mix(path_color, path_color * vec3(0.62, 0.58, 0.56), max(wet, puddles * 0.75));
	trodden = mix(trodden, snow_color.rgb, snow_cover * (0.35 + 0.5 * smoothstep(0.35, 0.65, wobble + 0.5)));
	color = mix(color, brushed(trodden, stroke, 0.09), on_path);
	// Sand where the sea is close: dark where it has just been, a line of what it left, and
	// grass that thins out in tongues.
	float inland = (world.y - sea_level) * 5.0 + wobble * 1.1;
	float shore = 1.0 - smoothstep(1.7, 2.5, inland + (patches(vec3(at.x * 0.33, 9.0, at.y * 0.40)) - 0.5) * 2.4);
	if (shore > 0.0) {
		float fold = patches(vec3(at.x * 0.9 + at.y * 0.3, 5.0, at.y * 1.1));
		vec3 beach = path_color * mix(vec3(1.0), vec3(0.90, 0.87, 0.86), smoothstep(0.42, 0.66, fold) * 0.6);
		beach = mix(beach, wet_sand, (1.0 - smoothstep(0.25, 0.75, inland)) * 0.9);
		float left = 1.0 - smoothstep(0.0, 0.30, abs(inland - 0.95));
		float crumbs = noise3(vec3(at.x * 9.0, 1.0, at.y * 11.0));
		beach = mix(beach, wet_sand * 0.72, smoothstep(0.62, 0.74, crumbs) * left * 0.7 * (1.0 - smoothstep(14.0, 40.0, away)));
		beach = mix(beach, snow_color.rgb, snow_cover * smoothstep(0.7, 1.2, inland) * 0.85);
		color = mix(color, brushed(beach, stroke, 0.07), shore);
	}
	// A few small stones that feet have pushed aside.
	vec3 stone = pebble(at);
	float edge = smoothstep(0.22, 0.34, trail) * (1.0 - smoothstep(0.62, 0.80, trail));
	float lies = stone.x * edge * (1.0 - smoothstep(14.0, 30.0, away)) * (1.0 - snow_cover);
	color = mix(color, mix(stone_color, path_color, 0.45) * stone.y, lies * 0.85);
	// Puddles, where feet have pressed the ground down. They dry up from the edge.
	float hollow = patches(vec3(at.x * 0.55, 33.0, at.y * 0.55)) + 0.05 * smoothstep(0.5, 0.9, trail);
	float rim = mix(0.86, 0.675, puddles);
	float pool = smoothstep(rim, rim + 0.015, hollow) * smoothstep(0.30, 0.42, trail) * step(0.02, puddles) * (1.0 - snow_cover);
	float bank = smoothstep(rim - 0.05, rim, hollow) * smoothstep(0.30, 0.42, trail) * step(0.02, puddles);
	color *= 1.0 - 0.22 * bank * (1.0 - snow_cover);
	float shine = smoothstep(0.35, 0.65, noise3(vec3(at.x * 0.8, TIME * 0.12, at.y * 2.2)));
	color = mix(color, mix(puddle_sky * 0.72, puddle_sky, shine), pool * 0.80);
	color *= 1.0 - 0.14 * wet;
	color += ripples(at) * wet * (1.0 - smoothstep(8.0, 26.0, away)) * 0.16;
	color *= mix(vec3(1.0), vec3(0.42, 0.53, 0.64), pow(marks.g, 1.4));

	ALBEDO = clouded(weathered(color, 1.0), at);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
