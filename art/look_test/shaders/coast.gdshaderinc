// The line where the sea meets the beach, and how the sand rises from it. The same numbers
// stand in first_day.gd, for whatever is put on the ground.
float coast(float x) {
	float left = min(x + 8.0, 0.0);
	float right = max(x - 12.0, 0.0);
	float bay = -0.0075 * left * left - 0.004 * right * right;
	return -3.0 + 0.7 * sin(x * 0.21 + 0.6) + 0.3 * sin(x * 0.63 + 2.0) + bay;
}

// The height of the sand this far inland of the waterline, or out to sea when it's negative.
float sand(float inland) {
	return inland < 0.0 ? inland * 0.10 : 0.042 * min(inland, 14.0);
}
