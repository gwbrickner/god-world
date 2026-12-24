shader_type spatial;
// A stream in its bed: a strip along the line it takes (StreamWater). UV is how far across from
// the middle and how far along, in metres, and UV2 half of how wide the water is and how steep it
// falls. COLOR.r is how far from the water of a stream that meets this one, (metres + 1) / 4, and
// COLOR.g is 1 for the one that runs into the other. COLOR.b is how far it is to the pool where it
// ends, (metres + 2) / 10, and 1 for one that runs on to the sea. Outside the water it's the wet
// earth of the bank.
render_mode specular_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "wind.gdshaderinc"
#include "rings.gdshaderinc"

uniform vec3 shallow : source_color;
uniform vec3 deep : source_color;
uniform vec3 foam : source_color;
uniform vec3 mud : source_color;
uniform vec3 gravel : source_color;
// How far the water has come from the spring, in metres.
uniform float runs = 10000.0;
// The pool at the spring: how far down the line its middle is, and how wide it is from there.
uniform vec2 pool = vec2(0.6, 0.85);
// 0 at night and under clouds.
uniform float glitter = 1.0;

const float EARTH = 0.62;

varying vec3 world;
varying float stroke;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	stroke = strokes(vec3(at.x, 0.0, at.y), vec3(1.9, 1.0, 1.5), away);
	float ragged = noise3(vec3(at.x * 1.5, 3.0, at.y * 1.5)) - 0.5;
	float fine = noise3(vec3(at.x * 5.0, 7.0, at.y * 5.0)) - 0.5;
	// How far from the water's edge, below 0 in the water.
	float from_spring = length(vec2(UV.x, UV.y - pool.x));
	float to_end = COLOR.b * 10.0 - 2.0;
	float from_end = length(vec2(UV.x, to_end - pool.x));
	float off = max(abs(UV.x) - UV2.x, pool.x - min(UV.y, to_end));
	off = min(off, min(from_spring, from_end) - pool.y);
	float other = COLOR.r * 4.0 - 1.0;
	// Where two meet, one of them draws the water.
	if (COLOR.g > 0.5 && other < -0.25) {
		discard;
	}
	// Rounded where the banks come together.
	float near = clamp(0.5 + (off - other) / 0.8, 0.0, 1.0);
	off = mix(off, other, near) - 0.2 * near * (1.0 - near);
	off -= ragged * 0.26 + fine * 0.05;
	if (off > EARTH - 0.22 + fine * 0.22) {
		discard;
	}
	float calm = smoothstep(18.0, 60.0, away);

	// Earth, wet and dark by the water, with gravel in it.
	float stones = smoothstep(0.60, 0.68, noise3(vec3(at.x * 7.0, 17.0, at.y * 7.0)));
	vec3 earth = mix(mud, gravel, stones * 0.75 * (1.0 - calm));
	earth *= mix(0.72, 1.0, smoothstep(0.0, 0.30, off));
	earth = brushed(earth, stroke, 0.10);
	earth = mix(earth, snow_color.rgb, snow_cover * 0.6 * smoothstep(0.05, 0.25, off));

	// The water: the bottom shows at the edge, and long threads run along with it. Time is never
	// multiplied by something that's different from place to place, or it would shear.
	float deepness = smoothstep(0.0, 0.55, -off);
	vec3 water = mix(mix(earth, shallow, 0.55), mix(shallow, deep, 0.75), deepness);
	float bend = noise3(vec3(at.x * 0.7, TIME * 0.10, at.y * 0.7)) - 0.5;
	float across = UV.x * 3.4 + bend * 2.2;
	float slow = noise3(vec3(across, UV.y * 0.30 - TIME * 0.42, 1.0 + TIME * 0.05));
	float quick = noise3(vec3(across * 1.7, UV.y * 1.05 - TIME * 1.9, 9.0));
	water *= mix(1.0, mix(0.88, 1.10, smoothstep(0.35, 0.65, slow)), 1.0 - calm * 0.7);
	float thread = noise3(vec3(across * 3.0, UV.y * 0.75 - TIME * 1.05, 21.0)) * 0.6 + noise3(vec3(across * 4.7 + 4.0, UV.y * 1.10 - TIME * 1.75, 33.0)) * 0.4;
	thread = smoothstep(0.65, 0.73, thread);
	water = mix(water, foam, thread * (0.20 + 0.32 * glitter) * (1.0 - calm));
	// Where it falls it breaks and turns white.
	float steep = smoothstep(0.10, 0.34, UV2.y);
	float white = steep * smoothstep(0.50, 0.66, quick) * 0.85;
	// A light line along the bank, broken, and rings in the pool where it wells up.
	float line = smoothstep(-0.12, -0.05, off) * smoothstep(0.38, 0.58, noise3(vec3(at.x * 2.3, TIME * 0.35, at.y * 2.3)));
	white = max(white, line * 0.55);
	float ring = sin(from_spring * 13.0 - TIME * 3.2);
	white = max(white, smoothstep(0.80, 0.96, ring) * (1.0 - smoothstep(0.25, 0.80, from_spring)) * 0.6);
	float drops = wet > 0.01 && away < 40.0 ? drop_rings(at, 0.25 + 0.75 * wet, 0.38, TIME).z * (1.0 - calm) : 0.0;
	water = mix(brushed(water, stroke, 0.04), foam, max(white * (1.0 - calm * 0.6), drops * 0.5));

	// Where the water hasn't come yet there's only its bed.
	float front = runs - UV.y + ragged * 0.9 - abs(UV.x) * 0.7;
	water = mix(water, foam, 0.7 * (1.0 - smoothstep(0.0, 0.7, front)));
	vec3 color = mix(earth, water, step(off, 0.0) * step(0.0, front));

	ALBEDO = clouded(weathered(color, 1.0), at);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
