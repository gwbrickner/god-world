shader_type spatial;
// A soft puff: see-through toward its edge, and thinner as it rises.
render_mode unshaded, depth_draw_never, shadows_disabled;

global uniform vec4 day_light : source_color;

uniform vec3 smoke_color : source_color;
instance uniform float thickness = 1.0;

void fragment() {
	float middle = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = smoke_color * mix(0.90, 1.04, middle) * day_light.rgb;
	ALPHA = smoothstep(0.05, 0.95, middle) * thickness;
}
