shader_type spatial;
// What rises around somebody who gets well: small lights in two slow turns from their feet to over
// their head, and a few petals between them. Each instance is one, a square that faces the camera.
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

global uniform vec4 day_light : source_color;

uniform vec3 mote_color : source_color;
uniform vec3 petal_color : source_color;
// How many there are, and how many of them are petals.
uniform float count = 26.0;
uniform float petals = 8.0;
// How high somebody is, and how far around them it goes.
instance uniform vec2 room = vec2(1.1, 0.42);
// From 0 to 1, when it's over.
instance uniform float age = 0.0;

varying float strength;
varying float petal;

float own(float n, float salt) {
	return fract(sin(n * 12.9898 + salt * 78.233) * 43758.5453);
}

void vertex() {
	float n = float(INSTANCE_ID);
	petal = step(mod(n, count / petals), 0.99);
	float life = clamp((age - (n + own(n, 1.0)) / count * 0.5) / 0.5, 0.0, 1.0);
	float way = n * 2.39996 + life * TAU * (0.9 + 0.3 * own(n, 3.0));
	float far = room.y * (1.0 + 0.35 * own(n, 4.0)) * mix(1.15, 0.75, life);
	vec3 at = vec3(cos(way) * far, room.x * (0.05 + 1.30 * life), sin(way) * far);
	strength = smoothstep(0.0, 0.18, life) * (1.0 - smoothstep(0.62, 1.0, life));
	float size = mix(0.060 + 0.050 * own(n, 5.0), 0.050, petal);
	vec2 corner = VERTEX.xy;
	if (petal > 0.5) {
		// It turns over as it goes.
		float spin = life * 9.0 + n;
		corner = vec2(corner.x * cos(spin) - corner.y * sin(spin), corner.x * sin(spin) + corner.y * cos(spin));
		corner.y *= 0.45 + 0.55 * abs(sin(life * 7.0 + n * 1.7));
	}
	vec4 middle = MODELVIEW_MATRIX * vec4(at, 1.0);
	POSITION = PROJECTION_MATRIX * (middle + vec4(corner * size, 0.0, 0.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float off = length(p);
	if (petal > 0.5) {
		// Round at one end and pointed at the other.
		float inside = 1.0 - smoothstep(0.88, 1.0, length(vec2(p.x * (1.5 + 0.5 * p.y), p.y)));
		ALBEDO = petal_color * mix(vec3(0.75), day_light.rgb, 0.6);
		ALPHA = inside * strength;
	} else {
		float glow = 0.45 * pow(max(1.0 - off, 0.0), 1.6) + smoothstep(0.42, 0.22, off);
		ALBEDO = mote_color;
		ALPHA = clamp(glow, 0.0, 1.0) * strength;
	}
}
