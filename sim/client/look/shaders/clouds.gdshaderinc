// The small painted clouds, for the sky that shows them and the stars that hide behind them.

const int CLOUDS = 7;
// Compass angle and height in degrees, and size.
const vec3 CLOUD_AT[CLOUDS] = {
	vec3(-7.0, 9.5, 0.95), vec3(-51.0, 14.0, 1.15), vec3(9.0, 21.0, 0.7), vec3(62.0, 13.0, 1.2),
	vec3(118.0, 17.0, 0.9), vec3(172.0, 12.0, 1.1), vec3(-112.0, 15.0, 1.0)
};
// The puffs of a cloud: place and radius. All stand on one flat base.
const vec3 PUFFS[5] = {
	vec3(-0.62, 0.02, 0.20), vec3(-0.26, 0.15, 0.31), vec3(0.16, 0.10, 0.27),
	vec3(0.50, 0.03, 0.21), vec3(0.80, -0.02, 0.13)
};

// How far the clouds have gone since the start, in degrees.
global uniform float cloud_turn;

// How far outside the cloud's edge a point is, and how far up inside it.
vec2 cloud(vec2 p) {
	float d = 1e3;
	for (int i = 0; i < 5; i++) {
		float next = length(p - PUFFS[i].xy) - PUFFS[i].z;
		float h = clamp(0.5 + 0.5 * (d - next) / 0.05, 0.0, 1.0);
		d = mix(d, next, h) - 0.05 * h * (1.0 - h);
	}
	float base = -0.10 - p.y;
	float k = clamp(0.5 - 0.5 * (d - base) / 0.10, 0.0, 1.0);
	return vec2(mix(d, base, k) + 0.10 * k * (1.0 - k), (p.y + 0.10) / 0.5);
}

// Where a compass angle and height in degrees is on a cloud, in the cloud's own measure.
vec2 from_cloud(vec2 look, int i) {
	vec2 p = look - CLOUD_AT[i].xy + vec2(cloud_turn, 0.0);
	p.x = mod(p.x + 180.0, 360.0) - 180.0;
	return p / (9.0 * CLOUD_AT[i].z);
}

// 1 where no cloud covers it.
float past_clouds(vec3 way) {
	vec2 look = degrees(vec2(atan(way.x, -way.z), asin(way.y)));
	float open = 1.0;
	for (int i = 0; i < CLOUDS; i++) {
		vec2 p = from_cloud(look, i);
		if (abs(p.x) < 1.3 && abs(p.y) < 0.8) {
			open = min(open, smoothstep(0.0, 0.10, cloud(p).x));
		}
	}
	return open;
}
