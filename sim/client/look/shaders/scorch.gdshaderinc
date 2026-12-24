// Where he has struck: the ground is black there and the grass burnt away, for a day. It needs
// noise.gdshaderinc before it. materials.gd fills these: x, z, how wide, and how strong it still is.
const int MOST_SCORCHES = 8;
uniform vec4 scorched[MOST_SCORCHES];
uniform int scorches = 0;

// How burnt it is here, from 0 to 1.
float burnt(vec2 at) {
	float most = 0.0;
	for (int i = 0; i < scorches; i++) {
		vec2 off = at - scorched[i].xy;
		float far = length(off) / scorched[i].z;
		if (far < 1.6) {
			// Tongues that reach out from the middle, no two spots alike.
			vec2 way = off / max(length(off), 0.001);
			float tongues = noise3(vec3(way * 3.1 + scorched[i].xy, 3.0)) - 0.5;
			float ragged = noise3(vec3(at.x * 7.0, 51.0, at.y * 7.0)) - 0.5;
			float edge = far + tongues * 0.75 * smoothstep(0.15, 0.8, far) + ragged * 0.22;
			most = max(most, (1.0 - smoothstep(0.62, 1.0, edge)) * scorched[i].w);
		}
	}
	return most;
}
