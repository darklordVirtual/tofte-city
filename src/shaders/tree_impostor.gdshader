shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
// Tree impostor: one card per tree that turns towards whoever looks at it
// (the camera, or the sun when shadows are drawn) and shows the baked view of
// the scanned tree nearest to that direction. The atlas is a hemi-octahedral
// grid of views (tools/bake_tree_impostors.py). Between views the nearest
// ones are mixed by a per-pixel dither, which costs one texture read.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : filter_linear_mipmap, repeat_disable;
uniform float frames = 6.0;
uniform vec2 frame_size = vec2(0.6, 1.2);   // width and height of a view, in tree heights
uniform vec3 centre = vec3(0.0, 0.5, 0.0);  // middle of the views from the trunk foot, in tree heights
uniform float crown_radius = 0.25;          // in tree heights
uniform vec3 backlight : source_color = vec3(0.30, 0.42, 0.12);

varying flat vec2 grid;
varying vec2 quv;
varying flat vec3 b_right;
varying flat vec3 b_up;
varying flat vec3 b_fwd;
varying flat vec3 centre_w;
varying vec3 pos_w;
varying flat float cam_dist;

void vertex() {
	mat3 m = mat3(MODEL_MATRIX);
	centre_w = (MODEL_MATRIX * vec4(centre, 1.0)).xyz;
	// An orthographic projection here means the directional shadow pass.
	bool sun_pass = PROJECTION_MATRIX[3][3] != 0.0;
	vec3 to_eye = sun_pass ? -CAMERA_DIRECTION_WORLD : CAMERA_POSITION_WORLD - centre_w;
	cam_dist = sun_pass ? 1000.0 : length(to_eye);
	vec3 ax = normalize(m[0]);
	vec3 ay = normalize(m[1]);
	vec3 az = normalize(m[2]);
	vec3 f = normalize(vec3(dot(to_eye, ax), dot(to_eye, ay), dot(to_eye, az)));
	vec3 d = normalize(vec3(f.x, max(f.y, 0.0), f.z));
	vec3 o = d / (abs(d.x) + abs(d.y) + abs(d.z));
	grid = clamp(vec2(o.x + o.z, o.x - o.z) * 0.5 + 0.5, 0.0, 1.0) * (frames - 1.0);
	// seen from below the card stays upright
	f = normalize(vec3(f.x, max(f.y, 0.0), f.z));
	vec3 r = cross(vec3(0.0, 1.0, 0.0), f);
	r = length(r) < 0.001 ? vec3(1.0, 0.0, 0.0) : normalize(r);
	vec3 u = cross(f, r);
	vec2 q = VERTEX.xy;
	float sway = (q.y + 0.5) * (q.y + 0.5) * 0.006 * sin(TIME * 1.1 + centre_w.x * 0.37 + centre_w.z * 0.21);
	vec3 local = centre + r * (q.x * frame_size.x + sway) + u * q.y * frame_size.y;
	if (sun_pass) {
		local -= f * crown_radius;   // the shadow card sits behind the crown, so the tree does not shade itself
	}
	if (INSTANCE_CUSTOM.r > 0.5) {
		local = vec3(0.0);   // a real mesh stands here instead (tree_near.gd)
	}
	VERTEX = local;
	quv = q;
	b_right = normalize(m * r);
	b_up = normalize(m * u);
	b_fwd = normalize(m * f);
	pos_w = (MODEL_MATRIX * vec4(local, 1.0)).xyz;
	NORMAL = f;
}

void fragment() {
	vec2 cell = floor(grid);
	vec2 fr = grid - cell;
	float n1 = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float n2 = fract(52.9829189 * fract(dot(FRAGCOORD.xy + 17.0, vec2(0.00583715, 0.06711056))));
	// dither only in a narrow band half-way between two views: elsewhere the
	// nearest view is shown clean
	vec2 w = smoothstep(vec2(0.38), vec2(0.62), fr);
	vec2 pick = min(cell + vec2(step(n1, w.x), step(n2, w.y)), vec2(frames - 1.0));
	vec2 local_uv = vec2(0.5 + quv.x, 0.5 - quv.y);
	vec2 uv = (pick + clamp(local_uv, 0.004, 0.996)) / frames;
	vec2 dx = dFdx(local_uv) / frames;
	vec2 dy = dFdy(local_uv) / frames;
	vec4 tex = textureGrad(albedo_tex, uv, dx, dy);
	ALPHA = tex.a;
	// mipmaps thin the foliage out with distance; a lower threshold keeps the volume
	ALPHA_SCISSOR_THRESHOLD = mix(0.42, 0.16, smoothstep(30.0, 200.0, cam_dist));

	vec3 nm = textureGrad(normal_tex, uv, dx, dy).rgb * 2.0 - 1.0;
	vec3 baked = normalize(b_right * nm.x + b_up * nm.y + b_fwd * max(nm.z, 0.05));
	vec3 ball = normalize(pos_w - centre_w + vec3(0.0, 0.35, 0.0) * length(pos_w - centre_w));
	vec3 wn = normalize(mix(ball, baked, 0.55));
	NORMAL = normalize(mat3(VIEW_MATRIX) * wn);
	ALBEDO = tex.rgb * COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	BACKLIGHT = backlight * tex.rgb * 2.0;
}
