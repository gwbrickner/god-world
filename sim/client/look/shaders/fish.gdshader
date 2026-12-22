shader_type spatial;
// Fish that jump out of the sea now and then, drawn many at a time and moved here. The model
// swims toward +Z. INSTANCE_CUSTOM is its colour, where in its time it begins, and how far around its
// place it jumps.
render_mode specular_disabled;

instance uniform float here = 1.0;

#include "leap.gdshaderinc"

const float LONG = 0.17;
const float UNDER = 0.20;

void moved(inout vec3 at, inout vec3 normal, vec4 own_numbers, float time) {
	float age = leap_age(time, own_numbers.y);
	vec3 where = leap_place(time, own_numbers.y, own_numbers.z);
	float u = age / LEAP_TAKES;
	// The body bends like a bow, and the tail beats.
	float back = clamp(-at.z / LONG, -1.0, 1.0);
	at.x += 0.030 * max(back, 0.0) * max(back, 0.0) * sin(age * 26.0);
	at.y -= 0.030 * back * back;
	float up = 4.0 * (LEAP_HIGH + UNDER) * (1.0 - 2.0 * u);
	float lean = atan(up, LEAP_FAR);
	mat3 pitched = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(lean), -sin(lean)), vec3(0.0, sin(lean), cos(lean)));
	mat3 facing = mat3(vec3(cos(where.z), 0.0, -sin(where.z)), vec3(0.0, 1.0, 0.0), vec3(sin(where.z), 0.0, cos(where.z)));
	at = facing * (pitched * at + vec3(0.0, 4.0 * (LEAP_HIGH + UNDER) * u * (1.0 - u) - UNDER, (u - 0.5) * LEAP_FAR));
	at.xz += where.xy;
	normal = facing * pitched * normal;
	// The rest of the time it's deep down, where nobody sees it.
	at *= step(u, 1.0) * step(0.5, here);
}

#define MOVED
#include "painted.gdshaderinc"
