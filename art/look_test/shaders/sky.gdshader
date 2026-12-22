shader_type sky;
// What you see is a soft wash of the season's sky colour. What lights the scene
// is cooler from above and warmer from the ground, so shade never goes grey.

#include "noise.gdshaderinc"

uniform vec3 sky_color : source_color;
uniform vec3 glow_color : source_color;
uniform vec3 cloud_color : source_color;
uniform vec3 shade_from_above : source_color;
uniform vec3 shade_from_below : source_color;
uniform vec3 sun_direction = vec3(0.0, 1.0, 0.0);

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = mix(shade_from_below, shade_from_above, smoothstep(-0.5, 0.6, EYEDIR.y));
	} else {
		float up = clamp(EYEDIR.y, 0.0, 1.0);
		vec3 deep = sky_color * vec3(0.62, 0.82, 0.95);
		vec3 color = mix(sky_color, deep, smoothstep(0.0, 0.75, up));
		float toward_sun = max(dot(EYEDIR, sun_direction), 0.0);
		color = mix(color, glow_color, 0.55 * pow(toward_sun, 5.0));
		// Long, calm banks of cloud with a round top and a soft underside.
		vec3 at = vec3(EYEDIR.x, EYEDIR.y * 2.6, EYEDIR.z) * 3.2;
		float puff = noise3(at + 5.0) * 0.70 + noise3(at * 2.7 + 9.0) * 0.23
				+ noise3(at * 6.0 + 2.0) * 0.07;
		float cover = smoothstep(0.57, 0.70, puff) * smoothstep(0.02, 0.12, up)
				* (1.0 - smoothstep(0.45, 0.8, up));
		color = mix(color, mix(color, cloud_color, 0.7), cover);
		COLOR = color;
	}
}
