shader_type spatial;
// A small bird. Its wings beat while it flies, in short bursts with a glide between them, and
// lie on its back when it sits. UV.x is how far out on a wing a point is, 0 on the body.
render_mode specular_disabled, cull_disabled;

#include "paint.gdshaderinc"
#include "world.gdshaderinc"

uniform vec3 back : source_color;
uniform vec3 belly : source_color;
// 1 in the air, 0 on the ground.
instance uniform float flying = 0.0;
instance uniform float own = 0.0;

void vertex() {
	float burst = smoothstep(-0.35, 0.1, sin(TIME * 2.3 + own * 40.0));
	float beat = sin(TIME * 26.0 + own * 20.0) * burst * 0.95 + 0.18;
	float out_there = abs(VERTEX.x) * UV.x;
	vec3 open = vec3(VERTEX.x * cos(beat * 0.8), VERTEX.y + out_there * sin(beat), VERTEX.z);
	// Folded, a wing lies along the body and points back.
	vec3 folded = vec3(sign(VERTEX.x) * min(abs(VERTEX.x), 0.045), VERTEX.y + 0.01, VERTEX.z + out_there * 0.75);
	VERTEX = mix(VERTEX, mix(folded, open, flying), step(0.01, UV.x));
}

void fragment() {
	ALBEDO = weathered(mix(back, belly, COLOR.r), 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + NORMAL * 0.6);
}

void light() {
	DIFFUSE_LIGHT += painted_light(dot(NORMAL, LIGHT), ATTENUATION, 0.5) * LIGHT_COLOR / PI;
}
