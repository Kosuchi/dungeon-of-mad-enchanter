shader_type spatial;
render_mode unshaded;

// The stone arch around an open doorway. Same curve as the door itself, but the
// inside is dropped, so the party sees through the opening. `axis` and `centre`
// come from the wall that holds the door, as in door_arch.gdshader.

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

	float half_width = 0.38;
	float spring = 0.38;
	float x = (u - 0.5) / half_width;
	float y = (v - spring) / half_width;
	float edge = v > spring ? length(vec2(x, y)) : abs(x);

	if (edge < 1.0) {
		discard;
	}

	vec3 stone = vec3(0.200, 0.190, 0.165) * (0.75 + 0.5 * fbm(vec2(u * 8.0, v * 8.0)));
	float shadow = smoothstep(0.98, 1.25, edge);
	ALBEDO = stone * mix(0.30, 1.0, shadow);
}
