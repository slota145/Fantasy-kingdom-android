shader_type canvas_item;
// Strategic map in one pass. Textures (all nearest, read with texelFetch):
//   base   — terrain colour per cell (static), ids — province id + 1 per cell (R + G*256, 0 = water),
//   owners — per province: rgb owner colour, a = 1 when owned,
//   states — per province: r = visible (fog), g = move target, b = selected.
//   zones  — sea zone id + 1 per cell (R + G*256, 0 = land), sea_states — per zone: r = visible, g = target, b = selected.
// Smooth borders: `smooth_ids` holds the province of every 4x4 px texel, made once by province_smooth.gdshader;
// WorldMapView reads the same image back for taps and decorations.

uniform sampler2D base : filter_nearest;
uniform sampler2D ids : filter_nearest;
uniform sampler2D owners : filter_nearest;
uniform sampler2D states : filter_nearest;
uniform sampler2D land : filter_linear;      // terrain colour per cell, spread 1 cell into the sea: smooth blends
uniform sampler2D river_pairs : filter_nearest;   // N x N: r = 1 where a river separates provinces (x, y)
uniform sampler2D smooth_ids : filter_nearest;   // SUB texels per cell: province id + 1 in r + g * 256 (0 = sea)
uniform sampler2D patterns : filter_nearest; // per province: r = ground pattern id / 255
uniform sampler2D zones : filter_nearest;
uniform sampler2D sea_states : filter_nearest;
uniform sampler2D blight : filter_nearest;   // per province: r = how far the land has turned, g = 0.5 wasteland / 1 scorched
uniform vec2 map_size;

int pid(ivec2 c) {
	if (c.x < 0 || c.y < 0 || c.x >= int(map_size.x) || c.y >= int(map_size.y)) {
		return -1;
	}
	vec4 v = texelFetch(ids, c, 0);
	return int(round(v.r * 255.0)) + int(round(v.g * 255.0)) * 256 - 1;
}

int zid(ivec2 c) {   // sea zone of a cell (-1 = land or off the map)
	if (c.x < 0 || c.y < 0 || c.x >= int(map_size.x) || c.y >= int(map_size.y)) {
		return -1;
	}
	vec4 v = texelFetch(zones, c, 0);
	return int(round(v.r * 255.0)) + int(round(v.g * 255.0)) * 256 - 1;
}

const float SUB = 4.0;

int sid(vec2 s) {   // province at texel position s of the smooth map (-1 = sea)
	ivec2 c = ivec2(floor(s));
	if (c.x < 0 || c.y < 0 || c.x >= int(map_size.x * SUB) || c.y >= int(map_size.y * SUB)) {
		return -1;
	}
	vec4 v = texelFetch(smooth_ids, c, 0);
	return int(round(v.r * 255.0)) + int(round(v.g * 255.0)) * 256 - 1;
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
	} else if (g == 6) {      // desert: a field of dunes — long bent crests, a lit windward slope rising to a
		// bright crest, then a short steep shadowed lee side; small wind ripples on top
		vec2 q = w + vec2(vnoise(w, 90.0), vnoise(w + 300.0, 90.0)) * 70.0;
		float d = fract((q.y * 0.85 + q.x * 0.4 + vnoise(w, 160.0) * 60.0) / 46.0);
		if (d > 0.86) { col *= 0.84; }               // lee side in shadow
		else if (d > 0.82) { col = mix(col, vec3(1.0, 0.96, 0.82), 0.45); }   // crest
		else if (d > 0.5) { col *= 1.04; }           // upper windward slope, in the sun
		float r = fract((w.y * 0.8 + w.x * 0.3 + vnoise(w, 40.0) * 16.0) / 6.0);
		if (r < 0.14 && d < 0.8) { col *= 0.95; }
		if (h2 > 0.99) { col *= 0.85; }
	} else if (g == 7) {      // swamp: murky pools with a light rim, dark tussocks
		float pool = vnoise(w, 24.0);
		if (pool > 0.7) { col = vec3(0.33, 0.45, 0.43); }
		else if (pool > 0.66) { col = mix(col, vec3(0.62, 0.7, 0.55), 0.5); }
		else if (h2 > 0.9) { col *= 0.84; }
	}
	return col;
}

// The undead's barren black-grey wasteland and the demons' scorched earth, spreading in patches as it grows.
vec3 blighted(vec3 col, vec4 bl, vec2 w) {
	float spread = vnoise(w, 40.0) * 0.8 + vnoise(w, 13.0) * 0.2;
	float edge = bl.r * 1.2 - 0.1 - spread;
	if (edge < 0.0) {
		return col;
	}
	float lum = dot(col, vec3(0.3, 0.59, 0.11));
	float hh = hash(floor(w / 2.0));
	vec3 o;
	if (bl.g < 0.75) {   // wasteland: ash-grey dust, violet shade, cracks, bleached bones
		o = mix(vec3(lum) * vec3(0.5, 0.49, 0.55), vec3(0.2, 0.19, 0.25), 0.55);
		if (vnoise(w + 90.0, 30.0) > 0.68) { o *= 0.82; }
		if (abs(vnoise(w, 20.0) - 0.5) < 0.028) { o *= 0.58; }
		if (hh > 0.993) { o = vec3(0.9, 0.88, 0.82); }
	} else {             // scorched: charred earth, glowing ember cracks, ash drifts
		o = mix(vec3(0.3, 0.19, 0.17), vec3(lum) * vec3(0.5, 0.37, 0.33), 0.35);
		float cr = abs(vnoise(w, 18.0) - 0.5);
		if (cr < 0.022) {
			o = mix(vec3(1.0, 0.42, 0.14), vec3(1.0, 0.78, 0.32), 0.5 + 0.5 * sin(TIME * 2.0 + w.x * 0.05 + w.y * 0.03));
		} else if (cr < 0.04) {
			o = vec3(0.55, 0.2, 0.14);
		} else if (vnoise(w + 40.0, 26.0) > 0.72) {
			o = mix(o, vec3(0.55, 0.52, 0.56), 0.45);
		}
	}
	return mix(col, o, edge < 0.04 ? 0.5 : 1.0);
}

vec4 owner_of(int id) {
	return id < 0 ? vec4(0.0) : texelFetch(owners, ivec2(id, 0), 0);
}

bool other_realm(int id, vec4 ow, int q) {
	if (q == id) {
		return false;
	}
	vec4 o = owner_of(q);
	return q < 0 || o.a < 0.5 || distance(o.rgb, ow.rgb) > 0.01;
}

void fragment() {
	vec2 pc = UV * map_size;   // position in cells
	vec2 s = pc * SUB;         // position in smooth-map texels (4 px)
	int id = sid(s);
	ivec2 c = ivec2(floor(pc * 2.0));
	if (id < 0) {
		vec4 col = texelFetch(base, ivec2(floor(pc)), 0);
		if (pid(ivec2(floor(pc))) >= 0) { col = vec4(0.49, 0.78, 0.92, 1.0); }   // a land corner smoothed off: shallow sea
		float w = sin(TIME * 0.8 + float(c.x) * 0.22 + float(c.y) * 0.15) * sin(TIME * 0.5 + float(c.y) * 0.25);
		col.rgb += vec3(0.025, 0.03, 0.04) * step(0.6, w);
		col.a = 1.0;
		// sea zones: a faint dashed line where two zones meet, highlights, fog
		ivec2 cc = ivec2(floor(pc));
		int z = zid(cc);
		if (z < 0) {   // a land corner smoothed into the sea: take a neighbouring cell's zone
			z = max(max(zid(cc + ivec2(1, 0)), zid(cc - ivec2(1, 0))), max(zid(cc + ivec2(0, 1)), zid(cc - ivec2(0, 1))));
		}
		if (z >= 0) {
			const float ZE = 0.09;   // 1.5 px
			int o = -1;
			int q = zid(ivec2(floor(pc + vec2(ZE, 0.0)))); if (q >= 0 && q != z) { o = q; }
			q = zid(ivec2(floor(pc - vec2(ZE, 0.0)))); if (q >= 0 && q != z) { o = q; }
			q = zid(ivec2(floor(pc + vec2(0.0, ZE)))); if (q >= 0 && q != z) { o = q; }
			q = zid(ivec2(floor(pc - vec2(0.0, ZE)))); if (q >= 0 && q != z) { o = q; }
			vec2 wp = floor(pc * 16.0);
			if (o >= 0 && fract((wp.x + wp.y) / 10.0) < 0.6) {
				col.rgb = mix(col.rgb, vec3(0.92, 0.97, 1.0), 0.3);
			}
			vec4 zs = texelFetch(sea_states, ivec2(z, 0), 0);
			if (zs.r < 0.5) {   // fog first: a reachable zone still lights up through it
				col.rgb = mix(col.rgb, vec3(0.16, 0.14, 0.24), 0.5);
			}
			if (zs.g > 0.5) {
				col.rgb = mix(col.rgb, vec3(1.0, 0.93, 0.45), 0.26 + 0.1 * sin(TIME * 5.0));
			}
			if (zs.b > 0.5) {
				col.rgb = mix(col.rgb, vec3(1.0), 0.22);
			}
		}
		COLOR = col;
	} else {
	int g = int(round(texelFetch(patterns, ivec2(id, 0), 0).r * 255.0));
	vec4 col = vec4(ground(texture(land, UV).rgb, g, floor(pc * 16.0)), 1.0);
	vec4 bl = texelFetch(blight, ivec2(id, 0), 0);
	if (bl.r > 0.0) {
		col.rgb = blighted(col.rgb, bl, floor(pc * 16.0));
	}
	vec4 ow = owner_of(id);
	vec4 st = texelFetch(states, ivec2(id, 0), 0);
	// the edge: a neighbour 1.4 px away belonging to another province
	int n = id;
	const float EO = 0.35;
	int q = sid(s + vec2(EO, 0.0)); if (q != id) { n = q; }
	q = sid(s - vec2(EO, 0.0)); if (q != id) { n = q; }
	q = sid(s + vec2(0.0, EO)); if (q != id) { n = q; }
	q = sid(s - vec2(0.0, EO)); if (q != id) { n = q; }
	if (ow.a > 0.5) {
		col.rgb = mix(col.rgb, ow.rgb, 0.1);   // a light wash: the ground stays the ground
		int other = 0;   // how much of a 7 px ring belongs to another realm (or the sea): the realm's edge is near
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.7854;
			other += other_realm(id, ow, sid(s + vec2(cos(a), sin(a)) * 1.75)) ? 1 : 0;
		}
		if (n != id && other_realm(id, ow, n)) {
			col.rgb = ow.rgb * 0.55;   // dark rim on the realm's edge
		} else if (other > 0) {
			col.rgb = mix(col.rgb, ow.rgb, clamp(0.3 + float(other) * 0.12, 0.3, 0.8));   // bright band inside it
		} else if (n != id && n >= 0 && texelFetch(river_pairs, ivec2(id, n), 0).r < 0.5) {
			col.rgb *= 0.58;
		}
	} else if (n != id && n >= 0 && texelFetch(river_pairs, ivec2(id, n), 0).r < 0.5) {
		col.rgb *= 0.58;   // a thin line between provinces (none where a river is the border)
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
