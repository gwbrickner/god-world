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
		vec3 color = mix(sky_color, top_color, smoothstep(0.0, 0.75, up));
		float toward_sun = max(dot(EYEDIR, sun_direction), 0.0);
		color = mix(color, glow_color, 0.55 * pow(toward_sun, 5.0) * (1.0 - overcast) * (1.0 - 0.75 * stars));
		// A few big stars, and a round moon.
		vec3 cell = EYEDIR * 42.0;
		float star = hash31(floor(cell));
		float spark = 1.0 - smoothstep(0.05, 0.05 + 0.13 * fract(star * 91.0), length(fract(cell) - 0.5));
		color += vec3(0.85, 0.90, 1.0) * spark * step(0.93, star) * stars * smoothstep(0.02, 0.15, up);
		color = mix(color, vec3(0.96, 0.95, 0.86), smoothstep(0.9988, 0.9991, toward_sun) * stars);
		// The lid: long soft folds, darker underneath.
		vec2 flat_sky = EYEDIR.xz / (0.18 + up);
		float fold = patches(vec3(flat_sky * vec2(0.9, 1.5), 3.0));
		color *= mix(1.0, mix(0.78, 1.14, smoothstep(0.25, 0.75, fold)), overcast);

		vec2 look = degrees(vec2(atan(EYEDIR.x, -EYEDIR.z), asin(EYEDIR.y)));
		for (int i = 0; i < CLOUDS; i++) {
			vec2 p = look - CLOUD_AT[i].xy;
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
		COLOR = color;
	}
}
