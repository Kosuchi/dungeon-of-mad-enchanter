shader_type spatial;
render_mode unshaded;

// Town door: the CC0 door from art/town/door.jpg, darkened at the frame edge and
// at the bottom, so the leaf sits inside its opening. The matching material is
// art/town/town_door_material.tres.

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);

void fragment() {
	vec2 uv = UV;
	vec3 color = texture(tex, uv).rgb * tint;
	float edge = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	color *= 0.55 + 0.45 * smoothstep(0.0, 0.08, edge);
	color *= 0.70 + 0.30 * smoothstep(0.0, 0.25, uv.y);
	ALBEDO = color;
}
