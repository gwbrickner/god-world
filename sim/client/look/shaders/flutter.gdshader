shader_type spatial;
// Butterflies by day, and fireflies on summer nights. Each instance stays around its own spot:
// it wanders there in slow loops, and now and then a butterfly sits down. INSTANCE_CUSTOM is a
// number of its own, how much of it there is right now, and which colour it has.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

global uniform vec4 day_light : source_color;

uniform vec3 color_a : source_color;
uniform vec3 color_b : source_color;
// 1 for a light that comes and goes, 0 for a pair of wings.
uniform float glows = 0.0;

varying float there;
varying flat float colored;

void vertex() {
	float own = INSTANCE_CUSTOM.x;
	there = INSTANCE_CUSTOM.y;
	colored = INSTANCE_CUSTOM.z;
	float t = TIME * mix(0.55, 0.25, glows) + own * 90.0;
	float sits = (1.0 - glows) * smoothstep(0.55, 0.8, sin(t * 0.37 + own * 5.0));
	vec3 way = vec3(sin(t) + 0.5 * sin(t * 2.3 + 1.0), 0.0, cos(t * 0.8) + 0.5 * sin(t * 1.9));
	way.y = 0.35 + 0.30 * sin(t * 1.7 + own * 9.0) + 0.05 * sin(t * 9.0) * (1.0 - glows);
	vec3 at = mix(way * vec3(1.1, 1.0, 1.1), vec3(0.0, 0.17, 0.0), sits);
	if (glows > 0.5) {
		// A light always looks at the camera, and shines for a moment every few seconds.
		float shines = smoothstep(0.0, 0.8, sin(TIME * 0.9 + own * 70.0));
		there *= shines;
		vec4 middle = MODELVIEW_MATRIX * vec4(at + vec3(0.0, 0.25, 0.0), 1.0);
		POSITION = PROJECTION_MATRIX * (middle + vec4(VERTEX.xz * 1.7, 0.0, 0.0));
	} else {
		float beat = mix(sin(TIME * 17.0 + own * 30.0) * 0.9 + 0.35, 1.05 + 0.25 * sin(TIME * 1.6 + own * 8.0), sits);
		vec3 wing = vec3(VERTEX.x * cos(beat), abs(VERTEX.x) * sin(beat), VERTEX.z);
		float a = t * 0.9 + own * 6.0;
		wing.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * wing.xz;
		VERTEX = at + wing * there * 1.25;
		// A shader that sets this for some has to set it for all.
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	vec3 color = mix(color_a, color_b, step(0.5, colored));
	if (glows > 0.5) {
		float off = length(UV - 0.5) * 2.0;
		ALBEDO = color * 1.3;
		ALPHA = clamp(0.40 * pow(max(1.0 - off, 0.0), 1.8) + smoothstep(0.24, 0.10, off), 0.0, 1.0) * there;
	} else {
		// Dark at the tips.
		ALBEDO = mix(color, color * 0.35, max(smoothstep(0.70, 0.95, UV.x), step(UV.x, 0.09))) * day_light.rgb;
		ALPHA = step(0.02, there);
	}
}
