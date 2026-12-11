shader_type spatial;
render_mode unshaded;

// Wooden door with an arched top, set in a stone doorway. The arch is drawn, not
// built: inside the arch curve is planked wood with two iron bands, outside it is
// the stone around the opening.
//
// The door reads its place from the world, not from the mesh UV: a box face can
// be flipped or cut short. `axis` says which way the door spans, and `centre` is
// the middle of the doorway on that axis.

uniform int axis = 0;
uniform float centre = 0.0;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 3; i++) {
		value += amplitude * noise(p);
		p *= 2.0;
		amplitude *= 0.5;
	}
	return value;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float along = axis == 0 ? world_pos.x : world_pos.z;
	float u = along - (centre - 0.5);
	float v = clamp(world_pos.y, 0.0, 1.0);

	// Arch: half width 0.38 of the panel, spring line at 0.38, round top above it.
	float half_width = 0.38;
	float spring = 0.38;
	float x = (u - 0.5) / half_width;
	float y = (v - spring) / half_width;
	float edge = v > spring ? length(vec2(x, y)) : abs(x);
	bool leaf = edge < 1.0 && v > 0.02;

	// Vertical planks with a dark seam between them.
	float plank = fract(u * 5.0);
	float seam = smoothstep(0.0, 0.05, min(plank, 1.0 - plank));
	vec3 wood = mix(vec3(0.090, 0.045, 0.020), vec3(0.210, 0.115, 0.045),
		0.35 + 0.65 * fbm(vec2(u * 14.0, v * 3.0)));
	wood *= mix(0.45, 1.0, seam);

	// Two iron bands across the door.
	float band = max(
		smoothstep(0.03, 0.0, abs(v - 0.20)),
		smoothstep(0.03, 0.0, abs(v - 0.58))
	);
	vec3 iron = vec3(0.10, 0.11, 0.12) * (0.7 + 0.5 * fbm(vec2(u * 30.0, v * 30.0)));
	vec3 leaf_color = mix(wood, iron, band);

	// Stone around the opening, with a dark shadow line right at the arch.
	vec3 stone = vec3(0.200, 0.190, 0.165) * (0.75 + 0.5 * fbm(vec2(u * 8.0, v * 8.0)));
	float shadow = smoothstep(0.98, 1.25, edge);
	vec3 frame = stone * mix(0.30, 1.0, shadow);

	ALBEDO = leaf ? leaf_color : frame;
}
