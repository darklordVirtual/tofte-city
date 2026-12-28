shader_type spatial;
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;
// One full-screen pass over the finished opaque scene, before tonemapping:
// moving cloud shadows (the world position of each pixel, from the depth
// buffer, looked up in drifting noise) and a lens vignette. GENERATED.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float cloud_strength = 0.3;
uniform float vignette = 0.22;
uniform vec2 wind = vec2(0.006, 0.0025);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	v.xyz /= v.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	float n = texture(noise_tex, world.xz * 0.0011 + TIME * wind).r;
	float n2 = texture(noise_tex, world.xz * 0.004 - TIME * wind * 1.7).r;
	float cloud = smoothstep(0.50, 0.68, n * 0.75 + n2 * 0.25);
	float shade = 1.0 - cloud_strength * cloud * step(0.0000001, depth) * smoothstep(9000.0, 3000.0, -v.z);
	vec2 q = SCREEN_UV - 0.5;
	float vig = 1.0 - vignette * smoothstep(0.35, 0.95, length(q) * 1.35);
	ALBEDO = vec3(shade * vig);
}
