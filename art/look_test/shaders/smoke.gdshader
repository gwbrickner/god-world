shader_type spatial;
// Smoke from one chimney: soft puffs that rise, grow, drift with the wind and thin out.
// Each instance is one puff, see-through toward its edge.
render_mode unshaded, depth_draw_never, shadows_disabled;

global uniform vec4 day_light : source_color;

#include "noise.gdshaderinc"
#include "wind.gdshaderinc"

const float PUFFS = 14.0;

uniform vec3 smoke_color : source_color;
instance uniform float start = 0.0;

varying float thickness;

void vertex() {
	float n = float(INSTANCE_ID);
	float age = fract(TIME * 0.08 + n / PUFFS + start);
	vec3 drift = vec3(-age * age * (1.6 + 4.0 * wind), age * mix(3.2, 2.2, wind), -age * 0.6);
	// A gust pushes the plume down, and the end of it feels that a little later.
	float blows = gust(MODEL_MATRIX[3].xz + WIND_WAY * age * 3.0);
	drift.xz *= mix(1.0, mix(0.65, 1.45, blows), min(wind * 4.0, 1.0));
	drift.x += 0.10 * sin(age * 9.0 + n);
	VERTEX = VERTEX * (0.6 + age * 3.2 + 0.2 * sin(n * 2.4)) + drift;
	thickness = 0.66 * pow(1.0 - age, 1.3) * smoothstep(0.0, 0.05, age);
}

void fragment() {
	float middle = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = smoke_color * mix(0.90, 1.04, middle) * day_light.rgb;
	ALPHA = smoothstep(0.05, 0.95, middle) * thickness;
}
