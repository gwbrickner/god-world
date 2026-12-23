shader_type spatial;
// The light of small lanterns on dark water: a soft glow around each, and under it a warm streak
// on the water that leads to whoever looks. Never smaller than a point on the screen, so they
// can be seen as far as the horizon. Each instance stands where a lantern is.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

#include "noise.gdshaderinc"

uniform vec3 glow_color : source_color;
// How high the water is.
uniform float level = 0.0;

varying float strength;
varying flat float own;
varying flat float is_streak;

void vertex() {
	strength = INSTANCE_CUSTOM.x;
	own = INSTANCE_CUSTOM.y;
	is_streak = UV2.x;
	vec3 lamp = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - lamp;
	float away = length(to_eye);
	vec4 spot;
	if (is_streak < 0.5) {
		float size = max(0.40, away * 0.014);
		spot = VIEW_MATRIX * vec4(lamp, 1.0) + vec4(VERTEX.xy * size, 0.0, 0.0);
	} else {
		// The flatter one looks at the water, the longer it is.
		vec2 way = normalize(to_eye.xz + 0.0001);
		float longest = mix(0.5, 3.2, 1.0 - clamp(to_eye.y / away * 1.6, 0.0, 1.0)) + away * 0.03;
		float wide = max(0.13, away * 0.0028);
		vec2 at = lamp.xz + way * ((VERTEX.y + 0.92) * 0.5 * longest) + vec2(-way.y, way.x) * VERTEX.x * wide;
		spot = VIEW_MATRIX * vec4(at.x, level + 0.012, at.y, 1.0);
	}
	POSITION = PROJECTION_MATRIX * spot;
	if (strength < 0.004) {
		POSITION = vec4(0.0, 0.0, -9.0, 1.0);
	}
}

void fragment() {
	// At the edges the UV can go past its ends a little.
	vec2 uv = clamp(UV, 0.0, 1.0);
	vec2 at = uv * 2.0 - 1.0;
	float light;
	if (is_streak < 0.5) {
		float off = length(at);
		light = 0.30 * pow(max(1.0 - off, 0.0), 2.0) + 0.55 * smoothstep(0.22, 0.0, off);
	} else {
		// Small waves cut it into strokes, more of them the nearer it comes.
		float along = 1.0 - uv.y;
		float bent = at.x + 0.30 * along * sin(along * 17.0 - TIME * 1.3 + own * 40.0);
		float strokes_here = noise3(vec3(along * 11.0 - TIME * 0.5, own * 60.0, TIME * 0.35));
		light = smoothstep(1.0, 0.15, abs(bent)) * pow(1.0 - along, 1.3) * smoothstep(0.0, 0.06, along);
		light *= mix(1.0, smoothstep(0.34, 0.62, strokes_here), smoothstep(0.05, 0.35, along)) * 0.55;
	}
	ALBEDO = glow_color * light * strength;
}
