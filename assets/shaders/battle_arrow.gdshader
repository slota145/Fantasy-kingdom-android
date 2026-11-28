shader_type canvas_item;
// Missiles on a 14x8 quad along +x. INSTANCE_CUSTOM.xy = offset to the previous tick, .z = 1 for a throwing axe.

uniform float interp = 1.0;
varying float v_axe;

void vertex() {
	VERTEX += INSTANCE_CUSTOM.xy * (1.0 - interp);
	v_axe = INSTANCE_CUSTOM.z;
}

void fragment() {
	vec2 p = vec2(UV.x * 14.0, UV.y * 8.0);   // pixels
	vec4 c = vec4(0.0);
	if (v_axe > 0.5) {
		// short haft + a crescent iron head at the front
		if (abs(p.y - 4.0) < 1.0 && p.x > 2.0 && p.x < 11.0) { c = vec4(0.5, 0.32, 0.18, 1.0); }
		if (p.x > 8.5 && p.x < 12.5 && abs(p.y - 4.0) < 3.6) { c = vec4(0.72, 0.74, 0.8, 1.0); }
	} else {
		if (abs(p.y - 4.0) < 0.75) { c = vec4(0.55, 0.36, 0.2, 1.0); }                                   // shaft
		if (p.x > 11.0 && abs(p.y - 4.0) < 1.5 - (p.x - 11.0) * 0.5) { c = vec4(0.86, 0.9, 1.0, 1.0); }  // head
		if (p.x < 3.0 && abs(p.y - 4.0) < 1.6) { c = vec4(0.92, 0.3, 0.28, 1.0); }                        // fletching
	}
	COLOR = c;
}
