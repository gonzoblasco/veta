shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, blend_mix;

// Fog of war overlay.
//
// The mask is a 64x64 texture over the 120 m map: alpha 0 = visible, 0.62 =
// explored, 1.0 = unexplored. Bilinear sampling plus the smoothsteps below turn
// each cell edge into a soft fog front instead of a staircase, and a little
// value noise keeps the veil from looking like a flat plane.
//
// The plane is drawn over the whole visual apron, so the world-space UVs are
// clamped: outside the map the border cell's value wins and the apron stays
// fogged with the rest.

uniform sampler2D fog_mask : filter_linear, repeat_disable;
uniform vec3 unexplored_color : source_color = vec3(0.063, 0.071, 0.086);
uniform vec3 explored_color : source_color = vec3(0.22, 0.26, 0.30);
uniform float alpha_explored = 0.92;
uniform float alpha_unexplored = 0.995;
uniform float map_size = 120.0;
uniform float noise_strength = 0.003;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = clamp((world_pos.xz + vec2(map_size * 0.5)) / map_size, 0.0, 1.0);
	float level = texture(fog_mask, uv).a;

	// Front: visible -> veil across roughly one cell, so the 1.875 m grid reads
	// as fog and not as a jagged diamond.
	float veil = smoothstep(0.03, 0.45, level);
	// Depth: explored slate -> unexplored near-black.
	float depth = smoothstep(0.62, 0.95, level);

	// Noise rides on the colour, never on the opacity: at alpha 0.99 a 1% alpha
	// wobble is a 10x change in how much ground shows through, which reads as
	// static instead of texture.
	float n = value_noise(world_pos.xz * 0.18) - 0.5;
	ALBEDO = mix(explored_color, unexplored_color, depth) + vec3(n * noise_strength);
	ALPHA = veil * mix(alpha_explored, alpha_unexplored, depth);
}
