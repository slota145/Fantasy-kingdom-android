shader_type canvas_item;
// A ship in a naval battle: the owner's colour on the `team` key ramp (as team_key.gdshader), a white hit
// flash, and sinking: everything below `cut` (UV y of the waterline) is under water and not drawn; the sprite
// itself is moved down by NavalView while `sink` darkens it.
// Keep the key test in sync with team_key.gdshader / tools/scan_team_key.py.

uniform vec4 team_color : source_color = vec4(0.35, 0.6, 1.0, 1.0);
uniform float flash = 0.0;
uniform float sink = 0.0;
uniform float cut = 1.0;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);   // the frame's rect in the atlas (UV): cut is relative to it

vec3 rgb2hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float fy = (UV.y - region.y) / region.w;
	if (fy > cut) {
		tex.a = 0.0;
	}
	vec3 hsv = rgb2hsv(tex.rgb);
	if (hsv.x > 0.815 && hsv.x < 0.88 && hsv.y >= 0.5) {
		float v = hsv.z / 0.72;
		vec3 c = team_color.rgb * min(v, 1.0);
		c = mix(c, vec3(1.0), clamp((v - 1.0) * 0.9, 0.0, 0.45));
		tex.rgb = c;
	}
	tex.rgb = mix(tex.rgb, vec3(1.0), flash * 0.7);
	tex.rgb = mix(tex.rgb, vec3(0.12, 0.2, 0.35), sink * 0.6);
	COLOR = tex * COLOR;
}
