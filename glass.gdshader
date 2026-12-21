shader_type spatial;
uniform float night;
uniform float clock;
uniform float rain;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec3 dir=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
	vec2 edge=smoothstep(vec2(0.),vec2(.15),min(UV,1.-UV));
	float frame=edge.x*edge.y;
	vec2 p=vec2(world.x+world.z,world.y);
	float grime=texture(grain,p*vec2(1.43,.34)).r;
	float dust=texture(grain,p*4.2).r;
	float blind=fract((world.y-.108*dir.y)*6.8);
	float curtain=smoothstep(.03,.17,blind)*(1.-smoothstep(.76,.99,blind));
	vec3 reflected=reflect(-VIEW,NORMAL);
	float sky=smoothstep(-.11,.47,(INV_VIEW_MATRIX*vec4(reflected,0.)).y);
	float grazing=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	vec2 depth=p-.17*vec2(dir.x+dir.z,dir.y);
	float folds=.5+.5*cos(depth.x*21.+.26*sin(depth.y*13.));
	float drape=smoothstep(.55,.74,texture(grain,depth*vec2(.24,.052)).r);
	float glow=smoothstep(.18,.84,night);
	float flicker=.97+.018*sin(clock*2.+world.x)+.012*sin(clock*2.7+world.z);
	vec3 gold=COLOR.rgb*(.44+.56*frame)*(.57+grime*.37+curtain*.19);
	gold*=1.-drape*(.19+.44*folds);
	float grime_factor=clamp(.77+.27*dust-.08*rain,.49,1.);
	vec3 sky_light=mix(vec3(.023,.055,.063),vec3(.216,.337,.407),sky);
	ALBEDO=mix(sky_light*grime_factor,gold,.19+.55*glow);
	EMISSION=(gold*(.16+1.84*glow+.056*rain)*flicker+sky_light*(.084+grazing*.18)*(1.-glow))*grime_factor;
	ROUGHNESS=.26+dust*.22;
	SPECULAR=.37;
}
