shader_type spatial;
// The stars of those who died, and the thin lines between them. Everything is as far away as the
// sky itself, so hills and roofs are in front of it. In INSTANCE_CUSTOM: how bright, when it
// twinkles, and whether it's a line.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;

#include "clouds.gdshaderinc"

uniform vec3 star_color : source_color;
// How much of the night sky there is to see: 0 by day or under clouds.
uniform float night = 0.0;

varying float strong;
varying float line;

void vertex() {
	vec3 way = normalize((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec4 at = VIEW_MATRIX * vec4(CAMERA_POSITION_WORLD + way * 100.0, 1.0);
	POSITION = PROJECTION_MATRIX * at;
	// Just in front of the farthest there is.
	POSITION.z = POSITION.w * 0.0000001;
	line = INSTANCE_CUSTOM.b;
	float twinkle = 0.86 + 0.14 * sin(TIME * (0.7 + INSTANCE_CUSTOM.g) + INSTANCE_CUSTOM.g * 40.0);
	strong = INSTANCE_CUSTOM.r * mix(twinkle, 1.0, line) * night * smoothstep(0.02, 0.12, way.y);
	// A star is behind a cloud or it isn't. A line goes in at one end.
	vec3 middle = normalize((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	strong *= past_clouds(line > 0.5 ? way : middle);
}

void fragment() {
	float off = length(UV - 0.5) * 2.0;
	float core = smoothstep(0.25, 0.13, off);
	float glow = 0.42 * pow(max(1.0 - off, 0.0), 2.4);
	// Four short points, as on a compass.
	vec2 arm = abs(UV - 0.5) * 2.0;
	float points = 0.55 * max(1.0 - arm.x * 14.0, 0.0) * max(1.0 - arm.y * 1.5, 0.0);
	points += 0.55 * max(1.0 - arm.y * 14.0, 0.0) * max(1.0 - arm.x * 1.5, 0.0);
	float star = core + glow + points * smoothstep(0.7, 1.4, strong);
	float across = 1.0 - smoothstep(0.35, 1.0, abs(UV.y - 0.5) * 2.0);
	ALBEDO = mix(star_color, vec3(1.0), core * 0.6 * (1.0 - line));
	ALPHA = clamp(mix(star, across, line) * strong, 0.0, 1.0);
}
