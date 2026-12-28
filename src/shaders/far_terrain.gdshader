shader_type spatial;
render_mode cull_back;
// The land beyond the detailed area, from Kartverket's terrain at 40 m.
// Real: the shape of the land. GENERATED: what covers it (forest on the
// hills, rock where it is steep or at the shore); there are no trees or
// houses out here, only their colour.

uniform sampler2D forest_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying float steep;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	steep = 1.0 - NORMAL.y;
}

void fragment() {
	vec2 uv = wpos.xz;
	float m = texture(macro, uv * 0.0021).r;
	float m2 = texture(macro, uv * 0.013 + 0.3).r;
	// canopy seen from afar: dark green, mottled by crowns and their shadows
	vec3 canopy = mix(vec3(0.035, 0.070, 0.030), vec3(0.085, 0.130, 0.050), m2) * mix(0.8, 1.15, m);
	vec3 field = vec3(0.16, 0.20, 0.08) * mix(0.85, 1.15, m2);
	vec3 col = mix(canopy, field, smoothstep(0.62, 0.72, m) * smoothstep(60.0, 20.0, wpos.y));
	vec3 rock = texture(rock_a, uv * 0.02).rgb * vec3(1.5, 1.2, 1.08);
	float r = max(smoothstep(0.10, 0.22, steep), smoothstep(2.5, 0.8, wpos.y));
	ALBEDO = mix(col, rock, r);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
