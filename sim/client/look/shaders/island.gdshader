shader_type spatial;
// The ground of the island: a meadow with patches, paths where people really walk, shade beside
// walls, and rain and snow on it.
render_mode specular_disabled;

#include "meadow.gdshaderinc"

varying vec3 world;
varying float stroke;

void vertex() {
	world = VERTEX;
}

// Drops landing: small rings that open and fade, a new place every time.
float ripples(vec2 p) {
	float all = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 cell = floor(p * 3.2 + float(i) * 0.5);
		float t = TIME * 1.5 + hash31(vec3(cell, float(i))) * 7.0;
		vec2 middle = vec2(hash31(vec3(cell, floor(t))), hash31(vec3(cell, floor(t) + 9.0))) * 0.6 + 0.2;
		float d = length(fract(p * 3.2 + float(i) * 0.5) - middle);
		float ring = fract(t) * 0.2;
		all += (1.0 - smoothstep(0.0, 0.035, abs(d - ring))) * (1.0 - fract(t));
	}
	return all;
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	stroke = strokes(vec3(at.x, 0.0, at.y), vec3(1.9, 1.0, 1.5), away);
	vec2 marks = marks_at(at);
	vec3 color = brushed(meadow_color(at, world.y, stroke, marks.g), stroke, 0.10);
	// Single blades of light and dark, only close by.
	float blades = noise3(vec3(at.x * 17.0, 1.0, at.y * 11.0)) - 0.5;
	color *= 1.0 + blades * 0.22 * (1.0 - smoothstep(7.0, 24.0, away)) * (1.0 - snow_cover);

	// Trodden bare, with grass coming through at the edges and small stones along them.
	float wobble = patches(vec3(at.x, 0.0, at.y) * 1.7 + 11.0) - 0.5;
	float trail = marks.r * (1.0 + wobble * 0.9) + (stroke - 0.5) * 0.10 * step(0.02, marks.r);
	float on_path = smoothstep(0.50, 0.57, trail);
	color = mix(color, path_color, 0.32 * smoothstep(0.26, 0.46, trail));
	vec3 trodden = mix(path_color, path_color * vec3(0.62, 0.58, 0.56), wet);
	trodden = mix(trodden, snow_color.rgb, snow_cover * (0.35 + 0.5 * smoothstep(0.35, 0.65, wobble + 0.5)));
	color = mix(color, brushed(trodden, stroke, 0.09), on_path);
	color *= 1.0 - 0.14 * wet;
	color += ripples(at) * wet * (1.0 - smoothstep(8.0, 26.0, away)) * 0.16;
	color *= mix(vec3(1.0), vec3(0.42, 0.53, 0.64), pow(marks.g, 1.4));

	ALBEDO = weathered(color, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
