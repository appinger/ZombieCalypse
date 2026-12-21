shader_type spatial;
// Only the river strip is drawn, after opaque geometry. Sample its actual bed
// and banks. No additional camera or full-scene reflection pass is needed.
render_mode depth_draw_never, cull_back;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform sampler2D scene : hint_screen_texture,repeat_disable,filter_linear;
uniform sampler2D zbuffer : hint_depth_texture,repeat_disable,filter_nearest;
uniform float clock;
uniform float rain;
uniform float night;
varying vec3 world;

void vertex(){
	vec2 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	VERTEX.y+=(.016*sin(clock*1.35+p.x*1.5+p.y*.74)
		+.011*sin(clock*1.88+p.y*2.35-p.x*.47))*(1.+rain*.52);
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

float surface_depth(vec2 uv,mat4 ip){
	float z=textureLod(zbuffer,uv,0.).r;
	vec4 pos=ip*vec4(uv*2.-1.,z,1.);
	return -pos.z/max(.00001,pos.w);
}

// Short, exponential screen-space march with two refinements near a hit.
// Invalid off-screen samples fall back to the sky's diffuse colour.
vec3 reflected_light(vec3 origin,vec3 dir,mat4 projection,mat4 inv_projection,vec3 sky){
	vec3 light=sky;
	float stride=.52;
	float previous=0.;
	float distance_along=.37;
	for(int i=0;i<8;i++){
		vec3 ray=origin+dir*distance_along;
		vec4 clip=projection*vec4(ray,1.);
		if(clip.w<=0.) break;
		vec2 uv=clip.xy/clip.w*.5+.5;
		if(any(lessThan(uv,vec2(.002)))||any(greaterThan(uv,vec2(.998)))) break;
		float delta=-ray.z-surface_depth(uv,inv_projection);
		if(delta>.0){
			float lo=previous;
			float hi=distance_along;
			for(int k=0;k<2;k++){
				float mid=(lo+hi)*.5;
				ray=origin+dir*mid;
				clip=projection*vec4(ray,1.);
				uv=clip.xy/clip.w*.5+.5;
				if(-ray.z>surface_depth(uv,inv_projection)) hi=mid; else lo=mid;
			}
			clip=projection*vec4(origin+dir*hi,1.);
			uv=clip.xy/clip.w*.5+.5;
			vec2 edge=min(uv,1.-uv);
			float weight=smoothstep(.0,.09,min(edge.x,edge.y))*(1.-smoothstep(.76,2.4,delta/stride));
			light=mix(sky,textureLod(scene,uv,0.).rgb,weight);
			break;
		}
		previous=distance_along;
		distance_along+=stride;
		stride*=1.54;
	}
	return light;
}

void fragment(){
	vec2 p=world.xz;
	vec2 footprint=fwidth(p);
	float near_water=1.-smoothstep(.032,.137,max(footprint.x,footprint.y));
	float depth=clamp(surface_depth(SCREEN_UV,INV_PROJECTION_MATRIX)+VERTEX.z,0.,12.);
	float wet=smoothstep(.01,.6,depth);
	vec2 flow=vec2(.01,-.046)*clock;
	float a=texture(grain,p*vec2(.094,.22)+flow).r;
	float b=texture(grain,p*vec2(.27,.115)-flow.yx*.72).r;
	float c=texture(grain,vec2(p.x*.31-p.y*.27,p.y*.86+p.x*.15)+flow*1.8).r;
	float d=texture(grain,p*vec2(.51,1.33)+vec2(.034,-.13)*clock).r;
	vec2 slope=vec2(.094,-.082)*(a-b)+near_water*vec2(.045*(c-.5),.078*(c-.5)+.045*(d-.5));
	slope+=.013*vec2(cos(clock*1.35+p.x*1.5+p.y*.74),cos(clock*1.88+p.y*2.35-p.x*.47));
	if(rain>.01 && near_water>.001){
		vec2 cell=p*2.24;
		vec2 id=floor(cell);
		float offset=fract(sin(dot(id,vec2(13.71,79.18)))*15832.45);
		float age=fract(clock*1.84+offset*9.);
		vec2 delta=fract(cell)-.5+.24*(vec2(offset,fract(offset*9.))-.5);
		float radius=length(delta)-age*.43;
		float ring=sin(radius*49.)*(1.-smoothstep(.0,.114,abs(radius)));
		slope+=rain*delta*ring*.43*(1.-age)*near_water;
	}
	vec3 n=normalize((VIEW_MATRIX*vec4(slope.x,1.,slope.y,0.)).xyz);
	NORMAL=n;
	vec3 ray=reflect(-VIEW,n);
	float facing=clamp(dot(n,VIEW),0.,1.);
	float fresnel=.125+.71*pow(1.-facing,3.);
	vec3 sky=mix(vec3(.216,.312,.369),vec3(.024,.043,.09),night)*(1.-rain*.42);
	vec3 reflected=reflected_light(VERTEX,ray,PROJECTION_MATRIX,INV_PROJECTION_MATRIX,sky);
	vec2 distort=(VIEW_MATRIX*vec4(slope.x,0.,slope.y,0.)).xy;
	vec2 refraction=SCREEN_UV+distort*.23*wet;
	if(surface_depth(refraction,INV_PROJECTION_MATRIX)<-VERTEX.z) refraction=SCREEN_UV;
	vec3 bottom=textureLod(scene,refraction,0.).rgb;
	float transmission=exp(-depth*1.17);
	float littoral=1.-smoothstep(.05,2.38,depth);
	float caustic=smoothstep(.004,.111,abs(a+b-.997));
	bottom*=mix(vec3(.53,.86,.81),vec3(1.),transmission)*(1.+(.5-caustic)*.27*near_water);
	// Glacial green channel, silty gold shallows and broken bands of foam.
	float current=smoothstep(.31,.71,.36*a+.64*b);
	vec3 body=mix(vec3(.013,.072,.089),vec3(.035,.148,.148),current);
	body=mix(body,vec3(.135,.191,.111),littoral);
	float edge=smoothstep(.023,.136,depth)*(1.-smoothstep(.18,.42+.37*a,depth));
	float foam=edge*smoothstep(.39,.71,.63*a+.37*c);
	float flecks=smoothstep(.637,.764,c*.38+d*.62)*wet*near_water;
	ALBEDO=body*(1.-transmission)*(1.-fresnel)+vec3(.59,.66,.54)*(foam*.51+flecks*.17);
	EMISSION=bottom*transmission*(1.-fresnel)+reflected*fresnel;
	ROUGHNESS=.32-.085*near_water+rain*.127+.24*foam;
	SPECULAR=.28;
	ALPHA=1.;
}
