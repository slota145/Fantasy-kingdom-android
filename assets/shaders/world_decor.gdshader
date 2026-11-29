shader_type canvas_item;
// Terrain decorations of the world map, one MultiMesh over an atlas built at load (WorldMapView).
// Per instance: COLOR = atlas region (x, y, w, h in UV); CUSTOM = (province id, sway 0/1, phase, 0).
// Trees sway a little at the top; decorations of provinces under fog darken like the map does.

uniform sampler2D states : filter_nearest;   // per province: r = visible (same texture as the map shader)

varying float fog;

void vertex() {
	vec4 region = COLOR;
	UV = region.xy + UV * region.zw;
	float top = 1.0 - VERTEX.y;   // the quad is 0..1 (y down): 1 at the top of the sprite
	VERTEX.x += sin(TIME * 1.4 + INSTANCE_CUSTOM.z * 6.283) * INSTANCE_CUSTOM.y * top * top * 0.035;
	fog = texelFetch(states, ivec2(int(round(INSTANCE_CUSTOM.x)), 0), 0).r;
	COLOR = vec4(1.0);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (fog < 0.5) {
		c.rgb = mix(c.rgb, vec3(0.16, 0.14, 0.24), 0.72);
	}
	COLOR = c;
}
