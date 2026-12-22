shader_type spatial;
// Bees, drawn many at a time and moved here. Each goes from flower to flower around its own
// place, and hangs over every one of them for a moment. INSTANCE_CUSTOM is its colour, where in
// all of this it begins, how far it goes, and how high the flowers are.
render_mode specular_disabled;

// 0 when they aren't there. They grow and shrink, so nothing pops.
instance uniform float here = 1.0;

const float HINGE = 0.009;
// From one flower to the next, in seconds, and the share of it that it stays.
const float HOP = 2.4;
const float STAYS = 0.62;

float some(float a, float b) {
	return fract(sin(a * 12.9898 + b * 78.233) * 43758.5453);
}

vec3 flower(float number, float start, float reach) {
	float way = some(number, start) * TAU;
	float far = sqrt(some(number + 0.5, start)) * reach;
	return vec3(cos(way) * far, some(number + 0.25, start) * 0.16, sin(way) * far);
}

void moved(inout vec3 at, inout vec3 normal, vec4 own_numbers, float time) {
	float start = own_numbers.y;
	float t = time / HOP + start * 53.0;
	float number = floor(t);
	float gone = smoothstep(STAYS, 1.0, t - number);
	vec3 before = flower(number - 1.0, start, own_numbers.z);
	vec3 from = flower(number, start, own_numbers.z);
	vec3 to = flower(number + 1.0, start, own_numbers.z);

	// Wings that tremble. Real ones are too fast to see, and would only flicker.
	float side = sign(at.x);
	float far = max(abs(at.x) - HINGE, 0.0);
	if (far > 0.0 && at.y > 0.0175) {
		float lift = 0.45 + 0.30 * sin(time * 48.0 + start * 40.0);
		at.x = side * (HINGE + far * cos(lift));
		at.y += far * sin(lift);
	}
	at *= here;

	// It turns to the next flower while it hangs over this one.
	vec2 way = mix(normalize(from.xz - before.xz + vec2(0.0001, 0.0)), normalize(to.xz - from.xz + vec2(0.0001, 0.0)), smoothstep(0.25, STAYS, t - number));
	way = normalize(way + vec2(0.0001, 0.0002));
	mat3 facing = mat3(vec3(way.y, 0.0, -way.x), vec3(0.0, 1.0, 0.0), vec3(way.x, 0.0, way.y));
	vec3 place = mix(from, to, gone);
	place.y += sin(gone * PI) * 0.22 + 0.018 * sin(time * 5.3 + start * 30.0);
	place.xz += 0.02 * vec2(sin(time * 3.1 + start * 9.0), cos(time * 2.7 + start * 21.0));
	at = facing * at + place;
	at.y += own_numbers.w;
	normal = facing * normal;
}

#define MOVED
#include "painted.gdshaderinc"
