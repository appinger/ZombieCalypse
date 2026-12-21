shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float wind = 0.0;
uniform float metal = 0.0;
uniform float lamp = 0.0;
uniform float clock = 0.0;
uniform float night = 0.0;
uniform float rain = 0.0;
varying vec3 world;
varying vec3 local;
varying vec3 box_extent;
void vertex(){
	local=VERTEX;
	box_extent=INSTANCE_CUSTOM.a>.5?INSTANCE_CUSTOM.rgb:vec3(0.);
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if(wind>0.){
		float gust=sin(clock*1.6+world.z*.7+world.x*.37)+.33*sin(clock*3.1+world.x);
		VERTEX.x+=gust*wind*COLOR.a*(1.+rain*2.);
		VERTEX.z+=.28*gust*wind*COLOR.a;
	}
}
void fragment(){
	vec3 p=world;
	vec2 uv=vec2(p.x+.53*p.z,p.z*.78+p.y*1.7);
	float wide=texture(grain,uv*.084).r;
	float fine=texture(grain,uv*.81).r;
	float streak=texture(grain,uv*vec2(.68,.039)).r;
	float wear=(wide-.5)*.64+(fine-.5)*.52+(streak-.5)*.34;
	vec3 base=COLOR.rgb;
	vec3 inside=max(vec3(0.),(.5-abs(local))*box_extent);
	float edge=min(max(inside.x,inside.y),max(inside.z,min(inside.x,inside.y)));
	float bevel=step(.01,length(box_extent))*(1.-smoothstep(.002,.021,edge));
	if(lamp>0.){
		float flutter=.97+.03*sin(clock*4.1+world.x);
		EMISSION=base*lamp*(.6+2.4*night)*flutter;
	}
	if(metal>0.){
		float pits=texture(grain,uv*4.12).r;
		float ox=smoothstep(.55,.69,(wide+streak)*.42+pits*.16);
		float flakes=smoothstep(.525,.73,.41*streak+.59*pits);
		float rust=clamp(.71*ox+.44*flakes+.18*bevel,0.,.94);
		base=mix(base,vec3(.222,.062,.023)*(.52+1.15*fine),rust);
		base+=smoothstep(.68,.76,pits)*.047;
		base+=bevel*(.039+.091*wide)*(1.-flakes);
		METALLIC=.415-.29*rust;
		wear+=rust*.18;
	}else if(wind==0. && lamp==0.){
		float fibres=texture(grain,uv*vec2(4.3,.27)+wide*.17).r;
		wear+=(fibres-.5)*.62;
		base+=bevel*vec3(.047,.031,.018)*fine;
	}
	if(wind==0. && lamp==0.) base*=.77+.23*smoothstep(-.02,.52,world.y+.072*streak);
	ALBEDO=base*max(.37,1.+wear)*(1.-rain*.18);
	ROUGHNESS=clamp(.9-metal*.31+wear*.28-rain*.36,.2,1.);
	SPECULAR=.26;
}
