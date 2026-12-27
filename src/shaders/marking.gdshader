shader_type spatial;
render_mode cull_back;
// Road paint. GENERATED wear: paint is thinner in patches and has chipped away
// in places, so the asphalt shows through. The colour is in the vertex colour.

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float wear = 0.30;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz;
	float n = texture(noise_tex, uv * 0.45).r * 0.55 + texture(noise_tex, uv * 2.3 + 0.2).r * 0.45;
	float big = texture(noise_tex, uv * 0.05 + 0.6).r;
	if (n < wear * (0.5 + big)) {
		discard;
	}
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = paint * mix(0.62, 0.92, smoothstep(0.3, 0.8, n));
	ROUGHNESS = 0.7;
	SPECULAR = 0.3;
}
