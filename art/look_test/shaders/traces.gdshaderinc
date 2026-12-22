// What rain leaves on the ground. For the shader of a ground: include it after
// paint.gdshaderinc, and call it on the finished colour, before weathered().

// How low the ground lies here, and from where on water stands there. Few and wide, with bays,
// and on flat ground only.
float puddle_low(vec2 at) {
	return noise3(vec3(at.x * 0.55, 31.0, at.y * 0.55)) * 0.75 + noise3(vec3(at.x * 1.9, 37.0, at.y * 1.9)) * 0.25;
}

float puddle_line(float level, float up, float soft) {
	return mix(0.98, 0.735 - 0.145 * soft, level) + (1.0 - smoothstep(0.965, 0.992, up)) * 0.5;
}

// 1 where water stands and 0 where it's dry, for whatever isn't the ground itself.
float in_puddle(vec2 at, float level, float up, float soft) {
	float line = puddle_line(level, up, soft);
	return level <= 0.0 ? 0.0 : smoothstep(line, line + 0.018, puddle_low(at));
}

// Puddles, for a ground with this colour. `level` is 0 when it's dry and 1 after a long rain:
// they grow out of the lowest spots and shrink back into them. `up` is how level the ground
// is, `soft` 1 on trodden earth, where more of them stand, and `sky` what they mirror.
// `falling` is 1 while it rains.
vec3 puddled(vec3 color, vec2 at, float level, float up, float soft, vec3 sky, vec3 look, float falling, float time, float away) {
	if (level <= 0.0) {
		return color;
	}
	float low = puddle_low(at);
	float line = puddle_line(level, up, soft);
	float damp = smoothstep(line - 0.10, line, low);
	float water = smoothstep(line, line + 0.018, low);
	color *= 1.0 - 0.22 * damp;
	// The flatter one looks at it, the more it mirrors.
	float flat_look = pow(1.0 - clamp(-look.y, 0.0, 1.0), 2.0);
	vec3 pool = mix(color * vec3(0.62, 0.70, 0.76), sky, 0.34 + 0.42 * flat_look);
	// A light stroke along one side, and slow bands of brighter sky.
	float inner = smoothstep(line + 0.018, line + 0.075, low);
	pool *= 1.0 + 0.10 * (1.0 - inner);
	pool *= 1.0 + 0.09 * smoothstep(0.52, 0.60, noise3(vec3(at.x * 0.9 + at.y * 0.5, time * 0.10, at.y * 2.6)));
	if (falling > 0.0 && away < 26.0) {
		for (int i = 0; i < 2; i++) {
			vec2 p = at * 2.6 + float(i) * 0.5;
			vec2 cell = floor(p);
			float t = time * 1.3 + hash31(vec3(cell, float(i))) * 7.0;
			vec2 middle = vec2(hash31(vec3(cell, floor(t))), hash31(vec3(cell, floor(t) + 9.0))) * 0.6 + 0.2;
			float ring = fract(t) * 0.26;
			pool += (1.0 - smoothstep(0.0, 0.04, abs(length(fract(p) - middle) - ring))) * (1.0 - fract(t)) * 0.20 * falling * (1.0 - smoothstep(12.0, 26.0, away));
		}
	}
	return mix(color, pool, water);
}
