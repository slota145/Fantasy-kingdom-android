shader_type canvas_item;
// The battlefield's ground: pixel-art grass in the province's colour, with the terrain painted from masks
// (BattleTerrain.to_mask_image: R forest, G hill, B water, A ford; one texel per 16 px cell, smoothed and
// broken up with noise so edges look natural, in 4 px blocks like the rest of the pixel art).

uniform vec3 ground : source_color = vec3(0.45, 0.68, 0.36);
uniform sampler2D masks : filter_linear, repeat_disable;
uniform vec2 field = vec2(2400.0, 1300.0);
uniform bool has_terrain = false;
uniform sampler2D masks2 : filter_nearest, repeat_disable;   // R = stone under the wall and gate, G = ramparts
uniform bool has_walls = false;
uniform vec2 blight = vec2(0.0);   // x = how far the province's land has turned, y = 0.5 wasteland / 1 scorched

varying vec2 world;

// Sine-free hash (sin of large arguments is imprecise on mobile GPUs -> blocky noise); cells wrapped to small ints.
float h(vec2 p) {
	p = mod(p, 251.0);
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

vec4 mask_at(vec2 w) {
	return texture(masks, w / field);
}

void vertex() { world = VERTEX; }

void fragment() {
	vec2 cell = floor(world / 4.0);
	vec2 wp = cell * 4.0 + 2.0;
	float n = h(cell);
	vec3 c = mix(ground * 0.93, ground * 1.06, step(0.55, n));
	c = mix(c, ground * 0.82, step(0.93, n));
	if (blight.x > 0.0 && vnoise(wp / 40.0) * 0.8 + vnoise(wp / 13.0) * 0.2 < blight.x * 1.2 - 0.1) {
		float lum = dot(c, vec3(0.3, 0.59, 0.11));
		if (blight.y < 0.75) {   // the undead's wasteland: grey dust, cracks, bones
			c = mix(vec3(lum) * vec3(0.5, 0.49, 0.55), vec3(0.2, 0.19, 0.25), 0.55);
			if (vnoise(wp / 90.0) > 0.66) { c *= 0.85; }
			if (abs(vnoise(wp / 70.0) - 0.5) < 0.012) { c *= 0.6; }
			if (n > 0.997) { c = vec3(0.9, 0.88, 0.82); }
		} else {                 // the demons' scorched earth: charcoal and glowing cracks
			c = mix(vec3(0.3, 0.19, 0.17), vec3(lum) * vec3(0.5, 0.37, 0.33), 0.35);
			float cr = abs(vnoise(wp / 70.0) - 0.5);
			if (cr < 0.008) { c = mix(vec3(1.0, 0.42, 0.14), vec3(1.0, 0.78, 0.32), 0.5 + 0.5 * sin(TIME * 2.0 + wp.x * 0.01)); }
			else if (cr < 0.018) { c = vec3(0.5, 0.2, 0.15); }
			else if (vnoise(wp / 50.0 + 20.0) > 0.7) { c = mix(c, vec3(0.5, 0.47, 0.5), 0.4); }
		}
	}
	if (has_terrain) {
		float wob = (vnoise(wp / 18.0) - 0.5) * 0.45 + (vnoise(wp / 7.0) - 0.5) * 0.15;
		vec4 m = mask_at(wp);
		// hills: lighter ground, a darker rim on the slope facing the camera (south), contour line on top
		float hill = step(0.5, m.g + wob);
		if (hill > 0.5) {
			// a raised plateau: lighter top, a lit rim at the back, a shaded slope towards the camera
			c = mix(c * 1.16, vec3(1.0, 0.97, 0.85), 0.06);
			float below = mask_at(wp + vec2(0.0, 10.0)).g + wob;
			float below2 = mask_at(wp + vec2(0.0, 22.0)).g + wob;
			float above = mask_at(wp - vec2(0.0, 10.0)).g + wob;
			if (below < 0.5) {
				c = ground * vec3(0.62, 0.6, 0.72);   // the slope (violet shade, never black)
			} else if (below2 < 0.5) {
				c *= 0.88;
			} else if (above < 0.5) {
				c = mix(c, vec3(1.0, 0.98, 0.88), 0.22);   // the sunlit back edge
			}
		}
		// forest floor: darker, cooler, with leaf litter specks
		float forest = step(0.5, m.r + wob);
		if (forest > 0.5) {
			c = c * vec3(0.72, 0.8, 0.74);
			c = mix(c, c * 1.25, step(0.86, n));
		}
		// water: deep blue with moving highlights, light sand where it meets the bank
		float water = m.b + wob * 0.6;
		float ford = m.a + wob * 0.6;
		if (water > 0.5 || ford > 0.5) {
			bool shallow = ford > water;
			vec3 deep = shallow ? vec3(0.42, 0.72, 0.86) : vec3(0.22, 0.45, 0.82);
			float wave = step(0.82, vnoise(vec2(wp.x / 26.0 + TIME * 0.4, wp.y / 9.0 - TIME * 0.6)));
			c = mix(deep, vec3(0.75, 0.9, 1.0), wave * 0.55);
			if (shallow) {
				c = mix(c, vec3(0.62, 0.58, 0.5), step(0.9, n));   // stones of the ford
			}
			if (max(water, ford) < 0.6) {
				c = vec3(0.86, 0.8, 0.6);   // the bank
			}
		}
	}
	if (has_walls) {
		vec4 m2 = texture(masks2, wp / field);
		if (m2.g > 0.5) {   // ramparts: a paved walkway, slabs in 8 px blocks
			vec2 slab = floor(wp / 8.0);
			c = mix(vec3(0.74, 0.7, 0.76), vec3(0.66, 0.62, 0.7), step(0.5, h(slab)));
		}
		if (m2.r > 0.5) {
			c = vec3(0.58, 0.55, 0.64);   // stone under the wall (and the gateway once the gate falls)
		}
	}
	COLOR = vec4(c, 1.0);
}
