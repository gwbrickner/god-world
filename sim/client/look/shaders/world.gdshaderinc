// What the season, the weather and the hour do to every surface. Mood sets these.
global uniform float snow_cover;
global uniform vec4 snow_color : source_color;
global uniform vec4 weather_color : source_color;
global uniform float weather_fade;
global uniform float wet;

// Rain, storm and night pull every colour toward one tint, but keep how light it is.
vec3 weathered(vec3 color, float share) {
	float light = dot(color, vec3(0.30, 0.59, 0.11));
	float same = dot(weather_color.rgb, vec3(0.30, 0.59, 0.11));
	return mix(color, weather_color.rgb * light / max(same, 0.01), weather_fade * share);
}
