shader_type spatial;
// The mirror in the puddles, as a second layer on the ground: whatever stands behind them, and
// the sky above, broken up by the rings of the drops. The ground draws the water itself.
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;

#include "meadow.gdshaderinc"
#include "traces.gdshaderinc"
#include "rings.gdshaderinc"

global uniform vec4 sky_light : source_color;

uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform float height_area = 0.0;
uniform float height_points = 2.0;
uniform float puddles = 0.0;
uniform sampler2D picture : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depths : hint_depth_texture, filter_nearest, repeat_disable;

// How far it looks for something to mirror, in ever longer steps.
const int STEPS = 26;
const float FIRST_STEP = 0.16;
const float LONGER = 1.17;

varying vec3 world;
varying float level_here;

float height_of(ivec2 point) {
	return texelFetch(height_map, clamp(point, ivec2(0), ivec2(int(height_points) - 1)), 0).r;
}

void vertex() {
	if (height_area > 0.0) {
		ivec2 point = ivec2(round((VERTEX.xz / height_area + 0.5) * (height_points - 1.0)));
		VERTEX.y = height_of(point);
		float left = height_of(point - ivec2(1, 0));
		float right = height_of(point + ivec2(1, 0));
		float before = height_of(point - ivec2(0, 1));
		float behind = height_of(point + ivec2(0, 1));
		NORMAL = normalize(vec3(left - right, 2.0 * height_area / (height_points - 1.0), before - behind));
	}
	level_here = NORMAL.y;
	world = VERTEX;
	VERTEX.y += 0.008;
}

float depth_at(vec2 uv, mat4 back) {
	vec4 spot = back * vec4(uv * 2.0 - 1.0, textureLod(depths, uv, 0.0).r, 1.0);
	return spot.z / spot.w;
}

void fragment() {
	vec2 at = world.xz;
	float low = puddle_low(at);
	float line = puddle_line(puddles * (1.0 - snow_cover), level_here, smoothstep(0.50, 0.57, marks_at(at).r));
	float water = smoothstep(line + 0.004, line + 0.030, low);
	if (puddles <= 0.0 || water <= 0.0) {
		discard;
	}
	float away = -VERTEX.z;
	vec3 drops = drop_rings(at, 0.25 + 0.75 * wet, 0.42, TIME) * step(0.01, wet) * (1.0 - smoothstep(20.0, 60.0, away));
	vec2 breath = vec2(noise3(vec3(at * 2.3, TIME * 0.35)), noise3(vec3(at * 2.3 + 40.0, TIME * 0.35))) - 0.5;
	vec3 up = normalize(vec3(drops.x * 0.20 + breath.x * 0.05, 1.0, drops.y * 0.20 + breath.y * 0.05));
	vec3 eye = normalize(world - INV_VIEW_MATRIX[3].xyz);
	vec3 way = reflect(eye, up);
	way.y = max(way.y, 0.03);
	way = normalize(way);
	// The sky is paler low down.
	vec3 mirrored = mix(sky_light.rgb * vec3(1.45, 1.15, 1.02), sky_light.rgb, smoothstep(0.0, 0.75, way.y));

	vec3 going = (VIEW_MATRIX * vec4(way, 0.0)).xyz;
	vec3 spot = VERTEX;
	float stride = FIRST_STEP;
	spot += going * stride * hash31(vec3(floor(FRAGCOORD.xy), 1.0));
	for (int i = 0; i < STEPS; i++) {
		spot += going * stride;
		vec4 seen = PROJECTION_MATRIX * vec4(spot, 1.0);
		vec2 uv = seen.xy / seen.w * 0.5 + 0.5;
		if (seen.w <= 0.0 || any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
			break;
		}
		float behind = depth_at(uv, INV_PROJECTION_MATRIX) - spot.z;
		if (behind > 0.0 && behind < stride * 1.6 + 0.25) {
			// Back to where it went in.
			vec3 near = spot - going * stride;
			vec3 beyond = spot;
			for (int j = 0; j < 4; j++) {
				vec3 half_way = (near + beyond) * 0.5;
				vec4 there = PROJECTION_MATRIX * vec4(half_way, 1.0);
				vec2 there_uv = there.xy / there.w * 0.5 + 0.5;
				if (depth_at(there_uv, INV_PROJECTION_MATRIX) > half_way.z) {
					beyond = half_way;
				} else {
					near = half_way;
				}
				uv = there_uv;
			}
			// It fades toward the edge of the picture, where there's nothing to mirror.
			vec2 edge = smoothstep(vec2(0.0), vec2(0.08), uv) * smoothstep(vec2(0.0), vec2(0.08), 1.0 - uv);
			mirrored = mix(mirrored, textureLod(picture, uv, 0.0).rgb, edge.x * edge.y);
			break;
		}
		stride *= LONGER;
	}
	mirrored *= 1.0 + 0.55 * drops.z;
	float flat_look = pow(1.0 - clamp(-eye.y, 0.0, 1.0), 1.6);
	ALBEDO = mirrored;
	ALPHA = clamp(water * mix(0.42, 0.95, flat_look) + 0.25 * drops.z * water, 0.0, 1.0);
}
