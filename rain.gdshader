shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float clock;
uniform float rain;
uniform float night;
varying float strength;
void vertex(){
	float speed=12.+fract(INSTANCE_CUSTOM.x)*6.;
	float depth=length(MODELVIEW_MATRIX[3].xyz);
	float near_fade=smoothstep(3.,16.,depth);
	VERTEX*=mix(.48,.92,near_fade)*(.68+.32*INSTANCE_CUSTOM.y);
	VERTEX.x-=VERTEX.y*(.24+.062*sin(clock*.81));
	VERTEX.y+=9.-mod(clock*speed+INSTANCE_CUSTOM.y*19.,19.);
	strength=(.12+.14*INSTANCE_CUSTOM.x)*near_fade;
}
void fragment(){
	ALBEDO=mix(vec3(.65,.77,.9),vec3(.32,.43,.65),night);
	ALPHA=strength*rain*smoothstep(3.,12.,length(VERTEX))*(1.-smoothstep(26.,57.,length(VERTEX)));
}
