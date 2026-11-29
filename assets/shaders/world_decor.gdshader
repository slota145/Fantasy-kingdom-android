shader_type canvas_item;
// Terrain decorations of the world map, one MultiMesh over an atlas built at load (WorldMapView).
// Per instance: COLOR = atlas region (x, y, w, h in UV);
// CUSTOM = (province id, sway + 2 * shadow + 4 * elven woods, phase 0..1, pivot v (0..1 in the frame) + 2 * mirrored).
// Elven woods trees show only in provinces whose states.a is 0 (owned by the wood elves: race perk).
// Trees sway a little at the top; a soft contact shadow sits under solid objects; a small brightness jitter and
// mirroring make neighbours differ; decorations of provinces under fog darken like the map does.

uniform sampler2D states : filter_nearest;   // per province: r = visible, a = 0: elven woods (as the map shader)
uniform sampler2D blight : filter_nearest;   // per province: r = amount, g = 0.5 wasteland / 1 scorched (as the map)

varying float fog;
varying vec2 local;   // 0..1 inside the frame
varying float tint;
varying float shadow;
varying float pivot_v;
varying float dead;   // 0 = alive, 1 = withered (wasteland), 2 = charred (scorched earth)

void vertex() {
	vec4 region = COLOR;
	local = UV;
	float flip = step(2.0, INSTANCE_CUSTOM.w);
	pivot_v = INSTANCE_CUSTOM.w - 2.0 * flip;
	vec2 uv = vec2(mix(UV.x, 1.0 - UV.x, flip), UV.y);
	UV = region.xy + uv * region.zw;
	float sway = mod(INSTANCE_CUSTOM.y, 2.0);
	shadow = step(2.0, mod(INSTANCE_CUSTOM.y, 4.0));
	float woods = step(4.0, INSTANCE_CUSTOM.y);
	float top = clamp(pivot_v - VERTEX.y, 0.0, 1.0);   // the quad is 0..1 (y down): grows towards the top
	VERTEX.x += sin(TIME * 1.4 + INSTANCE_CUSTOM.z * 6.283) * sway * top * top * 0.04;
	tint = 0.94 + 0.12 * INSTANCE_CUSTOM.z;
	vec4 st = texelFetch(states, ivec2(int(round(INSTANCE_CUSTOM.x)), 0), 0);
	fog = st.r;
	vec4 bl = texelFetch(blight, ivec2(int(round(INSTANCE_CUSTOM.x)), 0), 0);
	dead = INSTANCE_CUSTOM.z < bl.r * 1.1 - 0.05 ? (bl.g < 0.75 ? 1.0 : 2.0) : 0.0;
	if (woods > 0.5 && st.a > 0.5) {
		VERTEX = vec2(0.0);   // elven woods of a province the elves do not hold: collapsed away
	}
	COLOR = vec4(1.0);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.rgb *= tint;
	if (dead > 0.5 && c.a > 0.5) {
		float lum = dot(c.rgb, vec3(0.3, 0.59, 0.11));
		c.rgb = dead < 1.5 ? vec3(lum) * vec3(0.42, 0.4, 0.47) : vec3(lum) * vec3(0.46, 0.32, 0.29);
	}
	if (c.a < 0.5 && shadow > 0.5) {
		vec2 d = (local - vec2(0.5, pivot_v - 0.015)) / vec2(0.3, 0.075);
		c = dot(d, d) < 1.0 ? vec4(0.2, 0.12, 0.3, 0.26) : vec4(0.0);
	}
	if (fog < 0.5) {
		c.rgb = mix(c.rgb, vec3(0.16, 0.14, 0.24), 0.72);
	}
	COLOR = c;
}
