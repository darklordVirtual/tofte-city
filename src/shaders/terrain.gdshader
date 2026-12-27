shader_type spatial;
// Ground: four scanned materials blended by weights the world build stores
// in the vertex colour (r rock, g sand, b forest floor, a road verge).
// Each is sampled at two scales to hide the tiling.

uniform sampler2D grass_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;
// The granite at Tofte is pink-red (Drammen granite); the scan is grey.
uniform vec3 rock_tint : source_color = vec3(1.50, 1.20, 1.08);

varying vec3 wpos;
varying vec4 w;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w = COLOR;
	TANGENT = normalize(cross(vec3(0.0, 0.0, 1.0), NORMAL));
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

vec3 two_scale(sampler2D t, vec2 uv, float s) {
	return mix(texture(t, uv * s).rgb, texture(t, uv * s * 0.137 + 0.31).rgb, 0.45);
}

void fragment() {
	vec2 uv = wpos.xz;
	float m = texture(macro, uv * 0.004).r;
	float m2 = texture(macro, uv * 0.021 + 0.4).r;
	vec3 grass = two_scale(grass_a, uv, 0.28);
	grass = mix(vec3(dot(grass, vec3(0.3, 0.6, 0.1))), grass, 0.78);   // the scan is too saturated
	grass *= mix(vec3(0.62, 0.70, 0.50), vec3(0.92, 0.90, 0.70), m);   // patchy lawn and meadow
	grass = mix(grass, grass * vec3(1.20, 1.08, 0.72), smoothstep(0.55, 0.8, m2) * 0.5);
	vec3 rock = two_scale(rock_a, uv, 0.16) * rock_tint;
	vec3 sand = two_scale(sand_a, uv, 0.30);
	vec3 forest = two_scale(forest_a, uv, 0.25) * vec3(0.80, 0.82, 0.70);
	vec3 gravel = two_scale(gravel_a, uv, 0.30) * vec3(0.9, 0.86, 0.8);

	float rw = smoothstep(0.30, 0.62, w.r + (m2 - 0.5) * 0.35 * step(0.01, w.r));   // sharp edge between rock and turf
	vec3 col = mix(grass, forest, w.b * clamp(0.55 + m2 * 0.6, 0.0, 1.0));
	col = mix(col, gravel, smoothstep(0.80, 1.0, w.a) * 0.55);
	col = mix(col, sand, w.g);
	col = mix(col, rock, rw);
	ALBEDO = col;

	vec3 n = mix(texture(grass_n, uv * 0.28).rgb, texture(forest_n, uv * 0.25).rgb, w.b);
	n = mix(n, texture(sand_n, uv * 0.30).rgb, w.g);
	n = mix(n, texture(rock_n, uv * 0.16).rgb, rw);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(0.95, 0.78, rw);
	SPECULAR = 0.25;
}
