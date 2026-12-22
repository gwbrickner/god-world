// Soft value noise, 0 to 1.
float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(
			mix(mix(hash31(i), hash31(i + vec3(1, 0, 0)), f.x),
					mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x),
					mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y),
			f.z);
}

// Two layers, for brush-like patches that are neither even nor busy.
float patches(vec3 p) {
	return noise3(p) * 0.65 + noise3(p * 2.3 + 7.1) * 0.35;
}
