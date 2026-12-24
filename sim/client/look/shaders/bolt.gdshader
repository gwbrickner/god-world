shader_type spatial;
// The bolt that he throws, and the violet light around it: the same shader for a thin tube and a
// wide one. It's brightest where the tube faces the camera, so neither has a hard edge.
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 heart : source_color = vec3(1.0);
uniform vec3 rim : source_color = vec3(1.0);
// 1 for the light around it, 0 for the bolt itself.
uniform float soft = 0.0;
// How far down it has come, and how much of it is left, from 0 to 1.
instance uniform float down = 1.0;
instance uniform float strong = 1.0;

varying vec3 out_of_it;
varying vec3 spot;

void vertex() {
	out_of_it = mat3(MODEL_MATRIX) * NORMAL;
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (UV.y > down + 0.001) {
		discard;
	}
	// Seen flat, or it would be faint for whoever looks down on it.
	vec2 to_eye = normalize(INV_VIEW_MATRIX[3].xz - spot.xz + vec2(0.0001));
	float facing = clamp(dot(normalize(out_of_it.xz), to_eye), 0.0, 1.0);
	// A little brighter than white, so that it glows like a lit window.
	ALBEDO = mix(rim, heart * mix(1.7, 1.0, soft), smoothstep(0.10, 0.75, facing));
	ALPHA = mix(smoothstep(0.0, 0.25, facing), 0.55 * facing * facing, soft) * strong;
}
