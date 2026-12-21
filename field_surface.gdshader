shader_type spatial;
render_mode cull_disabled;
uniform sampler2D surface : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float rain;
uniform bool cloth;
varying vec3 world;
varying vec3 axis;
varying vec3 along;
varying vec3 margins;
varying float plank;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	axis=abs(normalize(MODEL_NORMAL_MATRIX*NORMAL));
	plank=step(.5,INSTANCE_CUSTOM.a);
	along=VERTEX*INSTANCE_CUSTOM.xyz;
	margins=INSTANCE_CUSTOM.xyz*.5;
}
void fragment(){
	vec3 w=pow(axis,vec3(5.));
	w/=max(dot(w,vec3(1.)),.00001);
	vec3 pos=world*(cloth?1.18:.39);
	vec3 swatch=texture(surface,pos.zy).rgb*w.x+texture(surface,pos.xz).rgb*w.y+texture(surface,pos.xy).rgb*w.z;
	vec3 mean=cloth?vec3(.39,.248,.111):vec3(.20,.109,.054);
	vec3 detail=clamp(swatch/mean,vec3(.24),vec3(2.4));
	vec3 base=COLOR.rgb*mix(vec3(1.),detail,cloth?.47:.64);
	float grain_depth=0.;
	if(!cloth){
		// Physical board lengths and widths keep the fibres running along
		// beams on the gable, and upright on short posts and door panels.
		vec3 inside=max(vec3(0.),margins-abs(along));
		float edge=min(max(inside.x,inside.y),max(inside.z,min(inside.x,inside.y)));
		vec2 knot=vec2(world.x+world.z*.62,world.y+world.z*.27);
		vec2 q=margins.y>margins.x ? vec2(along.y,along.x+along.z) : vec2(along.x,along.y+along.z);
		if(margins.z>max(margins.y,margins.x)) q=vec2(along.z,along.x+along.y);
		q=mix(knot,q,plank);
		q.y+=.004*sin(11.*q.x+world.y)+.015*(detail.r-.8);
		float rings=sin(214.*q.y+3.1*sin(q.x*1.73+q.y*24.)+1.6*detail.g);
		float fibres=rings*(1.-smoothstep(.007,.03,fwidth(q.y)));
		float polish=plank*(1.-smoothstep(.001,.022,edge));
		float shoe=1.-smoothstep(.04,.61,world.y+detail.g*.086);
		base*=1.+.081*fibres-.34*shoe;
		base=mix(base,vec3(.445,.242,.11),polish*clamp(detail.r*.21,.04,.32));
		grain_depth=.00055*fibres+.00135*polish;
	}
	ALBEDO=base*(1.-rain*.18);
	ROUGHNESS=clamp(.84-rain*.26+(detail.r-.94)*.14,.35,.98);
	SPECULAR=.19;
	if(cloth){BACKLIGHT=ALBEDO*.26;}
	// Screen derivatives of the same sampled height keep relief aligned on
	// sloped roof panels, even for generated meshes with no tangent stream.
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 tx=cross(dy,NORMAL),ty=cross(NORMAL,dx);
	float height=dot(detail,vec3(.30,.57,.13))*(cloth?.0017:.004)+grain_depth;
	float det=dot(dx,tx);
	vec3 grad=dFdx(height)*tx+dFdy(height)*ty;
	NORMAL=normalize(max(abs(det),1e-8)*NORMAL-sign(det)*grad);
}
