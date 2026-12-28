shader_type sky;
// A photographed sky (equirectangular, upper half real). The photograph has
// no ground, so below the horizon it is black, and everything facing down
// (eaves, soffits, the underside of cars) would get no light from below.
// Here the lower half is the light the sunlit ground throws back up
// (GENERATED: one colour per time of day).

uniform sampler2D panorama : source_color, filter_linear, repeat_enable;
uniform float energy = 1.0;
uniform vec3 ground : source_color = vec3(0.23, 0.22, 0.16);

void sky() {
	vec3 c = texture(panorama, SKY_COORDS).rgb * energy;
	float below = smoothstep(0.0, -0.12, EYEDIR.y);
	vec3 horizon = textureLod(panorama, vec2(SKY_COORDS.x, 0.49), 4.0).rgb * energy;
	COLOR = mix(c, mix(horizon, ground, smoothstep(-0.02, -0.25, EYEDIR.y)), below);
}
