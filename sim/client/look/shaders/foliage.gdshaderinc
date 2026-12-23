// Small leaves painted on the clumps of a crown. Up close each clump shows both leaf colours, so
// a tree in spring has blossoms between its leaves and isn't a patchwork of pink and green. From
// afar each clump has one colour: what its leaves and blossoms make together.

// How many leaves there are to a metre, how big they are, as a share of the room each has, and
// between which distances they fade.
const float LEAVES = 11.0;
const float LEAF_SIZE = 0.68;
const vec2 LEAVES_END = vec2(18.0, 42.0);
// How much of a clump of the second leaf, and of one of the first, has the second leaf's colour.
const float SECOND_IN_SECOND = 0.90;
const float SECOND_IN_FIRST = 0.40;
// And how much of it one sees from afar, where they all run together.
// First for a clump of the first leaf, then for one of the second.
const vec2 BLOSSOMS_AFAR = vec2(0.42, 0.86);
const vec2 LEAVES_AFAR = vec2(0.20, 0.65);
// Petals are paler than that colour, or pink and green would make brown.
const vec3 PETAL = vec3(1.0, 0.93, 0.92);
// Where the shades are in Paints.SUFFIXES.
const int DARK = 1;
const int PALE = 2;
// How much of the other leaf's colour each has, but for blossoms.
const float BLENDED = 0.30;
const float PETALS = 5.0;

vec3 any3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

vec3 leaf_color(int which, int shade) {
	return texelFetch(palette, ivec2(leaf_columns.x + which * SUFFIXES + shade, 0), 0).rgb;
}

// `facing` is which way the clump faces here, and `away` how far off it is.
vec3 foliage(vec3 plain, vec3 facing, float away) {
	float near = 1.0 - smoothstep(LEAVES_END.x, LEAVES_END.y, away);
	bool has_two = column >= leaf_columns.x && column < leaf_columns.y;
	bool is_second = has_two && column >= leaf_columns.x + SUFFIXES;
	int shade = (column - leaf_columns.x) % SUFFIXES;
	vec3 second = leaf_color(1, 0);
	// Only blossoms have more blue than green. No leaf does, in any season.
	float blossoms = smoothstep(0.0, 0.03, second.b - second.g);
	if (has_two) {
		vec2 afar = mix(LEAVES_AFAR, BLOSSOMS_AFAR, blossoms);
		float both = is_second ? afar.y : afar.x * (1.0 - bare);
		plain = mix(leaf_color(0, shade), mix(leaf_color(1, shade), PETAL, 0.22 * blossoms), both);
	}
	if (near <= 0.0) {
		return plain;
	}
	float share = has_two ? (is_second ? SECOND_IN_SECOND : SECOND_IN_FIRST * (1.0 - bare)) : 0.0;

	vec3 side = normalize(cross(facing, vec3(0.31, 0.89, 0.33)));
	vec3 over = cross(facing, side);
	vec3 p = (local + origin * 0.37) * LEAVES;
	vec3 corner = floor(p - 0.5);
	// The leaf that lies on top here: from 0 in its middle to 1 at its edge, and its own luck.
	float to_edge = 2.0;
	vec2 its = vec2(0.0);
	bool its_second = false;
	for (int i = 0; i < 8; i++) {
		vec3 cell = corner + vec3(float(i & 1), float((i >> 1) & 1), float(i >> 2));
		vec3 luck = any3(cell + 17.0);
		vec3 off = p - cell - 0.2 - 0.6 * luck;
		bool wants_second = luck.y < share;
		float high = luck.z + (wants_second ? 0.35 * blossoms : 0.0);
		vec3 along = normalize(luck.yzx - 0.5);
		float leaf = length(off - along * dot(off, along) * 0.42);
		float turn = atan(dot(off, side), dot(off, over)) + luck.x * 6.3;
		float flower = length(off) / (0.92 + 0.14 * cos(turn * PETALS));
		float far = mix(leaf, flower, wants_second ? blossoms : 0.0) / LEAF_SIZE;
		if (far < 1.0 && high >= its.x) {
			to_edge = far;
			its = vec2(high, luck.z);
			its_second = wants_second;
		}
	}
	bool is_leaf = to_edge < 1.0;
	float flower = is_leaf && its_second ? blossoms : 0.0;
	vec3 color = plain;
	if (has_two) {
		int which = its_second ? 1 : 0;
		color = is_leaf ? mix(leaf_color(which, shade), leaf_color(which, PALE), its.y * mix(0.35, 0.8, flower)) : leaf_color(0, DARK);
		// Red leaves beside orange ones are closer to each other than petals are to leaves.
		color = mix(color, leaf_color(1 - which, shade), is_leaf ? BLENDED * (1.0 - blossoms) : 0.0);
	}
	// Those on top catch the light, and it's darker between them. A flower has a deeper heart.
	color *= is_leaf ? mix(0.84, 1.10, its.y) * mix(1.04, mix(0.86, 0.74, flower), to_edge * to_edge) : 0.74;
	color = mix(color, PETAL, flower * 0.38 * its.y);
	color *= mix(vec3(1.0), vec3(0.86, 0.50, 0.60), flower * (1.0 - smoothstep(0.16, 0.34, to_edge)));
	return mix(plain, color, near);
}
