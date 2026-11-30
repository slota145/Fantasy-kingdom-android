shader_type canvas_item;
// Missiles on a 24x12 quad along +x (pixel art drawn from UV). INSTANCE_CUSTOM.xy = offset to the previous tick,
// .z = 0 arrow, 1 throwing axe, 2 ground shadow (an ellipse; COLOR.a = its opacity), 3 a lich's orb.
// .w = the thrower's ranged-damage upgrade tier 0..3 (technologies, Forge): arrows and axes burn.

uniform float interp = 1.0;
varying float v_kind;
varying float v_alpha;
varying float v_fire;

void vertex() {
	VERTEX += INSTANCE_CUSTOM.xy * (1.0 - interp);
	v_kind = INSTANCE_CUSTOM.z;
	v_alpha = COLOR.a;
	v_fire = INSTANCE_CUSTOM.w;
}

void fragment() {
	vec2 p = floor(vec2(UV.x * 24.0, UV.y * 12.0)) + 0.5;   // pixels
	vec4 c = vec4(0.0);
	if (v_kind > 7.5) {
		// cannon shell: a dark iron ball with a highlight
		vec2 q = p - vec2(15.0, 6.0);
		float r2 = dot(q, q);
		if (r2 < 16.0) { c = vec4(0.22, 0.2, 0.28, 1.0); }
		if (dot(q - vec2(-1.0, -1.5), q - vec2(-1.0, -1.5)) < 2.0) { c = vec4(0.6, 0.58, 0.66, 1.0); }
	} else if (v_kind > 6.5) {
		// bomb: a round black bomb with a glowing fuse
		vec2 q = p - vec2(12.0, 7.0);
		if (dot(q, q) < 12.0) { c = vec4(0.18, 0.16, 0.24, 1.0); }
		if (abs(p.x - 14.0) < 1.0 && p.y > 1.0 && p.y < 4.5) { c = vec4(1.0, 0.75, 0.3, 1.0); }
	} else if (v_kind > 5.5) {
		// musket ball: a tiny dark pellet with a short smoke streak
		vec2 q = p - vec2(16.0, 6.0);
		if (dot(q, q) < 3.0) { c = vec4(0.25, 0.22, 0.3, 1.0); }
		if (c.a == 0.0 && p.x > 7.0 && p.x < 15.0 && abs(p.y - 6.0) < 0.8) { c = vec4(0.85, 0.85, 0.9, 0.35); }
	} else if (v_kind > 4.5) {
		// fireball: a yellow core in orange flames with a red trail
		vec2 q = p - vec2(16.0, 6.0);
		float r2 = dot(q, q);
		if (r2 < 26.0) { c = vec4(1.0, 0.45, 0.1, 0.95); }
		if (r2 < 10.0) { c = vec4(1.0, 0.85, 0.3, 1.0); }
		if (c.a == 0.0 && p.x < 13.0 && p.x > 3.0 && abs(p.y - 6.0) < (p.x - 3.0) * 0.3) { c = vec4(0.9, 0.25, 0.1, 0.6); }
	} else if (v_kind > 3.5) {
		// breath: a puffy green poison cloud
		vec2 q = p - vec2(13.0, 6.0);
		float r = length(q * vec2(0.8, 1.2));
		if (r < 6.0) { c = vec4(0.55, 0.85, 0.32, 0.75); }
		if (r < 3.5) { c = vec4(0.78, 1.0, 0.5, 0.9); }
	} else if (v_kind > 2.5) {
		// orb: a green core in a violet glow with a short tail
		vec2 q = p - vec2(16.0, 6.0);
		float r2 = dot(q, q);
		if (r2 < 30.0) { c = vec4(0.55, 0.3, 0.85, 0.85); }
		if (r2 < 12.0) { c = vec4(0.5, 1.0, 0.62, 1.0); }
		if (r2 < 3.0) { c = vec4(0.92, 1.0, 0.92, 1.0); }
		if (c.a == 0.0 && p.x < 13.0 && p.x > 4.0 && abs(p.y - 6.0) < (p.x - 4.0) * 0.3) { c = vec4(0.55, 0.3, 0.85, 0.5); }
	} else if (v_kind > 1.5) {
		vec2 q = (UV - 0.5) * vec2(2.0, 2.0);
		if (dot(q, q) < 0.55) { c = vec4(0.12, 0.08, 0.2, v_alpha); }
	} else if (v_kind > 0.5) {
		// axe: a haft and a big crescent iron head with a bright edge
		if (abs(p.y - 6.0) < 1.2 && p.x > 3.0 && p.x < 17.0) { c = vec4(0.52, 0.32, 0.18, 1.0); }
		if (p.x > 13.0 && p.x < 20.0 && abs(p.y - 6.0) < 5.2 - (20.0 - p.x) * 0.25) { c = vec4(0.62, 0.64, 0.72, 1.0); }
		if (p.x > 18.5 && p.x < 20.5 && abs(p.y - 6.0) < 4.6) { c = vec4(0.92, 0.94, 1.0, 1.0); }
		if (c.a > 0.0 && (p.y < 1.0 || p.y > 11.0)) { c = vec4(0.0); }
	} else {
		if (abs(p.y - 6.0) < 1.0 && p.x > 3.0 && p.x < 19.0) { c = vec4(0.58, 0.38, 0.22, 1.0); }      // shaft
		if (p.x >= 18.0 && abs(p.y - 6.0) < 2.6 - (p.x - 18.0) * 0.45) { c = vec4(0.88, 0.92, 1.0, 1.0); } // head
		if (p.x < 6.0 && abs(p.y - 6.0) < 2.8 - p.x * 0.25) { c = vec4(0.95, 0.32, 0.3, 1.0); }           // fletching
		if (c.a > 0.0 && abs(p.y - 6.0) > 0.5 && abs(p.y - 6.0) < 1.0 && p.x > 6.0 && p.x < 18.0) { c.rgb *= 0.8; }
	}
	if (v_fire > 0.5 && v_kind < 1.5) {
		// upgraded missiles: a flickering flame on the head (arrow) or the blade (axe), longer with each tier
		float flick = 0.5 + 0.5 * sin(TIME * 23.0 + p.x * 1.7);
		vec2 q = p - vec2(v_kind > 0.5 ? 17.0 : 19.0, 6.0);
		float r = length(q * vec2(0.55, 1.0));
		float size = 1.6 + 0.6 * v_fire + flick * 0.6;
		if (r < size) {
			vec4 f = r < size * 0.5 ? vec4(1.0, 0.92, 0.45, 1.0) : vec4(1.0, 0.5, 0.15, 0.9);
			c = c.a > 0.0 ? vec4(mix(c.rgb, f.rgb, 0.6), 1.0) : f;
		} else if (c.a == 0.0 && v_kind < 0.5 && p.x > 19.0 - 4.0 * v_fire && p.x < 18.0 && abs(p.y - 6.0) < 1.2 + flick * 0.5) {
			c = vec4(1.0, 0.45, 0.12, 0.45);   // a short ember trail along the shaft
		}
	}
	COLOR = c;
}
