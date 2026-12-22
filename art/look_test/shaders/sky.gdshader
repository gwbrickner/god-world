shader_type sky;
// What you see is a soft wash of the season's sky colour with a few painted
// clouds. What lights the scene is violet from above and warm from the ground, so
// shade is cool but never grey.

#include "noise.gdshaderinc"

const int CLOUDS = 7;
// Compass angle and height in degrees, and size.
const vec3 CLOUD_AT[CLOUDS] = {
	vec3(-7.0, 9.5, 0.95), vec3(-51.0, 14.0, 1.15), vec3(9.0, 21.0, 0.7), vec3(62.0, 13.0, 1.2),
	vec3(118.0, 17.0, 0.9), vec3(172.0, 12.0, 1.1), vec3(-112.0, 15.0, 1.0)
};
// The puffs of a cloud: place and radius. All stand on one flat base.
const vec3 PUFFS[5] = {
	vec3(-0.62, 0.02, 0.20), vec3(-0.26, 0.15, 0.31), vec3(0.16, 0.10, 0.27),
	vec3(0.50, 0.03, 0.21), vec3(0.80, -0.02, 0.13)
};

// How far the clouds have gone since the start, in degrees.
global uniform float cloud_turn;

uniform vec3 sky_color : source_color;
uniform vec3 top_color : source_color;
uniform vec3 glow_color : source_color;
uniform vec3 cloud_color : source_color;
uniform vec3 shade_from_above : source_color;
uniform vec3 shade_from_below : source_color;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);
// 0 is a clear day, 1 one low lid of cloud.
uniform float overcast = 0.0;
uniform float stars = 0.0;
// How high up the sky has its deeper colour.
uniform float top_height = 0.75;
// How much of a dark bank of storm clouds stands low over the sea, away from the sun.
uniform float storm_bank = 0.0;
uniform vec3 bank_color : source_color;

// How far outside the cloud's edge a point is, and how far up inside it.
vec2 cloud(vec2 p) {
	float d = 1e3;
	for (int i = 0; i < 5; i++) {
		float next = length(p - PUFFS[i].xy) - PUFFS[i].z;
		float h = clamp(0.5 + 0.5 * (d - next) / 0.05, 0.0, 1.0);
		d = mix(d, next, h) - 0.05 * h * (1.0 - h);
	}
	float base = -0.10 - p.y;
	float k = clamp(0.5 - 0.5 * (d - base) / 0.10, 0.0, 1.0);
	return vec2(mix(d, base, k) + 0.10 * k * (1.0 - k), (p.y + 0.10) / 0.5);
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = mix(shade_from_below, shade_from_above, smoothstep(-0.6, 0.5, EYEDIR.y));
	} else {
		float up = clamp(EYEDIR.y, 0.0, 1.0);
		vec3 color = mix(sky_color, top_color, smoothstep(0.0, top_height, up));
		float toward_sun = max(dot(EYEDIR, sun_direction), 0.0);
		color = mix(color, glow_color, 0.55 * pow(toward_sun, 5.0) * (1.0 - overcast) * (1.0 - 0.75 * stars));
		// A few big stars, many small ones behind them, and a round moon.
		for (int layer = 0; layer < 2; layer++) {
			vec3 cell = EYEDIR * (layer == 0 ? 42.0 : 78.0);
			float star = hash31(floor(cell));
			float size = (layer == 0 ? 0.13 : 0.10) * fract(star * 91.0);
			// Off the middle of its square, or they stand in rows.
			vec3 at = 0.5 + 0.5 * (fract(star * vec3(37.0, 173.0, 419.0)) - 0.5);
			float spark = 1.0 - smoothstep(0.05, 0.05 + size, length(fract(cell) - at));
			spark *= layer == 0 ? step(0.82, star) : 0.62 * step(0.50, star);
			color += vec3(0.85, 0.90, 1.0) * spark * stars * smoothstep(0.01, 0.10, up);
		}
		color = mix(color, vec3(0.96, 0.95, 0.86), smoothstep(0.9988, 0.9991, toward_sun) * stars);
		// The lid: long soft folds, darker underneath.
		vec2 flat_sky = EYEDIR.xz / (0.18 + up);
		float fold = patches(vec3(flat_sky * vec2(0.9, 1.5), 3.0));
		color *= mix(1.0, mix(0.78, 1.14, smoothstep(0.25, 0.75, fold)), overcast);

		vec2 look = degrees(vec2(atan(EYEDIR.x, -EYEDIR.z), asin(EYEDIR.y)));
		for (int i = 0; i < CLOUDS; i++) {
			vec2 p = look - CLOUD_AT[i].xy + vec2(cloud_turn, 0.0);
			p.x = mod(p.x + 180.0, 360.0) - 180.0;
			p /= 9.0 * CLOUD_AT[i].z;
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
		COLOR = color;
	}
}
