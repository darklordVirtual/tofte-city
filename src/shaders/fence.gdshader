shader_type spatial;
render_mode cull_disabled;
// Chain-link fence: a scanned wire mesh (ambientCG Fence003, CC0) with the
// gaps cut out by its opacity map. The vertex colour tints it (green for
// plastic-coated wire).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D opacity_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

void fragment() {
	if (texture(opacity_tex, UV).r < 0.4) {
		discard;
	}
	ALBEDO = texture(albedo_tex, UV).rgb * COLOR.rgb;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	ROUGHNESS = 0.5;
	METALLIC = 0.5;
}
