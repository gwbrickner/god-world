// The one wind for everything that gives in it. It goes over the land in waves, always the same
// way, so a gust can be seen coming through the grass and then the trees behind it. It needs
// noise.gdshaderinc before it. The waves always go at one speed: with a speed that changes,
// everything would jump when the weather does.
global uniform float wind;
// How dark the shadows of the clouds are that go over the land. 0 is none.
global uniform float cloud_shade;

const vec2 WIND_WAY = vec2(-0.970, 0.243);

// How much of a gust there is at this spot right now, from 0 to 1.
float gust(vec2 at) {
	float along = dot(at, WIND_WAY);
	float across = dot(at, vec2(-WIND_WAY.y, WIND_WAY.x));
	float front = noise3(vec3(along * 0.13 - TIME * 0.45, across * 0.06, TIME * 0.05));
	return smoothstep(0.30, 0.74, front);
}

// How far things lean there: little between the gusts, and trembling in them.
float leaning(vec2 at, float blows) {
	float tremble = sin(TIME * 2.1 + at.x * 0.9 + at.y * 0.6);
	return 0.28 + 0.72 * blows + (0.08 + 0.16 * blows) * tremble;
}

// The same colour under a passing cloud: darker and a little cooler, with soft wide edges.
vec3 clouded(vec3 color, vec2 at) {
	if (cloud_shade <= 0.0) {
		return color;
	}
	vec2 far = at * 0.026 - WIND_WAY * TIME * 0.040;
	float cloud = smoothstep(0.52, 0.72, noise3(vec3(far.x, 41.0, far.y * 1.25)));
	return color * mix(vec3(1.0), vec3(0.62, 0.70, 0.84), cloud * cloud_shade);
}
