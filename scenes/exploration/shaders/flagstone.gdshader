shader_type spatial;
render_mode unshaded;

// Flagstone floor. The floor is one big plane, so this pattern uses world
// position: one slab per half cell, joints between slabs, and a dark far edge so
// depth reads in the flat picture.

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
	vec2 p = world_pos.xz * 2.0;
	vec2 index = floor(p);
	vec2 cell = fract(p);
	float joint = smoothstep(0.03, 0.09, min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y)));
	vec3 stone = mix(vec3(0.075, 0.068, 0.058), vec3(0.155, 0.140, 0.115), hash(index));
	stone *= mix(0.35, 1.0, joint);
	stone *= 0.75 + 0.45 * fbm(p * 4.0);
	float far = smoothstep(1.5, 9.0, distance(world_pos, INV_VIEW_MATRIX[3].xyz));
	ALBEDO = stone * mix(1.0, 0.22, far);
}
