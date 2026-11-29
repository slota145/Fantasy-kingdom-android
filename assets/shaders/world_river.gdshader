shader_type canvas_item;
// Rivers on the world map: a slow travelling glint along the water (the line is drawn in world coordinates).

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	float w = sin(TIME * 1.6 - world.x * 0.07 - world.y * 0.05) * sin(TIME * 0.9 + world.y * 0.09);
	COLOR.rgb += vec3(0.10, 0.12, 0.14) * step(0.72, w) * step(0.5, COLOR.b);
}
