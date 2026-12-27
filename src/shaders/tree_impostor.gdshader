shader_type spatial;
// shadows_disabled: the cards would otherwise shadow each other in hard
// rectangles. Trees still cast shadows; they just do not receive any.
render_mode cull_disabled, depth_draw_opaque, shadows_disabled;
// Tree impostor cards. Lighting uses a soft "ball of foliage" normal mixed
// with the baked per-pixel normal, so the crossed cards do not shade as planes.
// A card seen edge-on is dissolved; the flat card only shows from above.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_disable;
uniform float detail = 0.12;

varying vec3 w_pos;
varying vec3 w_n;
varying vec3 w_t;
varying vec3 w_ball;
varying float is_top;

void vertex() {
	mat3 m = mat3(MODEL_MATRIX);
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_n = normalize(m * NORMAL);
	w_t = normalize(m * TANGENT);
	w_ball = normalize(m * (VERTEX - vec3(0.0, 0.45, 0.0)) + vec3(0.0, 0.6, 0.0) * length(m[1]));
	is_top = UV2.x;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - w_pos);
	vec3 n = normalize(w_n);
	float side = dot(to_eye, n);
	float facing = abs(side);
	float show = is_top > 0.5 ? smoothstep(0.45, 0.80, facing) : smoothstep(0.30, 0.55, facing);
	float dist = distance(CAMERA_POSITION_WORLD, w_pos);
	ALPHA = tex.a * show;
	// mipmaps thin the foliage out with distance; a lower threshold keeps the volume
	ALPHA_SCISSOR_THRESHOLD = mix(0.38, 0.14, smoothstep(25.0, 160.0, dist));

	vec2 xy = texture(normal_tex, UV).rg * 2.0 - 1.0;
	float z = sqrt(max(0.0, 1.0 - dot(xy, xy)));
	vec3 t = normalize(w_t);
	vec3 b = cross(n, t);
	vec3 baked = t * xy.x + b * xy.y + n * (side < 0.0 ? -z : z);
	vec3 wn = normalize(mix(normalize(w_ball), baked, detail));
	NORMAL = normalize(mat3(VIEW_MATRIX) * wn);
	ALBEDO = tex.rgb * COLOR.rgb * 1.25;
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
	BACKLIGHT = tex.rgb * vec3(0.45, 0.55, 0.20);
}
