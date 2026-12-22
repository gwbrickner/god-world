shader_type spatial;
// Rings that open slowly on the water around a post or a boat, and a wide one where a fish
// jumped. Each instance is one square that lies on the water. INSTANCE_CUSTOM is where in its
// time it begins, and how big what stands in the middle is, as a share of the square.
render_mode specular_disabled, depth_draw_never, shadows_disabled, cull_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"

uniform vec3 foam : source_color;
instance uniform float here = 1.0;

varying flat vec2 numbers;

void vertex() {
	numbers = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 at = (UV - 0.5) * 2.0;
	float far = length(at);
	float ragged = noise3(vec3(at * 2.2 + numbers.x * 30.0, TIME * 0.18)) - 0.5;
	float white = 0.0;
	for (int i = 0; i < 2; i++) {
		float age = fract(TIME * 0.17 + numbers.x + float(i) * 0.5);
		float ring = mix(numbers.y, 0.92, age);
		float thin = mix(0.055, 0.020, age);
		white += (1.0 - smoothstep(thin * 0.5, thin, abs(far - ring + ragged * 0.05))) * (1.0 - age) * smoothstep(0.0, 0.12, age);
	}
	// Foam that stays where the water touches it.
	white = max(white, (1.0 - smoothstep(0.02, 0.06, abs(far - numbers.y) + ragged * 0.05)) * 0.7);
	ALBEDO = weathered(foam, 1.0);
	ALPHA = clamp(white * smoothstep(0.28, 0.5, ragged + 0.72), 0.0, 1.0) * 0.8 * here;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
