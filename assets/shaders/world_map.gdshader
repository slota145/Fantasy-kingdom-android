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
uniform vec2 map_size;
uniform float border = 0.24;   // border band, fraction of a sub-cell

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
		COLOR = col;
	} else {
		// a little per-sub-cell grain so the cell grid does not show as 16 px squares
		float h = fract(sin(float(c.x) * 12.9898 + float(c.y) * 78.233) * 43758.5453);
		col.rgb *= 0.975 + 0.05 * h;
		vec4 ow = owner_of(id);
		vec4 st = texelFetch(states, ivec2(id, 0), 0);
		if (ow.a > 0.5) {
			col.rgb = mix(col.rgb, ow.rgb, 0.32);
		}
		// which neighbour does this fragment border (only inside the band next to that side)
		int n = id;
		if (f.x > 1.0 - border) { int q = spid(c + ivec2(1, 0)); if (q != id) { n = q; } }
		if (n == id && f.x < border) { int q = spid(c - ivec2(1, 0)); if (q != id) { n = q; } }
		if (n == id && f.y > 1.0 - border) { int q = spid(c + ivec2(0, 1)); if (q != id) { n = q; } }
		if (n == id && f.y < border) { int q = spid(c - ivec2(0, 1)); if (q != id) { n = q; } }
		if (n != id && n >= 0) {
			vec4 on = owner_of(n);
			bool realm_edge = ow.a > 0.5 && (on.a < 0.5 || distance(on.rgb, ow.rgb) > 0.01);
			col.rgb = realm_edge ? mix(col.rgb, ow.rgb * 0.85, 0.95) : col.rgb * 0.62;
		} else if (n == -1 && ow.a > 0.5 && (f.x > 1.0 - border || f.x < border || f.y > 1.0 - border || f.y < border)) {
			col.rgb = mix(col.rgb, ow.rgb * 0.85, 0.6);   // realm colour along its coast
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
