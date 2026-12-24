shader_type spatial;
// Sparks and clods of earth that fly from the spot that a bolt has hit, and fall. Each instance is
// one. It stretches along its way as long as it's fast.
render_mode unshaded, shadows_disabled, cull_disabled;

global uniform vec4 day_light : source_color;

uniform vec3 hot : source_color;
uniform vec3 cooling : source_color;
uniform vec3 earth : source_color;
// Seconds since it hit.
instance uniform float age = 0.0;

const float FALLS = 9.8;

varying flat vec3 own_color;

float own(float n, float salt) {
	return fract(sin(n * 12.9898 + salt * 78.233) * 43758.5453);
}

void vertex() {
	float n = float(INSTANCE_ID);
	// Every fourth is a clod.
	float clod = step(mod(n, 4.0), 0.5);
	float way = n * 2.39996 + own(n, 1.0);
	float up = mix(4.2, 8.2, own(n, 2.0)) * mix(1.0, 0.72, clod);
	float out_fast = mix(1.0, 4.4, own(n, 3.0)) * mix(1.0, 0.7, clod);
	// It's over when it's back on the ground.
	float lands = 2.0 * up / FALLS;
	float t = min(age, lands);
	vec3 at = vec3(cos(way) * out_fast * t, up * t - 0.5 * FALLS * t * t + 0.04, sin(way) * out_fast * t);
	vec3 speed = vec3(cos(way) * out_fast, up - FALLS * t, sin(way) * out_fast);
	vec3 along = normalize(speed);
	vec3 aside = normalize(cross(along, vec3(0.31, 0.2, 0.93)));
	vec3 across = cross(aside, along);
	float left = 1.0 - smoothstep(lands * mix(0.55, 0.92, clod), lands, age);
	float thick = mix(0.050, 0.075, own(n, 4.0)) * mix(1.0, 1.7, clod) * left;
	float stretched = thick * mix(1.0 + 0.55 * length(speed), 1.0, clod);
	VERTEX = at + aside * VERTEX.x * thick + along * VERTEX.y * stretched + across * VERTEX.z * thick;
	vec3 glows = mix(hot * 1.5, cooling, smoothstep(0.1, 0.8, age / lands));
	own_color = mix(glows, earth * day_light.rgb, clod);
}

void fragment() {
	ALBEDO = own_color;
}
