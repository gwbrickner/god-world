// The painted feel every surface shares: brush strokes that shift the colour a
// little, and that break up the line between light and shade.
#include "noise.gdshaderinc"

// Uneven strokes, about 0 to 1, stretched by the scale. They fade out with
// distance, the finest first, so far things stay calm and nothing shimmers.
float strokes(vec3 p, vec3 scale, float away) {
	vec3 bent = p + (noise3(p * 1.3 + 4.0) - 0.5) * 0.45;
	float wide = noise3(bent * scale);
	float thin = noise3(bent * scale * 2.9 + 13.0);
	float near = mix(wide * 0.55 + thin * 0.45, wide, smoothstep(9.0, 24.0, away));
	return mix(near, 0.5, 0.85 * smoothstep(16.0, 55.0, away));
}

// A stroke lightens and warms the colour, or darkens and cools it.
vec3 brushed(vec3 color, float stroke, float strength) {
	float s = (stroke - 0.5) * 2.0 * strength;
	return color * (vec3(1.0) + s * vec3(1.05, 1.0, 0.72));
}

// How fast a side that turns away from the light gets dark. Mood sets it.
global uniform float light_form;

// Soft light that wraps a little round the form, with a brushed edge.
float painted_light(float facing, float shadow, float stroke) {
	float ragged = (stroke - 0.5) * 0.30;
	float form = smoothstep(-0.04, light_form, facing + ragged * (1.0 - abs(facing)));
	float cast = clamp(shadow + ragged * 4.0 * shadow * (1.0 - shadow), 0.0, 1.0);
	return form * cast;
}
