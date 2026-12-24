shader_type spatial;
// A shoal that swims in a ring, close under the water. The model's origin is the ring's middle, on
// the surface. All of it is moved here, so many shoals can be drawn at a time.
render_mode specular_disabled;

const float ROUND = 0.55;  // how far they turn in a second, in radians
const float BEND = 0.013;
// So many waves fit around the ring. A whole number, or a fish would break in two.
const float WAVES = 13.0;
const float BEATS = 9.0;

void moved(inout vec3 at, inout vec3 normal, vec4 own_numbers, float time) {
	// Their bodies bend in a wave that runs from the nose to the tail.
	float angle = atan(-at.z, at.x);
	float far = length(at.xz);
	at.xz *= 1.0 + BEND * sin(angle * WAVES + time * BEATS + far * 9.0) / max(far, 0.05);
	// The ring gets wider and closer again, as if they looked for something.
	at.xz *= 1.0 + 0.10 * sin(time * 0.37);
	at.y += 0.03 * sin(angle * 2.0 + time * 0.6);
	float turn = time * ROUND;
	mat2 around = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn)));
	at.xz = around * at.xz;
	normal.xz = around * normal.xz;
}

#define MOVED
#include "painted.gdshaderinc"
