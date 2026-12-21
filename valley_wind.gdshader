shader_type spatial;
render_mode cull_disabled;
uniform float clock;
uniform float night;
uniform float rain;
uniform int effect;
varying float pulse;
void vertex() {
	vec3 pos = VERTEX;
	float wind = sin(pos.x*.6+pos.z*.34+clock*1.72)+.32*sin(clock*3.1+pos.y*3.4);
	float u=COLOR.a;
	pulse=1.;
	if(effect==0) {
		// The supporting cable stays fixed. Loose ends bend around it.
		VERTEX.z+=.17*u*wind*(1.+rain*.63);
		VERTEX.y+=.057*u*sin(pos.x*3.+clock*3.19+wind);
		VERTEX.x+=.083*u*wind;
	} else if(effect==1) {
		// Spores are emitted only around the dead orchards and rotten beams.
		float t=fract(clock*.112+u);
		float phase=u*103.;
		VERTEX.xz+=vec2(.51*sin(clock*.97+phase),.343*cos(clock*.74+phase));
		VERTEX.y+=1.99*t+.19*sin(phase+clock*2.);
		pulse=smoothstep(.0,.27,t)*smoothstep(.0,.34,1.-t);
	} else {
		// Fallen leaves and old paper tumble along the road with the gusts.
		float phase=u*119.;
		float lift=max(.0,sin(clock*.71+phase));
		VERTEX.x+=.74*sin(clock*.48+phase)+lift*.16;
		VERTEX.z+=.25*cos(clock*.53+phase);
		VERTEX.y+=lift*lift*(.29+.15*sin(clock*3.31+phase));
	}
}
void fragment(){
	ALBEDO=COLOR.rgb*(1.-rain*.29);
	ROUGHNESS=.79;
	if(effect==1){
		ALBEDO*=pulse;
		EMISSION=COLOR.rgb*pulse*(.65+2.3*night);
	}else if(effect==0){
		BACKLIGHT=COLOR.rgb*.325;
	}
}
