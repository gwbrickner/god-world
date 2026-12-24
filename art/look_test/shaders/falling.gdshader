shader_type spatial;
// Rain, snow, petals and leaves. A box of them travels with the camera, and each
// one that falls out of the bottom comes back in at the top.
render_mode unshaded, world_vertex_coords, cull_disabled, shadows_disabled;

global uniform vec4 day_light : source_color;

uniform vec3 color_a : source_color;
uniform vec3 color_b : source_color;
uniform float alpha = 1.0;
// How bright it stays in the dark.
uniform float glow = 0.0;
uniform vec3 box = vec3(26.0, 14.0, 26.0);
uniform vec3 speed = vec3(-1.0, -9.0, 0.0);
uniform float sway = 0.0;
uniform float spin = 0.0;
uniform float streak = 0.0;
uniform float count = 1000.0;
// The share of them that falls, 0 to 1.
uniform float amount = 1.0;

// 1 for lines, which are never thinner than a pixel, only fainter, and soft at both ends.
uniform float is_line = 0.0;

varying flat float own;
varying float along;
varying float faint;

void vertex() {
	own = fract(float(INSTANCE_ID) * 0.61803);
	vec3 home = MODEL_MATRIX[3].xyz;
	vec3 shape = VERTEX - home;
	vec3 thin = shape;
	along = sign(shape.y);
	float t = TIME + own * 40.0;
	if (spin > 0.0) {
		float a = t * spin * (0.6 + own);
		shape.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * shape.xy;
		shape.yz = mat2(vec2(cos(a * 0.7), sin(a * 0.7)), vec2(-sin(a * 0.7), cos(a * 0.7))) * shape.yz;
	}
	if (streak > 0.0) {
		// Rain leans the way it falls.
		shape += normalize(speed) * -shape.y * streak - vec3(0.0, shape.y, 0.0);
	}
	vec3 at = home + speed * t * (0.8 + 0.4 * own);
	at.x += sin(t * 1.3 + own * 30.0) * sway;
	at.z += cos(t * 1.1 + own * 50.0) * sway;
	at = mod(at - CAMERA_POSITION_WORLD + box * 0.5, box) - box * 0.5 + CAMERA_POSITION_WORLD;
	// Nothing right in front of the lens.
	float far = length(at - CAMERA_POSITION_WORLD);
	float near = step(4.0, far);
	faint = 1.0;
	if (is_line > 0.0) {
		// How wide a pixel is there, beside how wide the line is.
		float thinner = 0.0055 * PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y / (2.0 * far);
		faint = min(thinner, 1.0) * smoothstep(4.0, 9.0, far);
		shape.xz += thin.xz * (1.0 / min(thinner, 1.0) - 1.0);
	}
	VERTEX = at + shape * near * step(float(INSTANCE_ID) + 0.5, amount * count);
}

void fragment() {
	vec3 light = mix(day_light.rgb, vec3(dot(day_light.rgb, vec3(0.30, 0.59, 0.11))), 0.6);
	ALBEDO = mix(color_a, color_b, step(0.5, own)) * max(light, vec3(0.80, 0.90, 1.0) * glow);
	ALPHA = alpha * faint * (is_line > 0.0 ? 1.0 - along * along : 1.0);
}
