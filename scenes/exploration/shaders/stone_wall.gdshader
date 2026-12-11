shader_type spatial;
render_mode unshaded;

// Hewn stone wall: three courses of blocks, mortar lines, a bevelled face and
// grime. One box is one panel, so the pattern uses the mesh UV. The bottom of the
// wall is darker, which fakes a little light from above.

varying float wall_height;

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
	for (int i = 0; i < 4; i++) {
		value += amplitude * noise(p);
		p *= 2.0;
		amplitude *= 0.5;
	}
	return value;
}

void vertex() {
	wall_height = clamp(VERTEX.y + 0.5, 0.0, 1.0);
}

void fragment() {
	vec2 grid = vec2(UV.x * 2.0, UV.y * 3.0);
	float row = floor(grid.y);
	grid.x += mod(row, 2.0) * 0.5;
	vec2 cell = fract(grid);

	float mortar = 0.05;
	bool is_stone = cell.x > mortar && cell.x < 1.0 - mortar
		&& cell.y > mortar && cell.y < 1.0 - mortar;
	float edge = min(min(cell.x, 1.0 - cell.x), min(cell.y, 1.0 - cell.y));
	float bevel = smoothstep(0.0, 0.20, edge);
	float tone = hash(vec2(floor(grid.x) + row * 7.0, row));

	vec3 stone = mix(vec3(0.210, 0.198, 0.170), vec3(0.380, 0.360, 0.305), tone);
	stone *= mix(0.65, 1.0, bevel);
	vec3 grout = vec3(0.050, 0.046, 0.040);
	vec3 color = is_stone ? stone : grout;
	color *= 0.78 + 0.45 * fbm(UV * 9.0);
	color *= 0.55 + 0.45 * smoothstep(0.0, 0.6, wall_height);
	ALBEDO = color;
}
