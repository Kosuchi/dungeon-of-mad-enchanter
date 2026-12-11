shader_type spatial;
render_mode unshaded;

// Town building wall: a CC0 plaster texture (art/town/wall.jpg), tiled over the
// face, with the same soft darkening near the ground as the dungeon stone, so the
// street reads as lit from above. The texture comes in as `tex`; the matching
// material is art/town/town_wall_material.tres.

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform vec2 tiles = vec2(1.5, 1.0);

varying float wall_height;

void vertex() {
	wall_height = clamp(VERTEX.y + 0.5, 0.0, 1.0);
}

void fragment() {
	vec3 color = texture(tex, UV * tiles).rgb * tint;
	color *= 0.62 + 0.38 * smoothstep(0.0, 0.55, wall_height);
	ALBEDO = color;
}
