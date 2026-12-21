shader_type spatial;
render_mode cull_disabled;
uniform sampler2D surface : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform int layer = 0;
uniform float clock;
uniform float rain;
uniform float night;
varying vec3 rest_pos;
varying vec3 up;
void vertex(){
	rest_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	up=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	if(layer!=0){
		float gust=sin(clock*1.14+rest_pos.z*.32+rest_pos.x*.21);
		float flutter=sin(clock*2.72+rest_pos.y*1.36+rest_pos.x*.81);
		float weight=smoothstep(.18,5.3,rest_pos.y)*(.048+.067*rain);
		float tide=.74+.26*sin(clock*.44+rest_pos.x*.086+rest_pos.z*.115);
		vec3 drift=vec3(gust+.24*flutter,.12*flutter,.36*gust)*weight*tide;
		// Transform world displacement back into local space for scaled crowns.
		VERTEX+=transpose(MODEL_NORMAL_MATRIX)*drift;
	}
}
void fragment(){
	vec3 p=rest_pos;
	vec3 w=abs(up)*up*up;
	w/=max(.001,w.x+w.y+w.z);
	float scale=layer==0?.45:(layer==1?.25:(layer==2?.28:.49));
	vec3 a=texture(surface,vec2(p.z,-p.y)*scale,.36).rgb;
	vec3 b=texture(surface,p.xz*scale,.36).rgb;
	vec3 c=texture(surface,vec2(p.x,-p.y)*scale,.36).rgb;
	vec3 tex=a*w.x+b*w.y+c*w.z;
	float lum=dot(tex,vec3(.26,.64,.1));
	float contrast=clamp(.38+lum*(layer==1?10.:7.),.4,2.13);
	vec3 tint=COLOR.rgb;
	if(layer==0){
		tint=mix(tint*contrast,tex,.54)*mix(.54,1.,smoothstep(.0,1.4,p.y));
	}else{
		// Dark undersides, blue-green whorls and warmer upper shoots.
		// Low-contrast normals keep the tiny leaf fans from flashing
		// between opposite faces while orbiting a tree.
		float sun=.82+.29*abs(up.y);
		tint*=sun*(.23+.98*contrast);
		if(layer!=2) tint=mix(tint,tex*(layer==1?.68:.88),.22);
		float season=.5+.5*sin(p.z*.33+p.x*.47+p.y*.21);
		tint*=mix(vec3(.68,.87,.96),vec3(1.06,1.04,.91),season);
		float crown=smoothstep(.5,6.8,p.y);
		if(layer==1){
			tint+=mix(vec3(.006,.014,.017),vec3(.029,.034,.014),crown);
			NORMAL=normalize(NORMAL*.53+VIEW_MATRIX[1].xyz*.68);
		}
		tint*=.82+.18*smoothstep(.16,2.27,p.y);
		BACKLIGHT=tint*vec3(.33,.41,.29)*(1.-night*.74);
	}
	// Fine grain follows the unbent surface as the branch moves.
	vec2 grad=vec2(dFdx(lum),dFdy(lum));
	NORMAL=normalize(NORMAL+vec3(-grad,0.)*(layer==0?.83:.25));
	ALBEDO=tint*(1.-rain*.18);
	ROUGHNESS=(layer==0?.93:.79)-rain*.32;
	SPECULAR=layer==0?.18:.11;
}
