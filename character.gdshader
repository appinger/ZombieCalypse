shader_type spatial;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform float night;
uniform float rain;
varying vec3 model_pos;
void vertex(){
	model_pos=VERTEX;
}
void fragment(){
	vec2 p=model_pos.xy+vec2(.48,.79)*model_pos.z;
	float patches=texture(grain,p*.93).r;
	float grainy=texture(grain,p*5.7).r;
	float grain2=texture(grain,p*vec2(16.1,3.8)).r;
	float grit=(grainy-.5)*.8+(patches-.5)*.57;
	// Thin triangles at the silhouette can extrapolate attributes outside
	// the mesh under MSAA. Keep both pigment and the light response finite.
	vec3 base=clamp(COLOR.rgb*UV.y,vec3(0.),vec3(1.));
	NORMAL*=inversesqrt(max(dot(NORMAL,NORMAL),.0001));
	int k=int(round(UV.x));
	bool abandoned=k>=9;
	if(abandoned) k-=9;
	float edge=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.5);
	float dist=length(VERTEX);
	float close=1.-smoothstep(2.,11.,dist);
	float horizon=clamp(dot(NORMAL,vec3(-.25,.84,.48))*.5+.5,0.,1.);
	float relief=0.;
	ROUGHNESS=.82;
	SPECULAR=.23;
	if(k==1||k==2){
		bool dead=k==2;
		base*=dead?1.+grit*.57:.84+grit*.18;
		if(dead){
			// Cool subdermal shadows and broken warm pigment at the temples.
			float rot=smoothstep(.49,.70,patches*.55+grainy*.45);
			base*=mix(vec3(.58,.78,.85),vec3(.94,1.,.92),horizon);
			base=mix(base,vec3(.084,.045,.049),rot*.81);
			base+=.017*smoothstep(.59,.71,grain2);
			float pores=texture(grain,p*21.4).r;
			base*=.74+.23*pores;
			relief=.00086*(grainy+patches*.6);
		}else{
			// A broad, soft fill warms features on the unlit side of a face.
			float fill=(1.-horizon)*(.66+.34*close);
			EMISSION+=base*vec3(.19,.084,.061)*fill*(1.-night*.78);
			relief=grain2*.00020;
		}
		BACKLIGHT=base*(dead?vec3(.08,.15,.13):vec3(.31,.16,.09));
		SPECULAR=dead?.25:.17;
		ROUGHNESS=dead?.71:.72;
	}else if(k==4||k==5||k==6){
		// Avoid pinprick sun highlights on a distant cornea. Modelled
		// catchlights stay bright, even when the eye covers only a pixel.
		ROUGHNESS=.42-.064*close;
		SPECULAR=.15;
		if(k==4){
			vec3 optic=reflect(-VIEW,NORMAL);
			EMISSION+=vec3(.077,.098,.127)*smoothstep(.2,.82,optic.y)*(.9-.58*night);
		}
		if(k==5) EMISSION=base*(.79-.38*night);
		if(k==6) EMISSION=base*(.55+1.6*night);
	}else{
		float tooth=texture(grain,p*vec2(12.,17.)).r;
		base*=max(.44,.96+grit*.6+(grain2-.5)*.23);
		relief=.00077*(tooth+grainy*.57);
		if(k==0){
			// Broken, sun-bleached canvas pigment in local cloth space.
			float wear=smoothstep(.43,.69,patches*.6+grain2*.4);
			base+=sqrt(base)*(.043*edge+.09*wear*vec3(1.,.79,.57))*(.42+.58*horizon);
			ROUGHNESS=.91;
			SPECULAR=.13;
			BACKLIGHT=base*.08;
		}
		if(k==3){
			ROUGHNESS=.65+.22*(tooth-.5);
			SPECULAR=.25;
			relief=.00108*tooth;
			base*=.9+.2*grainy;
		}
		if(k==8){
			METALLIC=.58;
			ROUGHNESS=.39+.22*(grain2-.5);
			SPECULAR=.45;
			relief=.00044*grainy;
		}
		if(k==7){
			vec2 locks=vec2(model_pos.x+.31*model_pos.z,model_pos.y+.58*model_pos.z);
			float comb=texture(grain,locks*vec2(20.3,1.9)+grainy*.04).r;
			float sweep=pow(clamp(dot(NORMAL,normalize(vec3(-.15,.62,.75))),0.,1.),7.);
			base*=.74+comb*.49+grain2*.115;
			base+=sqrt(base)*sweep*.065*comb;
			ROUGHNESS=.59+.13*grainy;
			SPECULAR=.18;
			relief=.00066*comb;
		}
		if(abandoned){
			float salt=texture(grain,p*2.7).r;
			float filth=smoothstep(.42,.64,.41*patches+.33*grain2+.26*salt);
			base=mix(base,vec3(.034,.024,.021),filth*.65);
			base+=.044*smoothstep(.65,.78,grainy*.47+salt*.53);
			base*=.77+.39*grain2;
			ROUGHNESS=.9;
		}
	}
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 tx=cross(dy,NORMAL),ty=cross(NORMAL,dx);
	float det=dot(dx,tx);
	vec3 grad=dFdx(relief)*tx+dFdy(relief)*ty;
	vec3 slope=grad*(sign(det)/max(abs(det),1e-8));
	slope*=min(1.,.34*inversesqrt(max(dot(slope,slope),.00001)));
	vec3 bumped=NORMAL-slope*close;
	NORMAL=bumped*inversesqrt(max(dot(bumped,bumped),.0001));
	if (any(isnan(NORMAL)) || any(isinf(NORMAL))) NORMAL=VIEW;
	ROUGHNESS=max(.18,ROUGHNESS-rain*.22);
	ALBEDO=base*(1.-.13*rain);
	// Colour separation from foliage at the strategy camera distance.
	vec3 rim=mix(vec3(1.,.84,.58),vec3(.45,.7,1.17),night);
	EMISSION+=base*(.052+edge*.17)*rim;
	EMISSION+=sqrt(max(vec3(.001),base))*rim*edge*(.064+.159*night)*horizon;
	EMISSION+=base*night*(.062+.068*horizon)*vec3(.47,.69,1.);
	if (any(isnan(EMISSION)) || any(isinf(EMISSION))) EMISSION=vec3(0.);
}
