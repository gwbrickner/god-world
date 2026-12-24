shader_type spatial;
// Rain that runs off a roof: at each spot along its lower edge a drop swells, falls, and bursts
// on the ground. Each instance is one spot, with its own beat. A drop and its splash are two squares
// of the same mesh: the vertex colour's red is 1 on the splash.
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

global uniform vec4 day_light : source_color;

#include "noise.gdshaderinc"
#include "land.gdshaderinc"

uniform vec3 color : source_color;
// How many of the drops fall, from 0 to 1.
uniform float amount = 0.0;
const float EVERY = 1.5;
const float SWELLS = 0.25;
const float PULLS = 9.8;
const float LASTS = 0.24;
const float SEEN_UP_TO = 34.0;

varying float age;
varying float shown;
varying flat float is_splash;

void vertex() {
	vec3 edge = MODEL_MATRIX[3].xyz;
	float own = hash31(edge * 3.7);
	float t = TIME / EVERY + own;
	float turn = floor(t);
	float since = fract(t) * EVERY;
	float ground = land_size.x > 0.0 ? land_at(edge.xz) : edge.y - INSTANCE_CUSTOM.x;
	float high = max(edge.y - ground, 0.1);
	float falls = sqrt(2.0 * high / PULLS);
	float air = since - SWELLS;
	is_splash = COLOR.r;
	age = is_splash > 0.5 ? (air - falls) / LASTS : 0.0;
	bool now = is_splash > 0.5 ? age >= 0.0 && age < 1.0 : air < falls;
	float far = length(edge - CAMERA_POSITION_WORLD);
	shown = now && hash31(vec3(edge.xz, turn)) < amount ? 1.0 - smoothstep(SEEN_UP_TO * 0.7, SEEN_UP_TO, far) : 0.0;
	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz);
	vec3 at = edge;
	vec2 size = vec2(1.0);
	if (is_splash > 0.5) {
		at.y = ground;
	} else {
		float down = max(air, 0.0);
		at.y -= 0.5 * PULLS * down * down;
		// Longer the faster it is, and never thinner than a pixel.
		size = vec2(max(1.0, far * 0.07), 1.0 + down * 7.0) * smoothstep(0.0, SWELLS, since);
		at.y = max(at.y, ground + VERTEX.y * size.y * 0.5);
	}
	at += (right * VERTEX.x * size.x + vec3(0.0, VERTEX.y * size.y, 0.0)) * step(0.001, shown);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float white;
	if (is_splash > 0.5) {
		white = 0.0;
		for (int i = 0; i < 3; i++) {
			float way = float(i) - 1.0;
			vec2 at = vec2(way * 0.62 * age, 0.08 + (2.6 - 0.5 * abs(way)) * age * (1.0 - age));
			white = max(white, 1.0 - smoothstep(0.07, 0.17, length((p - at) * vec2(1.0, 0.8))));
		}
		white = max(white, (1.0 - smoothstep(0.03, 0.10, p.y)) * (1.0 - smoothstep(0.7 * age, 0.7 * age + 0.2, abs(p.x))) * (1.0 - age));
		white *= 1.0 - age * age;
	} else {
		white = 1.0 - smoothstep(0.5, 1.0, length(vec2(p.x, p.y * 2.0 - 1.0)));
	}
	ALBEDO = color * max(day_light.rgb, vec3(0.16, 0.18, 0.20));
	ALPHA = white * 0.6 * shown;
}
