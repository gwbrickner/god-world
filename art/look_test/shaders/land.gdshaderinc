// The heights of the land right now, for what stands on it. When a hill grows, everything that
// reads this goes along by itself, and nothing has to be put in its place again.
global uniform sampler2D land_map : filter_linear, repeat_disable;
// How wide the map is, in metres, and how many points it has to a side. 0 on flat land.
global uniform vec2 land_size;

float land_at(vec2 at) {
	return texture(land_map, (at / land_size.x + 0.5) * (land_size.y - 1.0) / land_size.y + 0.5 / land_size.y).r;
}
