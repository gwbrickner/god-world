shader_type spatial;
// The small dark cloud that gathers over the spot where he strikes. The bolt lights it from below.
render_mode unshaded, depth_draw_never, shadows_disabled;

global uniform vec4 day_light : source_color;

uniform vec3 dark : source_color;
uniform vec3 lit : source_color;
// Each from 0 to 1: how far it has come together, how far it's gone again, and the bolt's light.
instance uniform float gathered = 1.0;
instance uniform float gone = 0.0;
instance uniform float flash = 0.0;

varying float thickness;
varying float low;

float own(float n, float salt) {
	return fract(sin(n * 12.9898 + salt * 78.233) * 43758.5453);
}

void vertex() {
	float n = float(INSTANCE_ID);
	float way = n * 2.39996;
	float far = 5.4 * sqrt((n + 0.5) / 12.0);
	// They come from farther out and end close together.
	far *= mix(2.0, 1.0, gathered) * mix(1.0, 1.35, gone);
	vec3 at = vec3(cos(way) * far, (own(n, 1.0) - 0.35) * 1.8, sin(way) * far);
	float size = mix(3.4, 5.6, own(n, 2.0)) * (1.0 - 0.05 * far) * mix(0.55, 1.0, gathered);
	low = clamp(0.5 - VERTEX.y, 0.0, 1.0);
	VERTEX = VERTEX * vec3(size, size * 0.62, size) + at;
	vec3 middle = (MODELVIEW_MATRIX * vec4(at, 1.0)).xyz;
	// It thins out before the camera is inside of it.
	thickness = 0.80 * gathered * (1.0 - gone) * smoothstep(5.0, 13.0, length(middle));
}

void fragment() {
	float middle = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 color = dark * mix(0.45, 1.0, clamp(dot(day_light.rgb, vec3(0.33)), 0.0, 1.0));
	ALBEDO = mix(color, lit, flash * mix(0.25, 0.85, low));
	ALPHA = smoothstep(0.05, 0.85, middle) * thickness;
}
