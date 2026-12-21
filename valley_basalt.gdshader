shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float rain = 0.;
varying vec3 world;
varying vec3 rock_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	rock_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

// Stone beds follow the hillside across adjoining triangles. Use the same
// noise atlas as the soil so there is no separate texture set for the peaks.
void fragment() {
	vec3 axis = abs(rock_normal);
	axis *= axis;
	axis *= axis;
	axis /= max(.001, dot(axis, vec3(1.)));
	vec3 p = world * vec3(.081, .14, .081);
	float strata = dot(axis, vec3(texture(grain, p.zy).r, texture(grain, p.xz).r, texture(grain, p.xy).r));
	vec2 skew = world.xz + world.y * vec2(.89, -.38);
	float chips = texture(grain, skew * .68).r;
	float sediment = texture(grain, skew * .026).r;
	float seam = sin(7.7 * (world.y + world.x * .186 - world.z * .093 + .55 * strata + .14 * chips));
	float detail = 1. - smoothstep(.074, .26, max(length(dFdx(world)), length(dFdy(world))));
	float cleft = smoothstep(.78, .995, seam) * detail;
	float moss = smoothstep(.56, .87, .46 * sediment + strata * .35 + chips * .19 + rock_normal.y * .18);
	float wet = (1. - smoothstep(.2, 1.4, world.y)) * .39 + rain * .26;
	vec3 stone = COLOR.rgb * (.67 + .57 * strata + detail * .48 * (chips - .5) - .21 * cleft);
	stone *= mix(vec3(.77,.87,.96),vec3(1.09,.98,.89),sediment);
	stone = mix(stone, vec3(.092, .112, .046) * (.44 + .91 * chips), moss * .73);
	ALBEDO = stone * (1. - wet * .66);
	ROUGHNESS = .91 - .41 * wet;
	SPECULAR = .22 + wet * .13;
}
