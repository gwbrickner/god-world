shader_type spatial;
// A soft dark oval on the ground: a footprint, or the shade under something that stands there.
render_mode unshaded, blend_mul, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 dark = vec3(0.70, 0.66, 0.70);
uniform float soft = 0.35;

void fragment() {
	float inside = 1.0 - smoothstep(1.0 - soft, 1.0, length(UV - 0.5) * 2.0);
	ALBEDO = mix(vec3(1.0), dark, inside);
}
