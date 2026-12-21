shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform float clock;
uniform float night;
uniform float rain;
varying vec3 pos;
void vertex(){
	pos=VERTEX;
	VERTEX.x+=.38*sin(clock*.24+pos.z*.57);
	VERTEX.y+=.075*sin(clock*.38+pos.x);
}
void fragment(){
	float a=texture(grain,vec2(pos.x+pos.z*.56,pos.y*1.67)*.06+clock*vec2(-.008,.003)).r;
	float b=texture(grain,vec2(pos.z+pos.x*.44,pos.y*1.3)*.128+clock*vec2(-.012,-.003)).r;
	float strength=smoothstep(.28,.69,a*.71+b*.29);
	float edge=smoothstep(.0,.35,COLOR.a);
	float incidence=smoothstep(.06,.68,abs(dot(normalize(NORMAL),normalize(VIEW))));
	float near_fade=smoothstep(.7,3.8,-VERTEX.z);
	ALBEDO=mix(vec3(.33,.378,.42),vec3(.11,.168,.256),night)*COLOR.rgb;
	ALPHA=strength*edge*near_fade*incidence*(.16+.04*rain);
}
