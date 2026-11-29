shader_type canvas_item;
// Strategic map in one pass. Textures (all nearest, read with texelFetch):
//   base   — terrain colour per cell (static), ids — province id + 1 per cell (R + G*256, 0 = water),
//   owners — per province: rgb owner colour, a = 1 when owned,
//   states — per province: r = visible (fog), g = move target, b = selected.
// Each cell is drawn as 2x2 sub-cells, rounded with the EPX (Scale2x) rule: a sub-cell takes its corner's
// neighbour when both neighbours on that corner agree — staircase borders and coasts become smooth diagonals.
// WorldMapView.sub_source() is the same rule on the CPU (taps, decorations). Borders: a band of a sub-cell.

uniform sampler2D base : filter_nearest;
uniform sampler2D ids : filter_nearest;
uniform sampler2D owners : filter_nearest;
uniform sampler2D states : filter_nearest;
uniform sampler2D land : filter_linear;      // terrain colour per cell, spread 1 cell into the sea: smooth blends
uniform sampler2D river_pairs : filter_nearest;   // N x N: r = 1 where a river separates provinces (x, y)
uniform vec2 map_size;
uniform float border = 0.24;   // thin province border, fraction of a sub-cell
uniform float realm = 0.62;    // realm (owner) border band, fraction of a sub-cell

int pid(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(map_size.x) || c.y >= int(map_size.y)) {
		return -1;
	}
	vec4 v = texelFetch(ids, c, 0);
	return int(round(v.r * 255.0)) + int(round(v.g * 255.0)) * 256 - 1;
}

// EPX: the cell whose id/colour sub-cell s (2x the cell grid) shows.
ivec2 src(ivec2 s) {
	ivec2 c = s / 2;
	ivec2 q = s - c * 2;
	int p = pid(c);
	int a = pid(c + ivec2(0, -1));
	int b = pid(c + ivec2(1, 0));
	int l = pid(c + ivec2(-1, 0));
	int d = pid(c + ivec2(0, 1));
	if (q.x == 0 && q.y == 0 && l == a && l != d && a != b && a != p) { return c + ivec2(0, -1); }
	if (q.x == 1 && q.y == 0 && a == b && a != l && b != d && b != p) { return c + ivec2(1, 0); }
	if (q.x == 0 && q.y == 1 && d == l && d != b && l != a && l != p) { return c + ivec2(-1, 0); }
	if (q.x == 1 && q.y == 1 && b == d && b != a && d != l && d != p) { return c + ivec2(0, 1); }
	return c;
}

int spid(ivec2 s) {
	return pid(src(s));
}

float hash(vec2 p) {   // no sin(): stays precise on phone GPUs for big coordinates
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// smooth value noise with lattice size `s` px
float vnoise(vec2 p, float s) {
	vec2 q = p / s;
	vec2 i = floor(q);
	vec2 f = fract(q);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

// Ground detail per terrain (pattern id in base.a: 1 plains, 2 forest, 3 hills, 4 mountains, 5 snow, 6 desert,
// 7 swamp), in world pixels so it matches the 1:1 pixel art of the decorations.
vec3 ground(vec3 col, int g, vec2 w) {
	float big = vnoise(w, 56.0);
	col *= big < 0.36 ? 0.95 : (big > 0.64 ? 1.045 : 1.0);   // broad light / dark patches, 3 flat tones
	vec2 b2 = floor(w / 2.0);
	float h1 = hash(w);
	float h2 = hash(b2);
	if (g == 1 || g == 3) {   // plains, hills: grass tufts (2 px), rare flowers
		float tuft = hash(vec2(b2.x, floor(w.y / 3.0)));
		if (tuft > (g == 3 ? 0.9 : 0.93)) { col *= 0.86; }
		else if (h2 > 0.985) { col = mix(col, vec3(0.94, 0.96, 0.8), 0.5); }
		if (h1 > 0.9985) { col = hash(w + 7.0) > 0.5 ? vec3(1.0, 0.93, 0.5) : vec3(0.98, 0.72, 0.82); }
		if (g == 3 && vnoise(w, 22.0) > 0.72) { col *= 0.93; }
	} else if (g == 2) {      // forest floor: dark moss and leaf litter
		if (h2 > 0.8) { col *= 0.84; }
		else if (h2 < 0.05) { col = mix(col, vec3(0.62, 0.55, 0.28), 0.35); }
	} else if (g == 4) {      // mountains: rock strata bent by noise, pebbles
		float strata = fract((w.y + vnoise(w, 30.0) * 26.0) / 11.0);
		if (strata < 0.14) { col *= 0.88; }
		else if (strata > 0.9) { col *= 1.05; }
		if (h2 > 0.96) { col *= 0.82; }
	} else if (g == 5) {      // snow: faint lilac shading and sparkles
		if (vnoise(w, 18.0) > 0.66) { col = mix(col, vec3(0.78, 0.8, 0.95), 0.25); }
		if (h1 > 0.997) { col = vec3(1.0); }
	} else if (g == 6) {      // desert: wind ripples
		float r = fract((w.y * 0.8 + w.x * 0.3 + vnoise(w, 40.0) * 16.0) / 7.0);
		if (r < 0.16) { col *= 0.93; }
		else if (r < 0.3) { col *= 1.03; }
		if (h2 > 0.985) { col *= 0.85; }
	} else if (g == 7) {      // swamp: murky pools with a light rim, dark tussocks
		float pool = vnoise(w, 24.0);
		if (pool > 0.7) { col = vec3(0.33, 0.45, 0.43); }
		else if (pool > 0.66) { col = mix(col, vec3(0.62, 0.7, 0.55), 0.5); }
		else if (h2 > 0.9) { col *= 0.84; }
	}
	return col;
}

vec4 owner_of(int id) {
	return id < 0 ? vec4(0.0) : texelFetch(owners, ivec2(id, 0), 0);
}

void fragment() {
	vec2 p = UV * map_size * 2.0;
	ivec2 c = ivec2(floor(p));   // sub-cell
	vec2 f = fract(p);
	ivec2 sc = src(c);
	vec4 col = texelFetch(base, sc, 0);
	int id = pid(sc);
	if (id < 0) {
		// water: slow shimmer
		float w = sin(TIME * 0.8 + float(c.x) * 0.22 + float(c.y) * 0.15) * sin(TIME * 0.5 + float(c.y) * 0.25);
		col.rgb += vec3(0.025, 0.03, 0.04) * step(0.6, w);
		col.a = 1.0;
		COLOR = col;
	} else {
		int g = int(round(col.a * 255.0));
		col.rgb = ground(texture(land, UV).rgb, g, floor(p * 8.0));   // p is in sub-cells of 8 px
		col.a = 1.0;
		vec4 ow = owner_of(id);
		vec4 st = texelFetch(states, ivec2(id, 0), 0);
		if (ow.a > 0.5) {
			col.rgb = mix(col.rgb, ow.rgb, 0.1);   // a light wash: the ground stays the ground
		}
		// the neighbour this fragment borders, and how deep into the band it is (0 = on the edge)
		int n = id;
		float depth = 1.0;
		if (f.x > 1.0 - realm) { int q = spid(c + ivec2(1, 0)); if (q != id) { n = q; depth = 1.0 - f.x; } }
		if (n == id && f.x < realm) { int q = spid(c - ivec2(1, 0)); if (q != id) { n = q; depth = f.x; } }
		if (n == id && f.y > 1.0 - realm) { int q = spid(c + ivec2(0, 1)); if (q != id) { n = q; depth = 1.0 - f.y; } }
		if (n == id && f.y < realm) { int q = spid(c - ivec2(0, 1)); if (q != id) { n = q; depth = f.y; } }
		if (n != id) {
			vec4 on = owner_of(n);
			bool realm_edge = ow.a > 0.5 && (n < 0 || on.a < 0.5 || distance(on.rgb, ow.rgb) > 0.01);
			if (realm_edge) {   // the owner's colour: a dark rim on the edge, a bright band inside
				col.rgb = depth < border ? ow.rgb * 0.55 : mix(col.rgb, ow.rgb, 0.78);
			} else if (n >= 0 && depth < border && texelFetch(river_pairs, ivec2(id, n), 0).r < 0.5) {
				col.rgb *= 0.58;   // a thin line between provinces (none where a river is the border)
			}
		}
		if (st.g > 0.5) {
			col.rgb = mix(col.rgb, vec3(1.0, 0.93, 0.45), 0.32 + 0.12 * sin(TIME * 5.0));
		}
		if (st.b > 0.5) {
			col.rgb = mix(col.rgb, vec3(1.0), 0.28);
		}
		if (st.r < 0.5) {
			col.rgb = mix(col.rgb, vec3(0.16, 0.14, 0.24), 0.72);
		}
		COLOR = col;
	}
}
