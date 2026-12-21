shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;

// A small glow in the damp air around the light housing. Keep depth testing
// so a roof or a ridge between the light and the camera occludes the glow.
instance uniform vec4 tone : source_color = vec4(1.);
instance uniform float brightness = 0.;
varying float fade;

void vertex() {
	vec3 pos = MODELVIEW_MATRIX[3].xyz;
	fade = smoothstep(.5, 2.8, -pos.z) * (1. - smoothstep(25., 49., -pos.z));
	pos.z += .105;
	POSITION = PROJECTION_MATRIX * vec4(pos + VERTEX, 1.);
}

void fragment() {
	vec2 uv = UV * 2. - 1.;
	float d = length(uv);
	float haze = max(0., 1. - d);
	float core = exp(-d * 14.);
	ALBEDO = tone.rgb * (.25 * haze * haze * haze + .99 * core);
	ALPHA = fade * brightness;
}
