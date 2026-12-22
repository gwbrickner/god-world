shader_type spatial;
// Light that falls out of the sky onto something: one wide, soft beam that has no edge, with
// slow streaks in it. One upright square turns round its own middle line to face the camera.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

uniform vec3 light_color : source_color;
instance uniform float strong = 0.0;
instance uniform float start = 0.0;
// How far behind the middle it stands, in metres.
instance uniform float behind = 0.45;

varying float near;

void vertex() {
	vec3 middle = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_eye = INV_VIEW_MATRIX[3].xyz - middle;
	vec2 way = normalize(to_eye.xz + vec2(0.0001, 0.0));
	VERTEX = vec3(way.y * VERTEX.x, VERTEX.y, -way.x * VERTEX.x);
	// A little behind whoever stands in it, so that it doesn't wash them out.
	VERTEX.xz -= way * behind;
	// It's gone before one flies through it, and when one looks straight down on it.
	float flat_far = length(to_eye.xz);
	near = smoothstep(1.2, 4.0, flat_far) * smoothstep(0.15, 0.5, flat_far / max(length(to_eye), 0.01));
}

float own(float n) {
	return fract(sin(n * 127.1 + start * 31.7) * 43758.5453);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	// Past its edge by a hair, the power below would have no value, and that glows white.
	float up = clamp(1.0 - UV.y, 0.0, 1.0);
	// Wider at the foot, and nothing at the edge.
	float across = x / mix(1.0, 0.42, up);
	float soft = exp(-6.0 * across * across) * (1.0 - smoothstep(0.7, 1.0, abs(across)));
	float streaks = 0.0;
	for (int i = 0; i < 3; i++) {
		float n = float(i);
		float at = 0.55 * sin(TIME * (0.10 + 0.05 * n) + own(n) * 6.3);
		float wide = 0.24 + 0.16 * own(n + 4.0);
		streaks += exp(-pow((across - at) / wide, 2.0)) * (0.5 + 0.5 * sin(TIME * 0.4 + own(n + 8.0) * 6.3));
	}
	float along = smoothstep(0.0, 0.10, up) * pow(1.0 - up, 1.25);
	ALBEDO = light_color * soft * along * (0.70 + 0.16 * streaks) * strong * near;
}
