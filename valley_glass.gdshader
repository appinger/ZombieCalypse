shader_type spatial;
render_mode specular_disabled;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// A broad, muted sky band behind dusty glass. No screen read, extra
	// reflection pass, house lights or animation while the camera is still.
	vec3 reflected = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
	float pane = world.x + world.z;
	float slope = world.y - 0.21 * pane + dot(reflected.xz, vec2(0.35, 0.23));
	float haze = 0.5 + 0.5 * cos(4.5 * slope + 1.3 * reflected.y);
	float sky = smoothstep(-0.88, 0.19, reflected.y + haze * 0.2);
	ALBEDO = COLOR.rgb * (0.78 + 0.29 * haze) + vec3(0.035, 0.059, 0.075) * sky;
	ROUGHNESS = 0.86;
}
