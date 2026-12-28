shader_type spatial;
render_mode cull_back;
// Asphalt carriageway. The scan is fresh black asphalt; a road a few years old
// is grey, darker and smoother in the wheel tracks, dusty at the edges, patchy
// from repairs, and its edge is broken, not a ruled line. All of that is
// GENERATED from noise: none of it is surveyed.
// Vertex colour is data from the world build: r tint / 2, g signed distance
// from the centreline (0.5 + metres / 16), b this side's half width / 8.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float grey_gain = 1.65;
uniform float wetness = 0.0;   // 0 dry, 1 just after rain: darker, shinier, puddles in the hollows

varying vec3 wpos;
varying float lat;
varying float hw;
varying float tint;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tint = COLOR.r * 2.0;
	lat = (COLOR.g - 0.5) * 16.0;
	hw = COLOR.b * 8.0;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 uv = wpos.xz;
	float n1 = texture(noise_tex, uv * 0.011).r;
	float n2 = texture(noise_tex, uv * 0.093 + 0.37).r;
	float n3 = texture(noise_tex, uv * 0.71 + 0.11).r;
	float a_lat = abs(lat);
	// broken edge
	if (a_lat > hw - 0.02 - 0.30 * (n2 * 0.55 + n3 * 0.45)) {
		discard;
	}
	vec3 a = mix(texture(albedo_tex, uv * 0.22).rgb, texture(albedo_tex, uv * 0.031 + 0.5).rgb, 0.4);
	vec3 col = a * grey_gain * tint;
	col = mix(vec3(dot(col, vec3(0.333))), col, 0.6);
	col *= mix(0.84, 1.10, smoothstep(0.38, 0.62, n1));           // older and newer surfacing
	col *= mix(0.93, 1.05, n2);
	float lane = hw > 2.4 ? hw * 0.5 : 0.0;                        // two lanes, or one
	float track = smoothstep(0.38, 0.0, abs(abs(a_lat - lane) - 0.85)) * (0.55 + 0.45 * n2);
	col *= 1.0 - 0.17 * track;
	float edge = smoothstep(hw - 1.0, hw, a_lat) * (0.35 + 0.65 * n2);
	col = mix(col, col * vec3(1.22, 1.18, 1.10) + 0.012, edge);  // dust and grit at the edge
	// GENERATED stains: oil drips along the lane centres, tyre marks, darker patches of sealant
	float lane_c = smoothstep(0.5, 0.0, abs(a_lat - lane)) ;
	float oil = smoothstep(0.62, 0.78, texture(noise_tex, uv * 0.37 + 0.71).r) * lane_c;
	float seal = smoothstep(0.012, 0.0, abs(texture(noise_tex, uv * 0.05 + 0.23).r - 0.5)) * step(0.55, n1);
	col *= 1.0 - 0.35 * oil - 0.30 * seal;
	// water: everything darkens, and it stands in the wheel tracks and low patches
	float puddle = wetness * smoothstep(0.52, 0.62, n1 * 0.5 + n2 * 0.25 + track * 0.20 + wetness * 0.12);
	col *= mix(1.0, 0.55, wetness * 0.8);
	col = mix(col, col * 0.55, puddle);
	ALBEDO = col;
	NORMAL_MAP = texture(normal_tex, uv * 0.22).rgb;
	NORMAL_MAP_DEPTH = 0.9 * (1.0 - puddle);
	float rough = clamp(texture(rough_tex, uv * 0.22).g * mix(1.0, 0.78, track) + edge * 0.1 - oil * 0.25, 0.0, 1.0);
	ROUGHNESS = mix(mix(rough, 0.35, wetness * 0.8), 0.03, puddle);
	SPECULAR = mix(0.4, 0.6, wetness);
}
