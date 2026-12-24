shader_type spatial;
// Where the axe went through a trunk: rings around a paler heart.
render_mode specular_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"

uniform vec3 wood : source_color;
uniform vec3 heart : source_color;

varying vec2 at;
varying float ring;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float far = length(at) + 0.012 * noise3(vec3(at * 14.0, 1.0));
	ring = smoothstep(0.35, 0.65, abs(fract(far * 26.0) - 0.5) * 2.0);
	vec3 color = mix(heart, wood, smoothstep(0.05, 0.22, far));
	ALBEDO = weathered(color * mix(0.86, 1.0, ring), 1.0);
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, ring) * LIGHT_COLOR / PI;
}
