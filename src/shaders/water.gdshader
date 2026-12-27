shader_type spatial;
render_mode cull_back, depth_draw_never, specular_schlick_ggx;
// Fjord water: colour and opacity from the depth of water in front of the
// seabed, moving normals, fresnel sky reflection, foam where it gets shallow.

uniform sampler2D depth_tex : hint_depth_texture, filter_linear, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D wave_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 shallow : source_color = vec3(0.20, 0.46, 0.38);
uniform vec3 deep : source_color = vec3(0.02, 0.11, 0.20);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz;
	vec3 na = texture(wave_a, uv * 0.045 + TIME * vec2(0.010, 0.006)).rgb;
	vec3 nb = texture(wave_b, uv * 0.13 - TIME * vec2(0.012, 0.016)).rgb;
	vec3 nm = normalize(mix(na, nb, 0.5) * 2.0 - 1.0);
	NORMAL_MAP = nm * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.55;

	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	v.xyz /= v.w;
	float through = max(VERTEX.z - v.z, 0.0);                 // metres of water along the view ray
	float t = 1.0 - exp(-through * 0.30);

	vec2 ruv = SCREEN_UV + nm.xy * 0.012 * clamp(through, 0.0, 1.0);
	vec3 behind = texture(screen_tex, ruv).rgb;
	vec3 body = mix(shallow, deep, smoothstep(0.0, 1.0, t));
	vec3 col = mix(behind * mix(vec3(1.0), shallow * 2.2, clamp(through * 0.6, 0.0, 1.0)), body, clamp(t * 1.15, 0.0, 0.97));

	float f = texture(foam_noise, uv * 0.35 + TIME * vec2(0.02, 0.015)).r;
	float foam = smoothstep(0.55, 0.0, through) * smoothstep(0.35, 0.65, f + (0.4 - through) * 0.6);
	col = mix(col, vec3(0.92, 0.95, 0.95), foam * 0.8);

	ALBEDO = col;
	ROUGHNESS = mix(0.05, 0.5, foam);
	METALLIC = 0.0;
	SPECULAR = 0.7;
}
