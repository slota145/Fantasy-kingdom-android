shader_type canvas_item;
// Mass-battle units (one MultiMesh, see BattleRenderData for the instance layout).
// COLOR = (team, hop phase, hit flash, alpha); INSTANCE_CUSTOM = (prev dx, prev dy, atlas cell, flags).

uniform sampler2D atlas : filter_nearest;
uniform vec2 cell_uv = vec2(0.125, 0.25);   // one frame in UV
uniform float columns = 8.0;
uniform float interp = 1.0;                  // 0 = previous tick, 1 = current tick
uniform float hop_height = 4.0;
uniform float hop_speed = 11.0;
uniform vec2 texel = vec2(0.001, 0.0002);    // one atlas pixel in UV (for the team outline)
uniform vec4 team0_outline : source_color = vec4(0.35, 0.6, 1.0, 0.7);
uniform vec4 team1_outline : source_color = vec4(1.0, 0.3, 0.3, 0.7);
uniform vec2 prop_blight = vec2(0.0);   // x > 0: props wither (y < 0.75, undead wasteland) or char (demons' scorched earth)

varying vec4 v_data;
varying vec2 v_local;   // 0..1 inside the frame (for the upgrade glint)
varying vec2 v_upg;     // technology tiers 0..3: x = armour, y = damage

void vertex() {
	vec4 cu = INSTANCE_CUSTOM;
	float flags = cu.w;
	bool flip = mod(flags, 2.0) > 0.5;
	float moving = mod(floor(flags / 2.0 + 0.01), 2.0);
	float flying = mod(floor(flags / 4.0 + 0.01), 2.0);
	v_upg = vec2(mod(floor(flags / 8.0 + 0.01), 4.0), mod(floor(flags / 32.0 + 0.01), 4.0));
	v_local = UV;
	v_data = COLOR;
	// hop: the sprite bounces while walking (no walk cycle in battle); feet stay put at rest
	float hop = moving * abs(sin(TIME * hop_speed + COLOR.g * 6.2831)) * (1.0 - flying);
	float above_feet = clamp(-VERTEX.y / 40.0, 0.0, 1.0);
	VERTEX.y -= hop * hop_height * above_feet;
	// flyers: a slow hover bob of the body (the ground shadow, near the feet, stays)
	VERTEX.y -= flying * (1.0 + sin(TIME * 2.6 + COLOR.g * 6.2831)) * 1.5 * clamp(-VERTEX.y / 20.0, 0.0, 1.0);
	VERTEX += cu.xy * (1.0 - interp);
	vec2 uv = UV;
	if (flip) {
		uv.x = 1.0 - uv.x;
	}
	float cell = cu.z;
	vec2 c = vec2(mod(cell, columns), floor(cell / columns + 0.001));
	UV = (c + uv) * cell_uv;
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
	vec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
	return c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);
}

void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 rgb = t.rgb;
	if (v_data.r > 0.5 && v_data.r < 1.5) {
		// enemy team (Kingdom of Light units only): royal blue cloth -> crimson (steel stays steel: it is barely saturated)
		vec3 hsv = rgb2hsv(rgb);
		if (hsv.x > 0.55 && hsv.x < 0.72 && hsv.y > 0.45) {
			hsv.x = fract(hsv.x + 0.36);
			rgb = hsv2rgb(hsv);
		}
	}
	if (v_data.b >= 0.0) {
		rgb = mix(rgb, vec3(1.0), v_data.b * 0.8);   // hit flash
	} else if (v_data.b > -1.5) {
		rgb = mix(rgb, vec3(0.55, 1.0, 0.35), 0.35);   // poisoned
	} else if (v_data.b > -2.5) {
		rgb = mix(rgb, vec3(1.0, 0.55, 0.15), 0.4);    // burning
	} else if (v_data.b > -3.5) {
		rgb = mix(rgb, vec3(1.0, 0.5, 0.85), 0.4);     // charmed
	} else {
		rgb = mix(rgb, vec3(1.0, 0.85, 0.35), 0.3);    // runic shield
	}
	if (v_data.g < 0.0 && prop_blight.x > 0.5) {   // trees and bushes on the undead's / demons' land
		float lum = dot(rgb, vec3(0.3, 0.59, 0.11));
		rgb = prop_blight.y < 0.75 ? vec3(lum) * vec3(0.5, 0.48, 0.56) : vec3(lum) * vec3(0.48, 0.33, 0.3);
	}
	if (v_upg.x + v_upg.y > 0.5 && v_data.g >= 0.0 && t.a > 0.5) {
		// technology / Forge upgrades: a glint sweeping over metal (bright, barely saturated pixels) every few seconds;
		// cool white = armour, gold = sharper weapons; stronger with each tier
		vec3 hsv = rgb2hsv(t.rgb);
		if (hsv.y < 0.35 && hsv.z > 0.5) {
			vec2 px_n = cell_uv / texel;   // frame size in pixels
			vec2 q = floor(v_local * px_n) / px_n;
			float d = q.x * 0.8 + q.y * 0.6;
			float pos = fract(TIME * 0.32 + v_data.g) * 3.2 - 0.8;
			float band = 1.0 - smoothstep(0.03, 0.09, abs(d - pos));
			float k = 0.18 + 0.12 * max(v_upg.x, v_upg.y);
			vec3 glint = mix(vec3(0.92, 0.97, 1.0), vec3(1.0, 0.86, 0.45), v_upg.y / max(v_upg.x + v_upg.y, 1.0));
			rgb = mix(rgb, glint, band * k * smoothstep(0.5, 0.8, hsv.z) * 2.2);
		}
	}
	vec4 outc = vec4(rgb, t.a);
	// a thin team-coloured outline around soldiers (props and the gate have no team: COLOR.g < 0 marks them)
	if (t.a < 0.5 && v_data.g >= 0.0) {
		float n = texture(atlas, UV + vec2(texel.x, 0.0)).a + texture(atlas, UV - vec2(texel.x, 0.0)).a
				+ texture(atlas, UV + vec2(0.0, texel.y)).a + texture(atlas, UV - vec2(0.0, texel.y)).a;
		if (n > 0.5) {
			outc = v_data.r > 0.5 ? team1_outline : team0_outline;
		}
	}
	COLOR = vec4(outc.rgb, outc.a * v_data.a);
}
