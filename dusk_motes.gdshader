shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;

uniform float clock;
uniform float night;
uniform float rain;
varying float strength;
varying vec3 tint;

void vertex() {
	float id = INSTANCE_CUSTOM.r;
	float u = clock * (.68 + id*.54);
	vec3 anchor = MODEL_MATRIX[3].xyz;
	vec3 drift = vec3(sin(u*.55+id*110.),sin(u+id*172.)*.29,cos(u*.38+id*91.));
	float blink = .5+.5*sin(u*1.61+id*82.);
	float firefly = night * smoothstep(.5,.96,blink);
	anchor += drift + vec3(.38*sin(u*.87),.12*cos(u*1.18),.34*sin(u*.97));
	vec3 view = (VIEW_MATRIX*vec4(anchor,1.)).xyz;
	float r = (.085 + .124*id + .084*firefly) * smoothstep(1.,6.,-view.z);
	strength = (1.-rain)*(1.-smoothstep(26.,51.,-view.z))*(firefly + (1.-night)*.46*blink);
	tint = mix(vec3(1.,.73,.27),vec3(.69,1.,.22),night);
	POSITION = PROJECTION_MATRIX*vec4(view+VERTEX*r,1.);
}

void fragment() {
	float d = length(UV*2.-1.);
	ALBEDO = tint * (exp(-4.8*d)*.66 + 3.2*(1.-smoothstep(.035,.22,d)));
	ALPHA = strength;
}
