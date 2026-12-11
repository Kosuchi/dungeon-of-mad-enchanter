shader_type spatial;
render_mode unshaded;

// Town street: the CC0 cobblestone from art/town/street.jpg, laid by world
// position so the stones keep their size whatever the road mesh, and darkened with
// distance so depth reads in the flat picture. The matching material is
// art/town/town_street_material.tres.

uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 1.0, 1.0);
uniform float metres_per_tile = 2.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz / metres_per_tile;
	vec3 color = texture(tex, uv).rgb * tint;
	float far = smoothstep(2.0, 12.0, distance(world_pos, INV_VIEW_MATRIX[3].xyz));
	ALBEDO = color * mix(1.0, 0.30, far);
}
