shader_type spatial;
// One palette colour, painted: brush strokes, a darker foot, and bevels worn a
// little lighter. A mesh marks its bevels in the vertex colour: red is 1 on flat
// parts and 0 in the middle of a bevel. Where blue is 0, green is the part's own
// tone, so no two stones or planks are quite the same.
render_mode specular_disabled;

#include "paint.gdshaderinc"

uniform vec3 base_color : source_color;
uniform vec3 foot_color : source_color;
// Height of the shape's foot and top, in its own space.
uniform float foot_y = 0.0;
uniform float top_y = 1.0;
uniform float foot_strength = 0.35;
// Strokes per metre along each of the shape's own axes.
uniform vec3 stroke_scale = vec3(3.2, 1.1, 3.2);
uniform float stroke_strength = 0.12;
uniform float wear_strength = 0.13;

varying vec3 local;
varying flat vec3 origin;
varying float stroke;

void vertex() {
	local = VERTEX;
	origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}

void fragment() {
	// In the shape's own space, so the paint moves with whatever it's on.
	stroke = strokes(local + origin * 0.37, stroke_scale, -VERTEX.z);
	float height = clamp((local.y - foot_y) / max(top_y - foot_y, 0.001), 0.0, 1.0);
	float foot = foot_strength * (1.0 - smoothstep(0.0, 1.0, height + (stroke - 0.5) * 0.35));
	vec3 color = brushed(mix(base_color, foot_color, foot), stroke, stroke_strength);
	color *= mix(mix(0.80, 1.14, COLOR.g), 1.0, COLOR.b);
	// Dabs along the bevel, not a line: a full line looks like a glossy highlight.
	float dab = smoothstep(0.48, 0.66, noise3(local * 2.6 + origin + 21.0));
	color *= 1.0 + (1.0 - COLOR.r) * dab * wear_strength;
	ALBEDO = color;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
