shader_type spatial;
// Walls photographed from the road (Statens vegvesen Vegbilder, NLOD). The mask
// cuts away the sky above and beside the building, so the wall's outline is the
// real roof line. The photo already holds the day's sun and shade: matt surface.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D mask_tex : filter_linear;

void fragment() {
	vec3 c = texture(albedo_tex, UV).rgb;
	// The photo is already lit. Part of it is shown as it is, so a wall that was in
	// shade in the photo and is in shade in the game does not go dark twice.
	ALBEDO = c * 0.75;
	EMISSION = c * 0.22;
	ALPHA = texture(mask_tex, UV).r;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 0.92;
	SPECULAR = 0.15;
}
