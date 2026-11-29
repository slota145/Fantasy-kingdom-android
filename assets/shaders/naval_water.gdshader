shader_type canvas_item;
// The sea of a naval battle: deep water with drifting wave crests (pixel-art bands), lighter shallows,
// and a foam line along the shore. The land itself is drawn on top by polygons (NavalView).
// UV covers the whole field; `field` = its size in px. Shallows come in `shoals` (x, y, r) up to 8.

uniform vec2 field = vec2(2400.0, 1300.0);
uniform vec4 deep : source_color = vec4(0.16, 0.42, 0.72, 1.0);
uniform vec4 mid : source_color = vec4(0.22, 0.55, 0.82, 1.0);
uniform vec4 crest : source_color = vec4(0.62, 0.86, 0.98, 1.0);
uniform vec4 shallow : source_color = vec4(0.36, 0.74, 0.8, 1.0);
uniform vec2 wind = vec2(1.0, 0.0);   // wave drift direction
uniform vec3 shoals[8];
uniform int shoal_count = 0;
uniform float pixel = 4.0;            // world px per water pixel (chunky waves)

// Sine-free hash (sin of large arguments is imprecise on mobile GPUs -> blocky noise); cells wrapped to small ints.
float hash(vec2 p) {
	p = mod(p, 251.0);
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void fragment() {
	vec2 w = floor(UV * field / pixel) * pixel;   // snapped world position
	float t = TIME;
	vec2 drift = normalize(wind + vec2(0.0001)) * t * 14.0;
	float n = noise((w - drift) / 160.0) * 0.65 + noise((w + drift * 0.6) / 70.0) * 0.35;
	vec3 c = mix(deep.rgb, mid.rgb, smoothstep(0.3, 0.7, n));
	// wave crests: short bright dashes on the tops of the swell, drifting with the wind
	float crest_n = noise((w - drift * 1.5) / 26.0);
	if (n > 0.6 && crest_n > 0.8) {
		c = mix(c, crest.rgb, 0.3);
	}
	// shallows: lighter, with a soft rim
	for (int i = 0; i < 8; i++) {
		if (i >= shoal_count) break;
		float d = distance(w, shoals[i].xy) / shoals[i].z;
		float s = 1.0 - smoothstep(0.75, 1.0, d + (noise(w / 23.0) - 0.5) * 0.25);
		c = mix(c, shallow.rgb, s * 0.75);
	}
	COLOR = vec4(c, 1.0);
}
