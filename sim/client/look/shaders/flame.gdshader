shader_type spatial;
// An open fire: a few flames that lick up, bend and shrink, now and then a spark, and coals that
// glow and dim. Each instance is one of them. The colours go up in steps, like brush strokes, and they shine by
// themselves, day and night.
render_mode unshaded, shadows_disabled, cull_back;

const float FLAMES = 9.0;
const float SPARKS = 3.0;
const float COALS = 24.0;

uniform vec3 heart : source_color;
uniform vec3 middle : source_color;
uniform vec3 edge : source_color;
// 1 for a fire that burns, 0 when only the coals are left.
instance uniform float strong = 1.0;
instance uniform float start = 0.0;

varying float up;
varying float hot;

void vertex() {
	float n = float(INSTANCE_ID);
	float own = fract(n * 0.618 + start);
	// 0 at the foot of the flame and 1 at its tip.
	up = clamp(VERTEX.y + 0.5, 0.0, 1.0);
	if (n < FLAMES) {
		float inner = n < 3.0 ? 1.0 : 0.0;
		float lick = 0.5 + 0.5 * sin(TIME * (5.0 + 2.6 * own) + own * TAU);
		float tall = mix(0.20 + 0.14 * own, 0.50, inner) * mix(0.70, 1.12, lick) * strong;
		float wide = mix(0.125, 0.17, inner) * mix(1.08, 0.92, lick) * sqrt(strong);
		float belly = sin(pow(up, 0.62) * 3.14159) * 0.55 + (1.0 - up) * 0.45;
		float around = n * 2.4;
		float far = inner > 0.5 ? 0.060 : 0.185;
		vec3 foot = vec3(cos(around), 0.0, sin(around)) * far * sqrt(strong);
		vec2 bend = vec2(sin(TIME * 3.7 + n * 1.9 - up * 2.4), cos(TIME * 3.1 + n * 2.7 - up * 2.0));
		// The outer ones lean to the middle.
		vec2 lean = bend * 0.055 * up * up - foot.xz * 0.40 * up;
		VERTEX = vec3(VERTEX.x * wide * belly * 2.0, up * tall, VERTEX.z * wide * belly * 2.0);
		VERTEX += foot + vec3(lean.x, 0.0, lean.y);
		hot = inner;
	} else if (n < FLAMES + SPARKS) {
		float age = fract(TIME * (0.42 + 0.2 * own) + own);
		vec3 way = vec3(sin(n * 5.1 + age * 5.0) * 0.12, 0.25 + age * 0.85, cos(n * 3.3 + age * 4.0) * 0.12);
		VERTEX = VERTEX * 0.026 * (1.0 - age) * strong + way;
		up = 0.45;
		hot = 0.5;
	} else {
		float i = n - FLAMES - SPARKS;
		float far = 0.31 * sqrt((i + 0.4) / COALS);
		vec3 lump = vec3(1.0, 0.75, 0.85) * mix(0.060, 0.100, own);
		VERTEX = VERTEX.zyx * lump + vec3(cos(i * 2.4) * far, 0.015 * own - 0.03, sin(i * 2.4) * far);
		up = 0.62 + 0.24 * sin(TIME * (0.7 + 0.5 * own) + i * 1.7);
		hot = 0.0;
	}
}

void fragment() {
	float in_front = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float cool = up * 0.90 + (1.0 - in_front) * 0.62 - hot * 0.06;
	vec3 color = mix(heart, middle, smoothstep(0.42, 0.48, cool));
	color = mix(color, edge, smoothstep(0.80, 0.86, cool));
	ALBEDO = color * 1.08;
}
