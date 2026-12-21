shader_type spatial;
render_mode cull_disabled;
uniform sampler2D surface : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float rain = 0.0;
uniform float night = 0.0;
uniform float clock = 0.0;
varying vec3 world;
varying vec3 axis;

void vertex() {
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	axis=abs(MODEL_NORMAL_MATRIX*NORMAL);
}

void fragment() {
	// Project in world metres. Thin fibres fade at play distance while the
	// broad water marks stay anchored to the canvas below the straps.
	vec3 weights = pow(axis,vec3(5.0));
	weights /= max(dot(weights,vec3(1.0)),.00001);
	vec3 wp=world*.664;
	vec3 linen=texture(surface,wp.zy).rgb*weights.x
		+texture(surface,wp.xz).rgb*weights.y+texture(surface,wp.xy).rgb*weights.z;
	vec2 coord=vec2(world.z+world.x*.43,world.y+world.x*.12);
	float stain=texture(grain,coord*.164).r;
	float streak=texture(grain,coord*vec2(1.435,.128)).r;
	float thread=texture(grain,coord*5.72).r;
	float hem=1.-smoothstep(.05,.81,world.y+.19*stain);
	float damp=clamp(rain*(.77+.42*streak)+hem*.38,0.,1.);
	float wicking=smoothstep(.57,.74,.56*streak+.44*stain);
	float wrinkle=texture(grain,coord*vec2(.55,.21)+vec2(.0031*sin(clock+world.z),0.)).r;
	vec3 weave=clamp(linen/vec3(.39,.248,.111),vec3(.26),vec3(1.94));
	vec3 canvas=COLOR.rgb*mix(vec3(1.),weave,.53);
	ALBEDO=canvas*(.792+.296*stain+.127*thread-.12*wicking)*(1.-damp*.215);
	BACKLIGHT=ALBEDO*(.234+.079*night);
	ROUGHNESS=clamp(.894-.376*damp-.102*streak,.3,.96);
	SPECULAR=.19+.09*damp;
	float height=.0021*dot(weave,vec3(.3,.57,.13))+.014*wrinkle+.00064*thread;
	vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
	vec3 tx=cross(dy,NORMAL),ty=cross(NORMAL,dx);
	float det=dot(dx,tx);
	NORMAL=normalize(max(abs(det),1e-8)*NORMAL-sign(det)*(dFdx(height)*tx+dFdy(height)*ty));
}
