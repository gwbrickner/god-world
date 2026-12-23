shader_type spatial;
// Still brown water over low land (FloodWater). UV.x is how deep it is when it's highest, in
// metres. It looks at what's behind it, so there are rings around whatever stands in it.
render_mode specular_disabled, shadows_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "wind.gdshaderinc"

uniform sampler2D behind : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 shallow : source_color;
uniform vec3 deep : source_color;
uniform vec3 sky : source_color;
uniform vec3 foam : source_color;
// 1 when it's highest, and how far it goes down until 0.
uniform float risen = 1.0;
uniform float drop = 0.55;

varying vec3 world;
varying float stroke;

void vertex() {
	VERTEX.y -= (1.0 - risen) * drop;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	stroke = strokes(vec3(at.x * 0.5, 0.0, at.y), vec3(0.8, 1.0, 2.0), away);
	float ragged = noise3(vec3(at.x * 0.9, 3.0, at.y * 0.9)) - 0.5;
	float fine = noise3(vec3(at.x * 4.0, 7.0, at.y * 4.0)) - 0.5;
	float depth = UV.x - (1.0 - risen) * drop + ragged * 0.20 + fine * 0.045;
	if (depth < 0.0) {
		discard;
	}
	float calm = smoothstep(30.0, 110.0, away);

	vec3 color = mix(shallow, deep, smoothstep(0.02, 0.26, depth + (stroke - 0.5) * 0.06));
	// Slow clouds of mud in it.
	float mud = noise3(vec3(at.x * 0.35 + TIME * 0.012, TIME * 0.02, at.y * 0.35));
	color *= mix(0.93, 1.07, smoothstep(0.35, 0.65, mud));
	// It lies so still that the sky is in it, the flatter one looks the more. A gust breaks it up.
	vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	float flat_look = pow(1.0 - clamp(-look.y, 0.0, 1.0), 2.5);
	float ruffled = gust(at) * min(wind * 4.0, 1.0);
	float sheen = noise3(vec3(at.x * 0.24 + at.y * 0.10, TIME * 0.035, at.y * 0.62));
	float mirror = mix(0.45, 1.0, smoothstep(0.42, 0.58, sheen + fine * 0.05)) * (1.0 - 0.6 * ruffled);
	color = mix(color, sky, (0.26 + 0.60 * flat_look) * mirror * smoothstep(0.0, 0.10, depth));
	// Short flat strokes of light, a few at a time. Two turned layers, so they have no corners.
	vec2 turned = vec2(at.x * 0.94 + at.y * 0.34, at.y * 0.94 - at.x * 0.34);
	float chips = noise3(vec3(at.x * 0.8, TIME * 0.13 + 9.0, at.y * 4.2)) * 0.6 + noise3(vec3(turned.x * 1.2, TIME * 0.11 + 3.0, turned.y * 5.4)) * 0.4;
	// Close by they'd be blots, so there they're smaller.
	float small = noise3(vec3(at.x * 1.7, TIME * 0.15 + 5.0, at.y * 11.0)) * 0.55 + noise3(vec3(turned.x * 2.3, TIME * 0.13 + 1.0, turned.y * 13.0)) * 0.45;
	float glint = mix(smoothstep(0.67, 0.74, small) * 0.8, smoothstep(0.67, 0.73, chips), smoothstep(7.0, 18.0, away));
	color = mix(color, sky, glint * (0.30 + 0.3 * ruffled) * smoothstep(0.06, 0.16, depth) * (1.0 - calm));
	color = brushed(color, stroke, 0.04);

	// Slow rings around what stands in it: where something behind is only just below the surface
	// and the ground isn't.
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(behind, SCREEN_UV).r, 1.0);
	float below = world.y - (INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).y;
	float ring = (1.0 - smoothstep(0.010, 0.030, below)) * smoothstep(0.08, 0.12, depth) * (1.0 - smoothstep(12.0, 30.0, away));
	// A pale line where it ends, of straw and scum.
	float line = smoothstep(0.004, 0.014, depth) * (1.0 - smoothstep(0.020, 0.042, depth));
	line *= smoothstep(0.35, 0.6, noise3(vec3(at.x * 1.3, 11.0, at.y * 1.3)));
	color = mix(color, foam, max(ring * 0.35, line * 0.55 * (1.0 - calm)));

	ALBEDO = clouded(weathered(color, 1.0), at);
	ALPHA = mix(0.40, 0.94, smoothstep(0.0, 0.11, depth));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
