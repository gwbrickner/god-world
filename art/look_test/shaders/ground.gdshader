shader_type spatial;
// Grass that turns into near hills and then far hills with distance, and a
// trodden path with a soft, uneven edge.
render_mode diffuse_lambert_wrap, specular_disabled;

#include "noise.gdshaderinc"

const int PATH_POINTS = 24;

uniform vec3 grass : source_color;
uniform vec3 near_hills : source_color;
uniform vec3 far_hills : source_color;
uniform vec3 path_color : source_color;
uniform vec2 path_points[PATH_POINTS];
uniform float path_width = 0.62;

varying vec3 world;

void vertex() {
	world = VERTEX;
}

float path_distance(vec2 p) {
	float best = 1e6;
	for (int i = 0; i < PATH_POINTS - 1; i++) {
		vec2 a = path_points[i];
		vec2 ab = path_points[i + 1] - a;
		vec2 ap = p - a;
		best = min(best, length(ap - ab * clamp(dot(ap, ab) / dot(ab, ab), 0.0, 1.0)));
	}
	return best;
}

void fragment() {
	float r = length(world.xz);
	vec3 flat_world = vec3(world.x, 0.0, world.z);
	float broad = patches(flat_world * 0.16);
	float fine = patches(flat_world * 0.9 + 3.0);

	vec3 color = grass;
	// Sunny patches lean toward the hills' lighter green.
	color = mix(color, near_hills, smoothstep(0.52, 0.62, broad) * 0.38);
	color *= 1.0 + (fine - 0.5) * 0.08;
	color = mix(color, near_hills, smoothstep(22.0, 60.0, r + (broad - 0.5) * 24.0));
	color = mix(color, far_hills, smoothstep(95.0, 170.0, r + (broad - 0.5) * 30.0));

	float d = path_distance(world.xz) + (patches(flat_world * 1.7 + 11.0) - 0.5) * 0.26;
	float on_path = 1.0 - smoothstep(path_width - 0.035, path_width + 0.035, d);
	float worn = 1.0 - smoothstep(path_width + 0.10, path_width + 0.20, d);
	color = mix(color, mix(color, path_color, 0.22), worn);
	color = mix(color, path_color * (1.0 + (fine - 0.5) * 0.16), on_path);

	ALBEDO = color;
	ROUGHNESS = 0.45;
	SPECULAR = 0.0;
}
