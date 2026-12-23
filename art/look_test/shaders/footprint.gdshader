shader_type spatial;
// Prints of feet in snow, mud and sand. They darken what they lie on, so they fit every ground
// at every hour, and they fill up again. INSTANCE_CUSTOM is when it was made, how deep it is,
// and 1 for snow.
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;

#include "noise.gdshaderinc"
#include "traces.gdshaderinc"
#include "land.gdshaderinc"

// How much rain stands on the ground, as for the ground itself: in water there are no prints.
uniform float puddles = 0.0;
// The clock that the times above go by.
uniform float now = 0.0;
// How long a print lasts.
uniform float lasts = 90.0;

// How far above the ground a print lies: LIFTS in footprints.gd.
const float LIFTS = 0.012;

varying float strength;
varying float snowy;
varying vec2 world_at;

void vertex() {
	float age = (now - INSTANCE_CUSTOM.x) / lasts;
	strength = INSTANCE_CUSTOM.y * (1.0 - smoothstep(0.45, 1.0, age)) * step(0.0, age);
	snowy = INSTANCE_CUSTOM.z;
	VERTEX *= step(0.01, strength);
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	if (land_size.x > 0.0) {  // the ground may have moved since then
		vec2 middle = MODEL_MATRIX[3].xz;
		float moved = land_at(middle) + LIFTS - MODEL_MATRIX[3].y;
		VERTEX += transpose(mat3(MODEL_MATRIX)) * vec3(0.0, moved, 0.0) / dot(MODEL_MATRIX[1].xyz, MODEL_MATRIX[1].xyz);
	}
}

// Below 0 inside: a sole and a heel.
float shoe(vec2 p) {
	float sole = length((p - vec2(0.0, 0.20)) / vec2(0.62, 0.62)) - 1.0;
	float heel = length((p + vec2(0.0, 0.55)) / vec2(0.46, 0.36)) - 1.0;
	return min(sole, heel);
}

void fragment() {
	vec2 at = (UV - 0.5) * 2.0 * vec2(1.0, -1.0);
	float inside = 1.0 - smoothstep(-0.16, 0.06, shoe(at));
	// Snow and mud are pushed up on the far side.
	float rim = (1.0 - smoothstep(-0.02, 0.22, shoe(at - vec2(0.10, 0.08)))) * (1.0 - inside);
	inside *= 1.0 - in_puddle(world_at, puddles, 1.0, 1.0) * (1.0 - snowy);
	rim *= 1.0 - in_puddle(world_at, puddles, 1.0, 1.0) * (1.0 - snowy);
	vec3 dark = mix(vec3(0.60, 0.55, 0.52), vec3(0.66, 0.76, 0.90), snowy);
	vec3 color = mix(vec3(1.0), dark, inside * strength);
	ALBEDO = color * (1.0 + 0.10 * rim * strength * (1.0 - smoothstep(0.9, 1.0, max(abs(at.x), abs(at.y)))));
}
