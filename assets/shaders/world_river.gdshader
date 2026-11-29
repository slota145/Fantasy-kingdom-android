shader_type canvas_item;
// Rivers on the world map: the water brightens and darkens a little in slow waves flowing along it
// (no hard glints: they read as broken pieces of river).

varying vec2 world;

void vertex() {
	world = VERTEX;
}

void fragment() {
	float w = sin(TIME * 1.2 - world.x * 0.045 - world.y * 0.035);
	COLOR.rgb *= 1.0 + 0.05 * w * step(0.5, COLOR.b);
}
