shader_type spatial;
// One palette colour with a gentle hand-painted shift across it, and a little
// darker toward the foot of the shape.
render_mode diffuse_lambert_wrap, specular_disabled;

#include "noise.gdshaderinc"

uniform vec3 base_color : source_color;
uniform vec3 foot_color : source_color;
// Height of the shape's foot and top, in its own space.
uniform float foot_y = 0.0;
uniform float top_y = 1.0;
uniform float foot_strength = 0.35;
uniform float paint_scale = 1.1;
uniform float paint_strength = 0.10;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float paint = patches(local * paint_scale + origin * 0.37) - 0.5;
	float height = clamp((local.y - foot_y) / max(top_y - foot_y, 0.001), 0.0, 1.0);
	vec3 color = mix(foot_color, base_color, mix(1.0, smoothstep(0.0, 1.0, height), foot_strength));
	ALBEDO = color * (1.0 + paint * 2.0 * paint_strength);
	ROUGHNESS = 0.45;
	SPECULAR = 0.0;
}
