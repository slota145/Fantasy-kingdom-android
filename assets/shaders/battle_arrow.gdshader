shader_type canvas_item;
// Arrows: a thin quad along +x, shaft + head + fletching drawn from UV. INSTANCE_CUSTOM.xy = offset to the previous tick.

uniform float interp = 1.0;

void vertex() {
	VERTEX += INSTANCE_CUSTOM.xy * (1.0 - interp);
}

void fragment() {
	vec3 shaft = vec3(0.55, 0.36, 0.2);
	vec3 head = vec3(0.86, 0.9, 1.0);
	vec3 fletch = vec3(0.92, 0.3, 0.28);
	vec3 c = UV.x > 0.78 ? head : (UV.x < 0.2 ? fletch : shaft);
	COLOR = vec4(c, 1.0);
}
