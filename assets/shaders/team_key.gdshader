shader_type canvas_item;
// Repaints the faction-colour key (the `team` ramp of the fairytale palette: saturated magenta, hue 0.815-0.88)
// to the owner's colour, keeping the ramp's shading. Used by town markers on the world map and in the city screen.
// Keep in sync with tools/scan_team_key.py.

uniform vec4 team_color : source_color = vec4(0.75, 0.75, 0.78, 1.0);

vec3 rgb2hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

varying vec4 modulate;   // in fragment() COLOR already includes the texture, so keep the plain modulate here

void vertex() {
	modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 hsv = rgb2hsv(tex.rgb);
	if (hsv.x > 0.815 && hsv.x < 0.88 && hsv.y >= 0.5) {
		// The key ramp's mid tone (value 0.72) maps to the team colour; darker tones darken it, lighter ones lighten.
		float v = hsv.z / 0.72;
		vec3 c = team_color.rgb * min(v, 1.0);
		c = mix(c, vec3(1.0), clamp((v - 1.0) * 0.9, 0.0, 0.45));
		tex.rgb = c;
	}
	COLOR = tex * modulate;
}
