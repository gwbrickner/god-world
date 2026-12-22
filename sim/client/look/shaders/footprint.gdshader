shader_type spatial;
// The print of a foot, which only darkens what it lies on, so it fits snow, sand and mud in any
// light. INSTANCE_CUSTOM.x is when it was made, and it fades from then on.
render_mode blend_mul, unshaded, depth_draw_never, shadows_disabled, cull_disabled;

// The clock of the app, in seconds, and how long a print lasts.
uniform float now = 0.0;
uniform float lasts = 90.0;

varying float strength;

void vertex() {
	float age = (now - INSTANCE_CUSTOM.x) / lasts;
	strength = (1.0 - smoothstep(0.45, 1.0, age)) * step(0.0, age) * INSTANCE_CUSTOM.y;
	VERTEX *= step(0.01, strength);
}

void fragment() {
	// A round heel and a wider ball of the foot.
	vec2 p = (UV - 0.5) * vec2(1.0, 2.0);
	float foot = min(length((p - vec2(0.0, -0.38)) * vec2(1.0, 0.85)) - 0.34, length((p - vec2(0.0, 0.52)) * vec2(1.15, 1.0)) - 0.28);
	float inside = 1.0 - smoothstep(-0.06, 0.08, foot);
	ALBEDO = mix(vec3(1.0), vec3(0.48, 0.56, 0.72), inside * strength);
}
