shader_type spatial;
// Still water in a model: a pond with its wet bank. Each point knows how far it is from the water's
// edge: COLOR.g is (metres + 0.7) / 1.4, and below 0.5 it's water (`pond` in models/nature.py).
// The edge itself is drawn here, so it's never a line of corners. As in stream.gdshader.
// The paint of its faces is the earth of its bank.
render_mode specular_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"
#include "wind.gdshaderinc"
#include "rings.gdshaderinc"

uniform vec3 shallow : source_color;
uniform vec3 deep : source_color;
uniform vec3 foam : source_color;
uniform vec3 gravel : source_color;
uniform sampler2D palette : filter_nearest, repeat_disable;

// As in painted.gdshaderinc.
const float COLUMNS = 180.0;
const float DEEPEST = 0.7;
const float EARTH = 0.44;
// A ring spreads from somewhere in each square of so many metres, once in so many seconds.
const float SQUARE = 1.7;
const float EVERY = 9.0;

varying vec3 world;
varying float stroke;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float luck(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

// Small round pebbles, a few together and then none: one in a square of 9 cm at most.
float pebbles(vec2 at) {
	vec2 square = floor(at / 0.09);
	float size = 0.012 + 0.020 * luck(square + 5.0);
	vec2 middle = (square + 0.35 + 0.3 * vec2(luck(square), luck(square + 1.0))) * 0.09;
	float here = step(0.45, luck(square + 9.0)) * smoothstep(0.45, 0.60, noise3(vec3(at.x * 2.0, 17.0, at.y * 2.0)));
	return here * (1.0 - smoothstep(size - 0.004, size + 0.003, length(at - middle)));
}

// Something came up for air, or a fly touched the water.
float rings(vec2 at) {
	vec2 square = floor(at / SQUARE);
	float turn = TIME / EVERY + luck(square);
	vec2 seed = square + floor(turn) * 7.0;
	if (luck(seed + 3.0) > 0.55) {
		return 0.0;
	}
	float age = fract(turn) * EVERY;
	vec2 middle = (square + 0.35 + 0.3 * vec2(luck(seed), luck(seed + 1.0))) * SQUARE;
	float away = length(at - middle);
	float one = 1.0 - smoothstep(0.012, 0.035, abs(away - age * 0.20));
	float two = 1.0 - smoothstep(0.010, 0.028, abs(away - age * 0.20 + 0.11));
	return max(one, two * 0.6) * smoothstep(2.6, 0.6, age);
}

void fragment() {
	vec2 at = world.xz;
	float away = -VERTEX.z;
	stroke = strokes(vec3(at.x, 0.0, at.y), vec3(1.9, 1.0, 1.5), away);
	float ragged = noise3(vec3(at.x * 1.5, 3.0, at.y * 1.5)) - 0.5;
	float fine = noise3(vec3(at.x * 5.0, 7.0, at.y * 5.0)) - 0.5;
	float off = COLOR.g * 1.4 - DEEPEST;
	off -= ragged * 0.26 + fine * 0.06;
	if (off > EARTH - 0.22 + fine * 0.24) {
		discard;
	}
	float calm = smoothstep(18.0, 60.0, away);

	// Earth, wet and dark by the water, with gravel in it.
	vec3 mud = texelFetch(palette, ivec2(int(UV.x * COLUMNS), 0), 0).rgb;
	vec3 earth = mix(mud, gravel, pebbles(at) * 0.8 * (1.0 - calm));
	earth *= mix(0.62, 0.94, smoothstep(0.0, 0.30, off));
	earth = brushed(earth, stroke, 0.10);
	earth = mix(earth, snow_color.rgb, snow_cover * 0.6 * smoothstep(0.05, 0.25, off));

	// The bottom shows at the edge. A breeze moves soft patches over it, and nothing runs.
	float deepness = smoothstep(0.0, 0.55, -off);
	vec3 water = mix(mix(earth, shallow, 0.50), mix(shallow, deep, 0.80), deepness);
	vec2 bent = at + 0.22 * vec2(sin(at.y * 1.9 + TIME * 0.23), sin(at.x * 1.6 - TIME * 0.19));
	float patch = noise3(vec3(bent.x * 0.8, TIME * 0.09, bent.y * 1.3));
	water *= mix(1.0, mix(0.88, 1.12, smoothstep(0.35, 0.65, patch)), 1.0 - calm * 0.7);
	float glint = noise3(vec3(bent.x * 2.1, TIME * 0.16, bent.y * 6.5));
	glint = smoothstep(0.70, 0.76, glint) * smoothstep(0.45, 0.62, patch);
	float line = smoothstep(-0.10, -0.045, off) * smoothstep(0.42, 0.60, noise3(vec3(at.x * 2.3, TIME * 0.12, at.y * 2.3)));
	float white = max(max(glint * 0.40, line * 0.45), rings(at) * smoothstep(0.10, 0.30, -off) * 0.55);
	float drops = wet > 0.01 && away < 60.0 ? drop_rings(at, 0.25 + 0.75 * wet, 0.42, TIME).z * (1.0 - calm) : 0.0;
	water = mix(brushed(water, stroke, 0.04), foam, max(white * (1.0 - calm), drops * 0.55));

	ALBEDO = clouded(weathered(mix(earth, water, step(off, 0.0)), 1.0), at);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, stroke) * LIGHT_COLOR / PI;
}
