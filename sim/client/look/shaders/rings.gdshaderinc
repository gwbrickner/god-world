// Rings that drops make on water. It needs noise.gdshaderinc before it.

// Which way the water leans here because of them, and in z how high it stands. `much` is from 0 to
// 1 how many drops fall, and `size` how big a square is in which one falls at a time, in metres.
vec3 drop_rings(vec2 at, float much, float size, float time) {
	vec3 all = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float n = float(i);
		// Each layer lies askew to the others, or the rings would stand in rows.
		vec2 p = mat2(vec2(cos(n * 1.1), sin(n * 1.1)), vec2(-sin(n * 1.1), cos(n * 1.1))) * at / size + n * 0.37;
		vec2 cell = floor(p);
		float t = time * (1.0 + 0.23 * n) + hash31(vec3(cell, n)) * 9.0;
		float turn = floor(t);
		if (hash31(vec3(cell, turn + 40.0)) > much) {
			continue;
		}
		vec2 middle = 0.36 + 0.28 * vec2(hash31(vec3(cell, turn)), hash31(vec3(cell, turn + 9.0)));
		vec2 off = p - cell - middle;
		float far = length(off);
		float gone = t - turn;
		// A ring and a smaller one after it, and both get flat.
		float from = (far - 0.34 * gone) * 26.0;
		float wave = exp(-from * from * 0.35) * cos(from * 1.6) * (1.0 - gone) * (1.0 - gone);
		wave *= smoothstep(0.0, 0.06, gone);
		all += vec3(off / max(far, 0.001) * wave, max(wave, 0.0));
	}
	return all;
}
