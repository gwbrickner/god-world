shader_type spatial;
// Smoke from the spot that a bolt has hit: a few puffs that rise, grow and thin out within some
// seconds. Each instance is one.
render_mode unshaded, depth_draw_never, shadows_disabled;

global uniform vec4 day_light : source_color;

#include "noise.gdshaderinc"
#include "wind.gdshaderinc"

uniform vec3 smoke_color : source_color;
// Seconds since it hit.
instance uniform float age = 0.0;

varying float thickness;

void vertex() {
	float n = float(INSTANCE_ID);
	float life = clamp((age - n * 0.22) / (3.2 + 0.25 * n), 0.0, 1.0);
	float way = n * 2.39996;
	vec3 at = vec3(cos(way), 0.0, sin(way)) * (0.15 + 0.35 * life);
	at.y = 0.15 + 3.4 * life * (1.35 - 0.35 * life);
	at.xz += WIND_WAY * life * life * (0.7 + 3.6 * wind);
	VERTEX = VERTEX * (0.45 + 1.5 * sqrt(life)) + at;
	thickness = 0.62 * smoothstep(0.0, 0.08, life) * pow(1.0 - life, 1.4);
}

void fragment() {
	float middle = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = smoke_color * mix(0.90, 1.04, middle) * day_light.rgb;
	ALPHA = smoothstep(0.05, 0.95, middle) * thickness;
}
