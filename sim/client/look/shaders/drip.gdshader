shader_type spatial;
// Drops that burst on the ground around the camera. Each instance is one, and comes back at
// another spot. It stands upright and shows a small crown of water for a fifth of a second.
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

global uniform vec4 day_light : source_color;

#include "noise.gdshaderinc"
#include "land.gdshaderinc"

uniform vec3 color : source_color;
uniform float count = 500.0;
// How much it rains, from 0 to 1.
uniform float amount = 0.0;
// Around the camera, in metres.
const float WIDE = 20.0;
const float SEA = -0.6;
const float LASTS = 0.22;
const float EVERY = 0.55;

varying float age;
varying float shown;

void vertex() {
	float n = float(INSTANCE_ID);
	float t = TIME / EVERY + n * 0.61803;
	float turn = floor(t);
	age = fract(t) * EVERY / LASTS;
	vec2 at = vec2(hash31(vec3(n, turn, 1.0)), hash31(vec3(n, turn, 2.0))) * WIDE;
	at = mod(at - CAMERA_POSITION_WORLD.xz + WIDE * 0.5, WIDE) - WIDE * 0.5 + CAMERA_POSITION_WORLD.xz;
	float up = land_size.x > 0.0 ? max(land_at(at), SEA) : 0.0;
	vec3 spot = vec3(at.x, up, at.y);
	float far = length(spot - CAMERA_POSITION_WORLD);
	shown = step(n + 0.5, amount * count) * step(age, 1.0) * (1.0 - smoothstep(6.0, 10.0, far));
	float size = shown > 0.0 ? 0.7 + 0.6 * hash31(vec3(n, turn, 3.0)) : 0.0;
	vec3 right = normalize(INV_VIEW_MATRIX[0].xyz);
	VERTEX = spot + (right * VERTEX.x + vec3(0.0, VERTEX.y, 0.0)) * size;
}

void fragment() {
	// Three drops fly out of it in small arcs.
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float white = 0.0;
	for (int i = 0; i < 3; i++) {
		float way = float(i) - 1.0;
		vec2 at = vec2(way * 0.62 * age, 0.08 + (2.6 - 0.5 * abs(way)) * age * (1.0 - age));
		white = max(white, 1.0 - smoothstep(0.07, 0.17, length((p - at) * vec2(1.0, 0.8))));
	}
	white = max(white, (1.0 - smoothstep(0.03, 0.10, p.y)) * (1.0 - smoothstep(0.7 * age, 0.7 * age + 0.2, abs(p.x))) * (1.0 - age));
	ALBEDO = color * max(day_light.rgb, vec3(0.16, 0.18, 0.20));
	ALPHA = white * 0.55 * (1.0 - age * age) * shown;
}
