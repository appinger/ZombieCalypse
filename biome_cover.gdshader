shader_type spatial;
render_mode cull_disabled;
uniform sampler2D wear_tex : repeat_disable,filter_linear;
uniform sampler2D valley_tex : repeat_disable,filter_linear;
uniform sampler2D lane_tex : repeat_disable,filter_linear;
uniform bool valley_enabled=false;
uniform float extent=66.;
uniform float rain;
uniform float clock;
uniform float night;
varying float tip;
varying float blight;
void vertex(){
	vec2 p=VERTEX.xz;
	float worn=smoothstep(.18,.71,textureLod(wear_tex,p/(2.*extent)+.5,0.).r);
	blight=0.;
	if(valley_enabled){
		vec2 uv=p/(2.*extent)+.5;
		vec4 data=textureLod(valley_tex,uv,0.);
		blight=data.a;
		worn=max(worn,smoothstep(.24,.76,max(data.b,textureLod(lane_tex,uv,0.).r)));
	}
	tip=COLOR.a;
	float wave=sin(p.x*.51+clock*1.48+p.y*.75)+.26*sin(clock*2.25+p.y*1.35);
	VERTEX.xz+=vec2(.045,.018)*wave*tip*(1.+rain*1.23);
	VERTEX.y-=worn*.83;
	NORMAL=normalize(vec3(NORMAL.x*.22,.91,NORMAL.z*.22));
}
void fragment(){
	// Each mass has a cool root in shadow and a softer, straw-coloured tip.
	vec3 blade=mix(vec3(.38,.57,.53),vec3(1.05,1.09,.92),tip);
	ALBEDO=COLOR.rgb*blade*(1.-rain*.21);
	ALBEDO*=mix(vec3(1.),vec3(.47,.35,.47),blight);
	BACKLIGHT=ALBEDO*tip*.25*(1.-night*.67);
	ROUGHNESS=.92;
	SPECULAR=.07;
}
