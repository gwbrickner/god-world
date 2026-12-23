shader_type spatial;
// The rings where a fish came out of the water and where it went in again. One square that
// lies on the sea for each fish, with the same INSTANCE_CUSTOM.
render_mode specular_disabled, depth_draw_never, shadows_disabled, cull_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "leap.gdshaderinc"

uniform vec3 foam : source_color;
instance uniform float here = 1.0;

const float WIDE = 3.4;
const float LASTS = 2.6;

varying flat vec4 numbers;
varying vec2 at;

void vertex() {
	numbers = INSTANCE_CUSTOM;
	float age = leap_age(TIME, numbers.y);
	vec3 where = leap_place(TIME, numbers.y, numbers.z);
	at = VERTEX.xz * WIDE;
	vec2 turned = vec2(at.x * cos(where.z) + at.y * sin(where.z), at.y * cos(where.z) - at.x * sin(where.z));
	VERTEX = vec3(turned.x + where.x, 0.0, turned.y + where.y) * step(age, LEAP_TAKES + LASTS);
}

float rings(vec2 off, float age, float ragged) {
	float far = length(off) + ragged * 0.05;
	float white = 0.0;
	for (int i = 0; i < 2; i++) {
		float t = age / LASTS - float(i) * 0.16;
		if (t > 0.0 && t < 1.0) {
			float ring = 0.08 + 1.05 * sqrt(t);
			float thin = mix(0.050, 0.018, t);
			white += (1.0 - smoothstep(thin * 0.5, thin, abs(far - ring))) * (1.0 - t) * (1.0 - t);
		}
	}
	// A little foam right where it broke the water.
	float foamy = age > 0.0 ? 1.0 - smoothstep(0.0, 0.7, age) : 0.0;
	return white + (1.0 - smoothstep(0.10, 0.19, far + ragged * 0.12)) * foamy;
}

void fragment() {
	float age = leap_age(TIME, numbers.y);
	float ragged = noise3(vec3(at * 3.4 + numbers.y * 30.0, TIME * 0.3)) - 0.5;
	float half_way = LEAP_FAR * 0.36;
	float white = rings(at + vec2(0.0, half_way), age, ragged) + rings(at - vec2(0.0, half_way), age - LEAP_TAKES * 0.86, ragged);
	ALBEDO = weathered(foam, 1.0);
	ALPHA = clamp(white, 0.0, 1.0) * 0.8 * step(0.5, here);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
