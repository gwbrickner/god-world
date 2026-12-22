shader_type spatial;
// Fireflies: small warm lights that drift about their own place and glow up now and then, each
// in its own time. Each instance is one, a square that looks at the camera.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

uniform vec3 glow_color : source_color;
instance uniform float here = 1.0;

varying float strength;

float own(float n, float salt) {
	return fract(sin(n * 12.9898 + salt * 78.233) * 43758.5453);
}

void vertex() {
	float n = float(INSTANCE_ID);
	float t = TIME * (0.8 + 0.4 * own(n, 1.0)) + own(n, 2.0) * 200.0;
	vec3 at = vec3(0.9 * sin(t * 0.21) + 0.35 * sin(t * 0.53), 0.55 + 0.30 * sin(t * 0.37) + 0.12 * sin(t * 0.9), 0.9 * cos(t * 0.19) + 0.35 * cos(t * 0.47));
	// Slowly up and slowly down again, and dark in between.
	strength = smoothstep(0.0, 0.8, sin(t * 0.85)) * here;
	vec4 middle = MODELVIEW_MATRIX * vec4(at, 1.0);
	// Far away it stays as big as a pixel or two, and doesn't flicker.
	float size = max(0.15, -middle.z * 0.0060) * step(0.001, strength);
	POSITION = PROJECTION_MATRIX * (middle + vec4(VERTEX.xy * size, 0.0, 0.0));
}

void fragment() {
	float off = length(UV - 0.5) * 2.0;
	float glow = 0.60 * pow(max(1.0 - off, 0.0), 2.2) + 1.1 * smoothstep(0.20, 0.08, off);
	ALBEDO = glow_color * glow * strength;
}
