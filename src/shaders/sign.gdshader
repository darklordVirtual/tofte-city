shader_type spatial;
render_mode cull_disabled;
// Road sign plate. The front shows the official face from the atlas
// (assets/signs/atlas.png); the back is bare galvanised sheet. The shape is cut
// from the face's alpha.

uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;

void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) {
		discard;
	}
	if (FRONT_FACING) {
		ALBEDO = t.rgb * 0.92;
		ROUGHNESS = 0.35;   // retroreflective sheeting is fairly glossy
		SPECULAR = 0.5;
	} else {
		ALBEDO = vec3(0.50, 0.52, 0.53);
		ROUGHNESS = 0.55;
		METALLIC = 0.6;
	}
}
