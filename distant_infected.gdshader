shader_type spatial;
render_mode cull_back;

// Each cohort shares a single mesh. UV carries the limb and its side.
// Instance values are derived from interpolated travel rather than wall time.
void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float pace = INSTANCE_CUSTOM.y;
	float lean = INSTANCE_CUSTOM.z;
	float step = sin(phase) * pace * UV.y;
	float height = VERTEX.y;
	float torso = smoothstep(.72, 1.28, height);
	float bob = (.012 + .02 * cos(2.0 * phase)) * pace;
	if (UV.x < .5) {
		float lift = max(0., cos(phase)*UV.y) * pace;
		VERTEX.z += step*.27*(1.0-height);
		VERTEX.y += lift*.115*(1.0-height);
	} else if (UV.x > 1.5) {
		VERTEX.z -= step*.25*(1.3-height);
		VERTEX.y -= step*.09;
	}
	VERTEX.y += bob * min(height*2.,1.) - torso*lean*.11;
	VERTEX.z += torso * lean*.23;
	VERTEX.x += sin(phase)*.025*min(height,1.);
	COLOR.rgb *= INSTANCE_CUSTOM.w;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .91;
	SPECULAR = .12;
	if (COLOR.a < .5) EMISSION = vec3(.91,.67,.29)*1.6;
}
