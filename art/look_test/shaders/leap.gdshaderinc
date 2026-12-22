// When and where a fish jumps, for the fish itself and for the rings it leaves. `start` is
// between 0 and 1 and different for each. It never jumps twice in the same place.

// From one jump to the next, and how long one takes, in seconds. How far, and how high.
const float LEAP_ROUND = 14.0;
const float LEAP_TAKES = 0.95;
const float LEAP_FAR = 0.95;
const float LEAP_HIGH = 0.52;

float leap_some(float a, float b) {
	return fract(sin(a * 12.9898 + b * 78.233) * 43758.5453);
}

// Seconds since it came out of the water this time.
float leap_age(float time, float start) {
	return fract(time / LEAP_ROUND + start) * LEAP_ROUND;
}

// Where the middle of the jump is, x and y, and which way it goes, z.
vec3 leap_place(float time, float start, float reach) {
	float number = floor(time / LEAP_ROUND + start);
	float way = leap_some(number, start) * TAU;
	float far = sqrt(leap_some(number + 0.5, start)) * reach;
	return vec3(cos(way) * far, sin(way) * far, leap_some(number + 0.25, start) * TAU);
}
