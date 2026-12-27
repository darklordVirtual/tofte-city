shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Grass blades near the camera. One fixed patch of blades is wrapped around
// the camera in the vertex shader, set on the terrain from a height texture,
// and removed where a mask says there is no lawn (roads, buildings, rock,
// sand, water). GENERATED: there is no survey of what grows where.
// The colour comes from the same scan and the same tint as the terrain
// shader, so the patch has no visible edge.

uniform sampler2D height_tex : filter_linear, repeat_disable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D grass_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;
uniform vec2 origin;          // world x, z of height texel (0, 0)
uniform vec2 grid;            // cols, rows of the height grid
uniform float cell = 2.0;
uniform float patch_size = 34.0;

varying vec3 tint;
varying float up;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec2 base = MODEL_MATRIX[3].xz;
	vec2 cam = CAMERA_POSITION_WORLD.xz;
	vec2 rel = mod(base - cam + patch_size * 0.5, patch_size) - patch_size * 0.5;
	vec2 at = cam + rel;
	vec2 guv = ((at - origin) / cell + 0.5) / grid;
	float h = texture(height_tex, guv).r;
	float mask = texture(mask_tex, guv).r;
	float m = texture(macro, at * 0.004).r;
	float m2 = texture(macro, at * 0.021 + 0.4).r;
	float fade = smoothstep(patch_size * 0.5, patch_size * 0.30, length(rel));
	float grow = smoothstep(0.45, 0.75, mask) * fade;
	// mown lawn where the macro noise is high, longer grass where it is low
	float len = mix(1.6, 0.55, smoothstep(0.35, 0.6, m)) * mix(0.7, 1.25, hash(base));
	up = VERTEX.y / 0.14;
	float y = VERTEX.y * len * grow;
	vec2 sway = vec2(sin(TIME * 1.3 + at.x * 0.35 + at.y * 0.2), cos(TIME * 1.1 + at.y * 0.4)) * 0.035 * up * up * len;
	vec2 local = (VERTEX.xz - base) * smoothstep(0.0, 0.25, grow);   // nothing left lying on sand, road or water
	VERTEX = vec3(at.x + local.x + sway.x * grow, h + y, at.y + local.y + sway.y * grow);
	NORMAL = normalize(vec3(sway.x, 1.0, sway.y));
	vec3 g = textureLod(grass_a, at * 0.28, 3.0).rgb;
	g = mix(vec3(dot(g, vec3(0.3, 0.6, 0.1))), g, 0.78);
	g *= mix(vec3(0.62, 0.70, 0.50), vec3(0.92, 0.90, 0.70), m);
	g = mix(g, g * vec3(1.20, 1.08, 0.72), smoothstep(0.55, 0.8, m2) * 0.5);
	tint = g * mix(0.85, 1.2, hash(base + 3.1));
}

void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);   // lit like the lawn under it, on both faces
	ALBEDO = tint * mix(0.70, 1.15, up);   // darker at the root, where blades shade each other
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
}
