shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;
uniform float clock;
uniform float rain;
uniform sampler2D grain : repeat_enable,filter_linear;
varying float h;
varying vec3 p;
void vertex(){
	h=VERTEX.y+.5;
	float phase=MODEL_MATRIX[3].x*21.+MODEL_MATRIX[3].z*15.;
	VERTEX.xz*=1.24-h;
	VERTEX.x+=h*(.58*sin(clock*6.2+phase-7.*h)+.74+rain);
	VERTEX.z+=.39*h*cos(phase+h*8.-clock*4.);
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec2 uv=vec2(p.x+p.z*.51,p.y-clock*.82);
	float flicker=texture(grain,uv*vec2(.65,.23)).r;
	float tip=clamp(h+.59*(.5-flicker),0.,1.);
	vec3 flame=mix(vec3(3.1,1.67,.31),vec3(2.,.37,.024),smoothstep(.05,.56,tip));
	flame=mix(flame,vec3(1.34,.067,.006),smoothstep(.46,.86,tip));
	ALBEDO=flame;
	ALPHA=(1.-smoothstep(.34,.99,tip))*.57;
}
