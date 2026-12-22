shader_type spatial;
// Sand: dark where the sea has just been, a line of what the tide left, and meadow grass
// that thins out in tufts and spots until there's only sand.
render_mode specular_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "coast.gdshaderinc"

uniform vec3 grass : source_color;
uniform vec3 meadow : source_color;
uniform vec3 near_hills : source_color;
uniform vec3 far_hills : source_color;
uniform vec3 sand_color : source_color;
uniform vec3 wet_sand : source_color;
uniform vec3 weed : source_color;

varying vec3 world;
varying float stroke;

void vertex() {
	world = VERTEX;
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	float inland = at.y - coast(at.x);
	stroke = strokes(vec3(at.x, 0.0, at.y), vec3(1.5, 1.0, 1.9), away);
	float wobble = patches(vec3(at.x * 0.9, 2.0, at.y * 1.1)) - 0.5;

	// Wind lays the dry sand in low folds.
	float fold = patches(vec3(at.x * 0.35 + at.y * 0.12, 5.0, at.y * 1.3));
	vec3 beach = mix(sand_color, sand_color * vec3(0.90, 0.87, 0.86), smoothstep(0.42, 0.66, fold) * 0.6);
	beach = brushed(beach, stroke, 0.07);
	// The last high water reached this far, in long flat arcs.
	float reach = 1.25 + 0.55 * sin(at.x * 0.83 + 1.0) + wobble * 0.7;
	float damp = 1.0 - smoothstep(reach - 0.10, reach + 0.16, inland);
	float soaked = 1.0 - smoothstep(0.0, reach * 0.75, inland);
	beach = mix(beach, wet_sand, damp * (0.72 + 0.28 * soaked));
	// Crumbs of seaweed and shell along that line.
	float line = 1.0 - smoothstep(0.0, 0.34, abs(inland - reach - 0.35));
	float crumbs = noise3(vec3(at.x * 9.0, 1.0, at.y * 13.0));
	beach = mix(beach, weed, smoothstep(0.66, 0.78, crumbs + line * 0.16) * line * 0.75 * (1.0 - smoothstep(14.0, 40.0, away)));

	float drift = noise3(vec3(at.x * 0.12, 1.0, at.y * 0.3)) * 0.6 + noise3(vec3(at.x * 0.3, 6.0, at.y * 0.6)) * 0.4;
	vec3 green = mix(grass, near_hills, smoothstep(0.30, 0.80, drift) * 0.35);
	green = mix(green, meadow, smoothstep(0.50, 0.60, patches(vec3(at.x * 0.10, 3.0, at.y * 0.13))) * 0.6);
	float r = length(at);
	green = mix(green, near_hills, smoothstep(24.0, 66.0, r + (drift - 0.5) * 20.0));
	green = mix(green, far_hills, smoothstep(95.0, 170.0, r + (drift - 0.5) * 30.0));
	green = brushed(green, stroke, 0.085);
	// Big tongues of grass first, then spots, then single tufts.
	float tongue = patches(vec3(at.x * 0.33, 9.0, at.y * 0.40)) - 0.5;
	float tuft = noise3(vec3(at.x * 4.6, 15.0, at.y * 5.2)) - 0.5;
	float grown = (inland - 9.6) * 0.17 + tongue * 1.5 + wobble * 0.75 + tuft * 0.55;
	vec3 thin = mix(beach, green, 0.42);
	vec3 color = mix(beach, thin, smoothstep(-0.34, -0.10, grown));
	color = mix(color, green, smoothstep(0.02, 0.12, grown));

	ALBEDO = weathered(color, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
