shader_type spatial;
// Small birds, drawn many at a time. flock.gd says where each one is, and this bends it:
// INSTANCE_CUSTOM is how far its wings are up, how far they're open, and how low it pecks.
render_mode specular_disabled;

const float HINGE = 0.036;
const float SHOULDER = 0.030;
const float WING = 0.094;
// Legs are below this.
const float LEGS = 0.040;

vec3 turn_x(vec3 v, float a) {
	return vec3(v.x, v.y * cos(a) - v.z * sin(a), v.y * sin(a) + v.z * cos(a));
}

// A wing, as if it were always the one at positive x.
vec3 bent(vec3 v, float fold, float lift) {
	v = turn_x(v, -fold * 0.95);
	float back = fold * 1.50;
	v.xz = vec2(v.x * cos(back) + v.z * sin(back), v.z * cos(back) - v.x * sin(back));
	return vec3(v.x * cos(lift) - v.y * sin(lift), v.y * cos(lift) + v.x * sin(lift), v.z);
}

void moved(inout vec3 at, inout vec3 normal, vec4 own_numbers, float time) {
	float open = own_numbers.y;
	float side = at.x < 0.0 ? -1.0 : 1.0;
	float far = abs(at.x) - HINGE;
	bool is_wing = far > 0.0 && abs(at.y - WING) < 0.012;
	if (is_wing) {
		vec3 joint = vec3(HINGE, WING, SHOULDER);
		vec3 from = bent(vec3(far, at.y - WING, at.z - SHOULDER), 1.0 - open, own_numbers.x * open);
		at = joint + from + vec3(-0.004, 0.012, 0.0) * (1.0 - open);
		at.x *= side;
		normal = bent(vec3(normal.x * side, normal.yz), 1.0 - open, own_numbers.x * open);
		normal.x *= side;
	}
	if (at.y > LEGS) {
		vec3 hip = vec3(0.0, 0.06, 0.0);
		at = hip + turn_x(at - hip, own_numbers.z);
		normal = turn_x(normal, own_numbers.z);
	} else {
		// In the air the legs are drawn in.
		at = mix(at, vec3(at.x * 0.6, 0.050, at.z * 0.5 - 0.02), open);
	}
}

#define MOVED
#include "painted.gdshaderinc"
