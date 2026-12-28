shader_type spatial;
// Walls and roofs of buildings: a scanned material (albedo, normal, roughness,
// ambient occlusion), tinted by the vertex colour, with GENERATED weathering:
//   walls  - a dirty splash zone at the foot, streaks under the eave, each
//            board a slightly different shade, slow blotches of fading;
//   roofs  - moss and darkening on slopes that face north, grime in general.
// The vertex colour's alpha is the height up the wall (0 foot, 0.5 top); 1 means
// "not a wall face" and gets no foot or eave weathering.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ao_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint = vec3(1.0);
uniform float normal_strength = 1.0;
uniform float is_roof = 0.0;
uniform float fill = 0.11;       // bounced light the scene does not compute (keeps shaded white white)
uniform float board_m = 0.15;     // height of one cladding board; 0 = no boards

varying vec3 wpos;
varying vec3 wnrm;
varying vec4 vcol;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vcol = COLOR;
	vec3 t = cross(vec3(0.0, 1.0, 0.0), NORMAL);
	TANGENT = length(t) > 0.01 ? normalize(t) : vec3(1.0, 0.0, 0.0);
	BINORMAL = normalize(cross(NORMAL, TANGENT));
}

void fragment() {
	vec3 paint = pow(vcol.rgb, vec3(2.2)) * tint;
	vec3 col = texture(albedo_tex, UV).rgb * paint;
	float along = dot(wpos.xz, vec2(-wnrm.z, wnrm.x));   // metres along the face
	float rough = texture(rough_tex, UV).g;
	if (is_roof < 0.5) {
		if (board_m > 0.0) {
			col *= 0.96 + 0.07 * hash(vec2(floor(wpos.y / board_m), 7.0));
		}
		col *= 0.92 + 0.14 * vnoise(vec2(along * 0.35, wpos.y * 0.35));
		if (vcol.a < 0.75) {
			float up = vcol.a * 2.0;
			float foot = smoothstep(0.16, 0.0, up) * (0.5 + 0.5 * vnoise(vec2(along * 1.7, 3.0)));
			col = mix(col, col * vec3(0.62, 0.60, 0.52), foot * 0.7);
			float streak = smoothstep(0.80, 1.0, up) * smoothstep(0.45, 0.75, vnoise(vec2(along * 5.0, wpos.y * 0.4)));
			col = mix(col, col * vec3(0.70, 0.70, 0.68), streak * 0.5);
			rough = mix(rough, 0.95, foot * 0.6);
		}
	} else {
		float north = smoothstep(0.05, 0.45, -wnrm.z);
		float patchy = smoothstep(0.35, 0.90, vnoise(wpos.xz * 0.5) * 0.5 + vnoise(wpos.xz * 2.5) * 0.3 + vnoise(wpos.xz * 9.0) * 0.2);
		col = mix(col, vec3(0.20, 0.22, 0.13), north * patchy * 0.22);   // a hint of moss, not a lawn
		col *= 0.80 + 0.25 * vnoise(wpos.xz * 0.25);
		rough = mix(rough, 0.97, north * patchy);
	}
	ALBEDO = col;
	if (is_roof < 0.5) {
		// Light bounced from the ground and the houses opposite, which the scene's
		// lighting does not compute: without it a wall in shade goes near black.
		EMISSION = col * fill;
	}
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = rough;
	AO = texture(ao_tex, UV).r;
	AO_LIGHT_AFFECT = 0.4;
	SPECULAR = 0.35;
}
