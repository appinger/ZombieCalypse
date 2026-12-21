shader_type spatial;
render_mode cull_disabled;
uniform float clock;
uniform float rain;
void vertex(){
	float phase=UV.x*7.0-clock*(3.7+rain*2.7);
	VERTEX.z+=UV.x*(.34*sin(phase)+.091*sin(phase*2.1+UV.y*4.));
	VERTEX.y+=UV.x*(.097*sin(phase+2.)-.18+rain*.13);
	NORMAL=normalize(vec3(-UV.x*.77*cos(phase),.09,1.));
}
void fragment(){
	if(UV.x>.91+.075*abs(sin(UV.y*24.)) && UV.y>.26) discard;
	vec2 d=abs(UV-vec2(.43,.5));
	float stripe=step(.425,d.y);
	float mark=max(step(d.x,.034)*step(d.y,.26),step(d.y,.058)*step(d.x,.145));
	ALBEDO=mix(vec3(.57,.043,.012),vec3(.88,.7,.39),max(mark,stripe));
	ROUGHNESS=.9;
	BACKLIGHT=ALBEDO*.46;
}
