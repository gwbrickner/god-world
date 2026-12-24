shader_type sky;
// What you see is a soft wash of the season's sky colour with a few painted
// clouds. What lights the scene is violet from above and warm from the ground, so
// shade is cool but never grey.

#include "noise.gdshaderinc"
#include "clouds.gdshaderinc"

uniform vec3 sky_color : source_color;
uniform vec3 top_color : source_color;
uniform vec3 glow_color : source_color;
uniform vec3 cloud_color : source_color;
// How bright the light is that comes from the sky, wherever the sun doesn't reach.
uniform float shade_strength = 1.0;
uniform vec3 shade_from_above : source_color;
uniform vec3 shade_from_below : source_color;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
// 0 is a clear day, 1 one low lid of cloud.
uniform float overcast = 0.0;
// How much brighter the clouds are on the side where the sun is.
uniform float bright_side = 0.0;
uniform float stars = 0.0;
// How high up the sky has its deeper colour.
uniform float top_height = 0.75;
// How much of a dark bank of storm clouds stands low over the sea, away from the sun.
uniform float storm_bank = 0.0;
uniform vec3 bank_color : source_color;
// While the god makes weather there's a hole in the lid of clouds: how wide it is, from 6, the
// whole sky, to 0, closed. In it stands the sky without clouds.
uniform float opening = 0.0;
uniform vec3 open_sky : source_color;
uniform vec3 open_top : source_color;
uniform float open_stars = 0.0;
// Strange lights: how strong they are, and their colours from the foot up.
uniform float omen = 0.0;
uniform vec3 omen_low : source_color;
uniform vec3 omen_middle : source_color;
uniform vec3 omen_high : source_color;
// Seconds, for what moves up here. Only set while something does: a sky that changes costs more.
uniform float moment = 0.0;

// Lightning behind the clouds: how bright it is right now, which way over the ground it is, and
// whether one sees the bolt too. No two look the same.
uniform float flash = 0.0;
uniform vec2 flash_way = vec2(0.0, -1.0);
uniform float flash_seed = 0.0;
uniform float flash_bolt = 0.0;
uniform vec3 flash_color : source_color = vec3(0.9, 0.93, 1.0);

// How much of the flash one sees there: the clouds lit from inside, and the bolt under them.
vec2 lightning(vec3 eye) {
	vec2 way = normalize(eye.xz + vec2(0.00001));
	float across = degrees(atan(way.x * flash_way.y - way.y * flash_way.x, dot(way, flash_way)));
	float high = degrees(asin(eye.y));
	// Heaps of cloud that light up more or less, brightest where the bolt comes from.
	float heaps = patches(vec3(across * 0.075, high * 0.16, flash_seed));
	float edge = noise3(vec3(across * 0.05, high * 0.09, flash_seed + 9.0)) - 0.5;
	float away = length(vec2(across / 38.0, (high - 13.0) / 17.0)) + 0.55 * edge;
	float clouds = (1.0 - smoothstep(0.0, 1.0, away)) * mix(0.42, 1.0, smoothstep(0.30, 0.68, heaps));
	// A few straight pieces, thinner toward the ground.
	float piece = high / 2.1;
	float from = hash31(vec3(floor(piece), flash_seed, 1.0));
	float to = hash31(vec3(floor(piece) + 1.0, flash_seed, 1.0));
	float line = abs(across - 3.4 * (mix(from, to, fract(piece)) - 0.5));
	float wide = mix(0.07, 0.17, clamp(high / 15.0, 0.0, 1.0));
	float bolt = (1.0 - smoothstep(wide, wide + 0.10, line)) * smoothstep(18.0, 13.0, high) * step(0.0, high);
	bolt = max(bolt, 0.28 * exp(-line * 1.6) * smoothstep(18.0, 11.0, high));
	return vec2(clouds, bolt * flash_bolt);
}

// Curtains of light over the horizon, in slow folds: colour, and how much of it.
vec4 lights(vec3 eye) {
	vec2 way = normalize(eye.xz + vec2(0.00001));
	float high = degrees(asin(eye.y));
	vec4 all = vec4(0.0);
	for (int i = 0; i < 3; i++) {
		float n = float(i);
		vec3 round_it = vec3(way * (1.5 + 0.4 * n), moment * 0.020 + n * 7.0);
		float foot = 9.0 + 9.0 * n + 13.0 * (noise3(round_it) - 0.5) + 5.0 * (noise3(round_it * 2.7 + 3.0) - 0.5);
		float up = (high - foot) / (17.0 + 5.0 * n);
		float curtain = smoothstep(0.0, 0.10, up) * exp(-max(up, 0.0) * 2.6);
		// Long thin folds that hang down, and wide parts where there's nothing.
		float folds = 0.45 + 0.55 * smoothstep(0.30, 0.72, noise3(vec3(way * 15.0, moment * 0.05 + n * 5.0)));
		float parts = smoothstep(0.36, 0.62, noise3(vec3(way * 1.1, moment * 0.012 + n * 11.0)));
		float much = curtain * folds * parts * (1.0 - 0.22 * n);
		vec3 color = mix(omen_low, omen_middle, smoothstep(0.02, 0.32, up));
		color = mix(color, omen_high, smoothstep(0.28, 0.85, up));
		all.rgb = mix(all.rgb, color, much / max(much + all.a, 0.001));
		all.a = 1.0 - (1.0 - all.a) * (1.0 - much);
	}
	return all;
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = mix(shade_from_below, shade_from_above, smoothstep(-0.6, 0.5, EYEDIR.y));
		COLOR *= shade_strength;
	} else {
		float up = clamp(EYEDIR.y, 0.0, 1.0);
		vec3 color = mix(sky_color, top_color, smoothstep(0.0, top_height, up));
		float toward_sun = max(dot(EYEDIR, sun_direction), 0.0);
		color = mix(color, glow_color, 0.55 * pow(toward_sun, 5.0) * (1.0 - overcast) * (1.0 - 0.75 * stars));
		vec3 starlight = vec3(0.0);
		// A few big stars, many small ones behind them, and a round moon.
		for (int layer = 0; layer < 2; layer++) {
			vec3 cell = EYEDIR * (layer == 0 ? 42.0 : 78.0);
			float star = hash31(floor(cell));
			float size = (layer == 0 ? 0.13 : 0.10) * fract(star * 91.0);
			// Off the middle of its square, or they stand in rows.
			vec3 at = 0.5 + 0.5 * (fract(star * vec3(37.0, 173.0, 419.0)) - 0.5);
			float spark = 1.0 - smoothstep(0.05, 0.05 + size, length(fract(cell) - at));
			spark *= layer == 0 ? step(0.82, star) : 0.62 * step(0.50, star);
			starlight += vec3(0.85, 0.90, 1.0) * spark * smoothstep(0.01, 0.10, up);
		}
		color += starlight * stars;
		float moon = smoothstep(0.9988, 0.9991, toward_sun);
		color = mix(color, vec3(0.96, 0.95, 0.86), moon * stars);
		// The lid: long soft folds, darker underneath.
		vec2 flat_sky = EYEDIR.xz / (0.18 + up);
		float fold = patches(vec3(flat_sky * vec2(0.9, 1.5), 3.0));
		color *= mix(1.0, mix(0.78, 1.14, smoothstep(0.25, 0.75, fold)), overcast);
		if (bright_side > 0.0) {
			float side = dot(normalize(EYEDIR.xz + vec2(0.0001)), normalize(sun_direction.xz));
			float bright = pow(0.5 + 0.5 * side, 3.0) * (1.0 - 0.6 * up) * overcast * bright_side;
			color *= 1.0 - 0.18 * overcast * bright_side;
			color += (glow_color * 0.5 + 0.25) * dot(color, vec3(0.33)) * 0.9 * bright;
		}

		if (opening > 0.0) {
			// The edge of the hole is as uneven as heaps of cloud.
			float heaps = patches(vec3(flat_sky * 0.8, 5.0 + moment * 0.03)) - 0.5;
			heaps += 0.45 * (patches(vec3(flat_sky * 2.3, 9.0 + moment * 0.04)) - 0.5);
			float inside = opening + heaps * min(opening, 1.0) * 1.5 - length(flat_sky);
			vec3 clear_sky = mix(open_sky, open_top, smoothstep(0.0, top_height, up));
			clear_sky = mix(clear_sky, glow_color, 0.55 * pow(toward_sun, 5.0) * (1.0 - 0.75 * open_stars));
			clear_sky = mix(clear_sky + starlight * open_stars, vec3(0.96, 0.95, 0.86), moon * open_stars);
			// The light catches the edge of the clouds around it.
			float rim = 1.0 - smoothstep(0.0, 0.42, -inside);
			color = mix(color, mix(cloud_color, glow_color, 0.5), rim * 0.55 * smoothstep(0.0, 0.5, opening));
			color = mix(color, clear_sky, smoothstep(-0.03, 0.05, inside));
		}
		if (omen > 0.0) {
			vec4 strange = lights(EYEDIR);
			// At night they shine, and by day they stand pale before the blue.
			vec3 shines = mix(mix(color, strange.rgb, 0.72), color + strange.rgb * 0.75, stars);
			color = mix(color, shines, strange.a * omen * (1.0 - 0.55 * overcast));
		}

		vec2 look = degrees(vec2(atan(EYEDIR.x, -EYEDIR.z), asin(EYEDIR.y)));
		for (int i = 0; i < CLOUDS; i++) {
			vec2 p = from_cloud(look, i);
			if (abs(p.x) < 1.3 && abs(p.y) < 0.8) {
				p += (noise3(vec3(p * 5.0, float(i) * 3.0)) - 0.5) * 0.07;
				vec2 shape = cloud(p);
				float lit = smoothstep(0.05, 0.75, shape.y + p.x * 0.18);
				vec3 body = mix(mix(sky_color, cloud_color, 0.42), cloud_color, lit);
				color = mix(color, body, (1.0 - smoothstep(-0.03, 0.03, shape.x)) * 0.92 * (1.0 - overcast));
			}
		}
		if (storm_bank > 0.0) {
			float across = look.x + 24.0;
			// Heaps on heaps, highest in the middle and lower toward the sun.
			float top = 5.2 * exp(-pow(across / 36.0, 2.0)) - 0.6;
			top += 2.6 * noise3(vec3(across * 0.13, 1.0, 2.0));
			top += 1.5 * sqrt(abs(sin(across * 0.31 + 2.0 * noise3(vec3(across * 0.10, 3.0, 2.0)))));
			top += 0.6 * sqrt(abs(sin(across * 0.93 + 1.7)));
			float under = top - look.y;
			// Inside it, softer heaps, each lit a little from above.
			float folds = patches(vec3(look.x * 0.22, look.y * 0.55, 8.0));
			vec3 body = mix(bank_color * 0.88, bank_color * 1.32, smoothstep(0.40, 0.66, folds));
			// The low sun catches the upper edge, in some places more than in others.
			float caught = smoothstep(0.35, 0.65, noise3(vec3(look.x * 0.30, 2.0, 6.0)));
			float rim = 1.0 - smoothstep(0.10, 0.30 + 0.9 * caught, under + (folds - 0.5) * 0.9);
			body = mix(body, mix(bank_color * 1.7, cloud_color, 0.35 + 0.55 * caught), rim);
			// Rain still falls under it, far out.
			float veil = 0.5 + 0.5 * noise3(vec3(look.x * 0.55 + look.y * 0.4, 4.0, 1.0));
			body = mix(body, sky_color, 0.62 * veil * (1.0 - smoothstep(0.2, 2.6, look.y)));
			color = mix(color, body, smoothstep(-0.03, 0.06, under) * storm_bank);
		}
		if (flash > 0.0) {
			vec2 lit = lightning(EYEDIR);
			color = mix(color, flash_color, 0.62 * lit.x * flash);
			color = mix(color, vec3(1.0), 0.95 * lit.y * smoothstep(0.05, 0.6, flash));
		}
		COLOR = color;
	}
}
