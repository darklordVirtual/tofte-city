shader_type spatial;
render_mode cull_back;
// A scanned object lying in a surface (manhole cover): cut out by its opacity map.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D opacity_tex : filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : filter_linear_mipmap;

void vertex() {
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (texture(opacity_tex, UV).r < 0.5) {
		discard;
	}
	ALBEDO = texture(albedo_tex, UV).rgb * COLOR.rgb;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = texture(rough_tex, UV).g;
	METALLIC = 0.7;
}
