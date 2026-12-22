shader_type spatial;
// What stays on a field or a building site as long as it's blessed: a few small lights that come
// up here and there and sink away again. Quiet enough to forget about.
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

uniform vec3 mote_color : source_color;
instance uniform vec3 room = vec3(1.0);
instance uniform float here = 1.0;

varying float strength;

float own(float n, float salt) {
	return fract(sin(n * 12.9898 + salt * 78.233) * 43758.5453);
}

void vertex() {
	float n = float(INSTANCE_ID);
	float t = TIME * 0.11 + own(n, 1.0);
	float life = fract(t);
	// Every time in another place.
	float turn = floor(t);
	vec3 at = vec3(own(n + turn * 7.0, 2.0) - 0.5, 0.25 + 0.75 * own(n + turn * 5.0, 3.0), own(n + turn * 3.0, 4.0) - 0.5) * room;
	at.y += life * 0.35;
	at.x += 0.05 * sin(life * 6.0 + n);
	strength = pow(sin(life * PI), 2.0) * 0.85 * here;
	vec4 middle = MODELVIEW_MATRIX * vec4(at, 1.0);
	float size = max(0.085 + 0.045 * own(n, 5.0), -middle.z * 0.0045) * step(0.01, strength);
	POSITION = PROJECTION_MATRIX * (middle + vec4(VERTEX.xy * size, 0.0, 0.0));
}

void fragment() {
	float off = length(UV - 0.5) * 2.0;
	float glow = 0.40 * pow(max(1.0 - off, 0.0), 1.6) + smoothstep(0.40, 0.20, off);
	ALBEDO = mote_color;
	ALPHA = clamp(glow, 0.0, 1.0) * strength;
}
