shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform bool selected = false;
uniform vec3 idle_color : source_color = vec3(.32, .94, .88);
uniform vec3 selected_color : source_color = vec3(1., .8, .38);

void fragment() {
	// Use a world-space radius and screen-space strokes. Depth testing keeps
	// the ring behind boots and people standing closer to the camera.
	float r = length(UV * 2. - 1.);
	float pixel = max(length(vec2(dFdx(r), dFdy(r))), .0001);
	float distance_px = abs(r - (selected ? .62 : .50)) / pixel;
	float half_width = selected ? 1.55 : 1.15;
	float ink = smoothstep(half_width - .5, half_width + .5, distance_px);
	ALBEDO = mix(selected ? selected_color : idle_color, vec3(.005, .017, .021), ink);
	ALPHA = 1. - smoothstep(half_width + .45, half_width + 1.45, distance_px);
}
