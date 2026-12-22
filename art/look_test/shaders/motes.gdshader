shader_type spatial;
// Small soft lights that rise out of whatever is blessed, or puffs of dust that a landing gift
// blows away from itself. Each instance is one of them, a square that looks at the camera.
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

global uniform vec4 day_light : source_color;
global uniform float snow_cover;
global uniform vec4 snow_color : source_color;
global uniform float wet;

uniform vec3 mote_color : source_color;
// How much of the daylight falls on them: 0 for lights, 1 for dust.
uniform float dusty = 0.0;
// How wide, high and deep the thing is that they rise from.
instance uniform vec3 room = vec3(1.0);
// From 0, when it begins, to 1, when it's over.
instance uniform float age = 0.0;
instance uniform float start = 0.0;

varying float strength;

float own(float n, float salt) {
	return fract(sin(n * 12.9898 + salt * 78.233 + start * 37.0) * 43758.5453);
}

void vertex() {
	float n = float(INSTANCE_ID);
	vec3 at;
	float size;
	if (dusty > 0.5) {
		float way = n * 2.39996 + start * 6.0;
		float far = 1.0 - pow(1.0 - age, 3.0);
		float reach = room.x * (0.5 + far * (0.55 + 0.5 * own(n, 1.0)));
		size = room.x * (0.13 + 0.17 * far) * (0.7 + 0.6 * own(n, 3.0));
		// Its foot stays above the ground, or that would cut it off.
		at = vec3(cos(way) * reach, size * 0.9 + far * 0.10 * own(n, 2.0), sin(way) * reach);
		// Wet ground hardly gives any.
		strength = 0.55 * (1.0 - 0.75 * wet) * (1.0 - age) * smoothstep(0.0, 0.06, age);
	} else {
		float life = clamp((age - own(n, 4.0) * 0.5) / 0.5, 0.0, 1.0);
		// All over a field, but round a person or a house, which would hide them.
		float way = own(n, 1.0) * TAU;
		vec3 around = vec3(cos(way), 0.0, sin(way)) * (0.62 + 0.16 * own(n, 2.0));
		vec3 inside = vec3(own(n, 1.0) - 0.5, 0.0, own(n, 2.0) - 0.5);
		bool tall = room.y > 1.0;
		at = (tall ? around : inside) * room;
		at.y = room.y * (tall ? 0.6 * own(n, 5.0) : 0.7) + life * (0.4 + room.y * 0.5);
		at.x += 0.06 * sin(life * 7.0 + n);
		at.z += 0.06 * cos(life * 6.0 + n * 1.7);
		size = (0.050 + 0.045 * own(n, 3.0)) * (0.8 + 0.30 * max(room.y - 1.0, 0.0));
		strength = sin(life * PI) * 0.95;
	}
	vec4 middle = MODELVIEW_MATRIX * vec4(at, 1.0);
	// Lights can still be seen from the other end of the village.
	size = max(size, -middle.z * 0.0042 * (1.0 - dusty) * step(0.02, strength));
	POSITION = PROJECTION_MATRIX * (middle + vec4(VERTEX.xy * size, 0.0, 0.0));
}

void fragment() {
	float off = length(UV - 0.5) * 2.0;
	// A light has a small bright heart in a wide soft glow.
	float glow = dusty > 0.5 ? smoothstep(1.0, 0.2, off) : 0.45 * pow(max(1.0 - off, 0.0), 1.6) + smoothstep(0.45, 0.25, off);
	// In winter it's snow that flies up.
	vec3 dust = mix(mote_color, snow_color.rgb, snow_cover) * day_light.rgb;
	ALBEDO = mix(mote_color, dust, dusty);
	ALPHA = clamp(glow, 0.0, 1.0) * strength;
}
