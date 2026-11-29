shader_type canvas_item;
// One-off pass (WorldMapView): the province map at SMOOTH_SUB texels per cell, each texel taking the province
// with the most weight among 31 samples within ~2 cells — cell staircases become smooth curves (coasts too).
// Output: province id + 1 in r (low byte) and g (high byte); 0 = sea.

uniform sampler2D ids : filter_nearest;   // per cell: id + 1 in r + g * 256
uniform vec2 map_size;

int pid(vec2 pc) {
	ivec2 c = ivec2(floor(pc));
	if (c.x < 0 || c.y < 0 || c.x >= int(map_size.x) || c.y >= int(map_size.y)) {
		return 0;
	}
	vec4 v = texelFetch(ids, c, 0);
	return int(round(v.r * 255.0)) + int(round(v.g * 255.0)) * 256;
}

void fragment() {
	vec2 pc = UV * map_size;
	int sid[31];
	float sw[31];
	sid[0] = pid(pc);
	sw[0] = 4.0;
	int k = 1;
	for (int i = 0; i < 6; i++) {
		float a = float(i) * 1.0472 + 0.3;
		sid[k] = pid(pc + vec2(cos(a), sin(a)) * 0.6); sw[k] = 3.0; k++;
	}
	for (int i = 0; i < 10; i++) {
		float a = float(i) * 0.6283;
		sid[k] = pid(pc + vec2(cos(a), sin(a)) * 1.2); sw[k] = 2.0; k++;
	}
	for (int i = 0; i < 14; i++) {
		float a = float(i) * 0.4488 + 0.2;
		sid[k] = pid(pc + vec2(cos(a), sin(a)) * 1.8); sw[k] = 1.0; k++;
	}
	int best = sid[0];
	float best_w = -1.0;
	for (int i = 0; i < 31; i++) {
		float w = 0.0;
		for (int j = 0; j < 31; j++) {
			w += sid[j] == sid[i] ? sw[j] : 0.0;
		}
		if (w > best_w) {
			best_w = w;
			best = sid[i];
		}
	}
	COLOR = vec4(float(best % 256) / 255.0, float(best / 256) / 255.0, 0.0, 1.0);
}
