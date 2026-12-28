shader_type spatial;
// Walls photographed from the road (Statens vegvesen Vegbilder, NLOD). The mask
// cuts away the sky above and beside the building, so the wall's outline is the
// real roof line. The photo already holds the day's sun and shade: matt surface.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mask_tex : filter_linear;

// Vertex colour: red 0 marks glass (a pane set back in its opening: smooth and
// reflecting, the photo of what is behind it kept); green shades reveals.
void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb * COLOR.g;
	float glassy = 1.0 - COLOR.r;
	// The photo is already lit. Part of it is shown as it is, so a wall that was in
	// shade in the photo and is in shade in the game does not go dark twice.
	ALBEDO = c * mix(0.75, 0.55, glassy);
	EMISSION = c * mix(0.22, 0.10, glassy);
	ALPHA = texture(mask_tex, UV).r;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = mix(0.92, 0.25, glassy);
	SPECULAR = mix(0.15, 0.35, glassy);
}
