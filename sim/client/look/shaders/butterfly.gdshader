shader_type spatial;
// Butterflies, drawn many at a time and moved here. Each wanders around its own place, slows
// down, settles with its wings up, and goes on. INSTANCE_CUSTOM is its colour, where in all of
// this it begins, how far it wanders, and how high it settles.
render_mode specular_disabled;

// 0 when they aren't there. They grow and shrink, so nothing pops.
instance uniform float here = 1.0;

const float HINGE = 0.005;
// One time of flying and settling, in seconds, and wing beats for each second of flying.
const float ROUND = 13.0;
const float BEATS = 5.5;

vec3 wander(float s, float start, float reach) {
	vec3 at = vec3(sin(s * 0.31 + start * 5.0) + 0.5 * sin(s * 0.83 + start * 11.0), 0.0,
			cos(s * 0.27 + start * 7.0) + 0.5 * cos(s * 0.71 + start * 3.0));
	return at * reach * 0.66;
}

void moved(inout vec3 at, inout vec3 normal, vec4 own_numbers, float time) {
	float start = own_numbers.y;
	float t = time + start * 97.0;
	// Time that slows down until it stands still once in every round.
	float angle = t / ROUND * TAU;
	float s = t - ROUND / TAU * sin(angle);
	float flying = smoothstep(0.03, 0.35, 0.5 - 0.5 * cos(angle));
	float beat = sin(s * BEATS * TAU);
	float lift = mix(1.25 + 0.12 * sin(time * 1.1 + start * 9.0), 0.25 + 0.85 * beat, flying);

	float side = sign(at.x);
	float far = max(abs(at.x) - HINGE, 0.0);
	if (far > 0.0) {
		at.x = side * (HINGE + far * cos(lift));
		at.y += far * sin(lift);
		normal = normalize(vec3(normal.x * cos(lift) - side * normal.y * sin(lift), normal.y * cos(lift) + side * normal.x * sin(lift), normal.z));
	}
	at.y -= 0.026 * beat * flying;
	at *= here;

	vec3 place = wander(s, start, own_numbers.z);
	vec3 ahead = wander(s + 0.05, start, own_numbers.z) - place;
	vec2 way = normalize(ahead.xz + vec2(0.0, 0.00001));
	mat3 facing = mat3(vec3(way.y, 0.0, -way.x), vec3(0.0, 1.0, 0.0), vec3(way.x, 0.0, way.y));
	at = facing * at + place;
	at.y += own_numbers.w + flying * (0.50 + 0.18 * sin(s * 1.9 + start * 8.0) + 0.05 * sin(s * 6.1));
	normal = facing * normal;
}

#define MOVED
#include "painted.gdshaderinc"
