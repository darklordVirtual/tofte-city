shader_type spatial;
render_mode ambient_light_disabled;
// Window panes on generated houses. There is no room behind the glass, so the
// shader draws one: a dark interior that shifts with the view angle, curtains
// or a blind on some windows, a shadow under the head of the frame, and a
// glossy surface that mirrors the sky. Everything here is GENERATED.
// COLOR.r and COLOR.g are per-window random numbers; COLOR.b = 1 marks shop glass.

varying vec3 seed;
varying vec3 view_ts;

void vertex() {
	seed = COLOR.rgb;
	vec3 n = normalize(NORMAL);
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 b = cross(n, t);
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 v = normalize(cam - VERTEX);
	view_ts = vec3(dot(v, t), dot(v, b), dot(v, n));
}

void fragment() {
	vec2 uv = UV;
	// the back of the room, 1.2 window-widths in: slides against the frame as you move
	vec2 par = uv - view_ts.xy / max(view_ts.z, 0.25) * 0.35;
	float room = smoothstep(1.3, 0.2, length(par - vec2(0.5, 0.6)));
	vec3 col = mix(vec3(0.015, 0.017, 0.02), vec3(0.09, 0.08, 0.07), room * (0.4 + 0.6 * seed.g));
	if (seed.b < 0.5) {
		// curtains at the sides on most windows, a blind on some
		float cw = step(0.25, seed.r) * (0.10 + 0.14 * seed.g);
		float fold = 0.85 + 0.15 * sin(uv.x * 90.0 + seed.r * 20.0);
		float side = max(smoothstep(cw, cw - 0.03, uv.x), smoothstep(1.0 - cw, 1.0 - cw + 0.03, uv.x));
		vec3 cloth = mix(vec3(0.62, 0.60, 0.55), vec3(0.50, 0.42, 0.36), step(0.7, seed.g)) * fold;
		col = mix(col, cloth * 0.55, side);
		float blind = step(0.78, seed.r) * smoothstep(0.42 * seed.g + 0.02, 0.42 * seed.g, uv.y);
		col = mix(col, vec3(0.52, 0.51, 0.47) * (0.9 + 0.1 * sin(uv.y * 160.0)), blind);
	} else {
		// shop: lit depth and shelving bands
		col = mix(col, vec3(0.16, 0.15, 0.13), room * 0.8);
		col *= 0.8 + 0.2 * step(0.5, fract(par.y * 3.0));
	}
	// shadow of the frame's head and jamb on the pane
	col *= 0.55 + 0.45 * smoothstep(0.0, 0.10, uv.y);
	col *= 0.80 + 0.20 * smoothstep(0.0, 0.06, uv.x);
	// The pane mirrors the sky: computed here, not taken from the reflection probes,
	// which put the orange of nearby roofs and the ground into every window.
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 rw = reflect(-vw, nw);
	vec3 sky = mix(vec3(0.62, 0.70, 0.78), vec3(0.20, 0.36, 0.62), clamp(rw.y * 1.6 + 0.15, 0.0, 1.0));
	float fres = 0.14 + 0.86 * pow(1.0 - clamp(dot(nw, vw), 0.0, 1.0), 4.0);
	ALBEDO = col;
	EMISSION = sky * fres * 0.8;
	ROUGHNESS = 0.06;
	SPECULAR = 0.5;
	METALLIC = 0.0;
}
