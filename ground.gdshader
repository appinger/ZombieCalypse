shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable,filter_linear_mipmap;
uniform sampler2D grass_tex : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D soil_tex : source_color,repeat_enable,filter_linear_mipmap_anisotropic;
uniform bool use_grass=false;
uniform bool use_soil=false;
uniform sampler2D wear_tex : repeat_disable,filter_linear;
uniform sampler2D footing_tex : hint_default_black,repeat_disable,filter_linear_mipmap;
uniform sampler2D valley_tex : repeat_disable,filter_linear;
uniform sampler2D lane_tex : repeat_disable,filter_linear;
uniform bool valley_enabled=false;
uniform float extent=66.;
uniform float rain = 0.0;
uniform float night;
uniform float clock;
varying vec3 world;

void vertex(){world=VERTEX;}

// Blend two incommensurate rotations so a small albedo tile does not repeat
// recognisably across the entire clearing when zoomed out.
vec3 tiled(sampler2D source,vec2 p,float blend){
	vec2 other=mat2(vec2(.614,.789),vec2(-.789,.614))*p*.71;
	return mix(texture(source,p).rgb,texture(source,other).rgb,blend);
}

void fragment(){
	vec2 p=world.xz;
	// Metres per fragment. Fade pebble relief into broad masses of colour
	// at strategy zoom and on the far side of the valley.
	float footprint=max(length(dFdx(p)),length(dFdy(p)));
	float relief=1.-smoothstep(.015,.102,footprint);
	float broad=texture(grain,p*.009).r;
	float small=texture(grain,p*.104).r;
	float detail=mix(.5,texture(grain,p*1.04).r,relief);
	float litter=texture(grain,p*.32).r;
	float shoal=COLOR.g;
	float woods=COLOR.b;
	vec2 uv=p/(extent*2.)+.5;
	float wear=texture(wear_tex,uv).r;
	float fray=(small-.5)*.46+(litter-.5)*.32+(detail-.5)*.21;
	float path=smoothstep(.07,.89,wear+fray);
	vec4 valley=vec4(0.);
	if (valley_enabled) {
		valley=texture(valley_tex,uv);
		vec2 lane=texture(lane_tex,uv).rg;
		valley*=1.-smoothstep(.06,.91,lane.g+.21*(litter-.5));
		path=max(path,smoothstep(.14,.94,max(valley.b,lane.r*.86)+fray)*.96);
	}
	// The same low-frequency landforms control tuft shape and colour in
	// landscape.gd. Meadows shade into damp hollows and sun-dried ridges.
	float blend=smoothstep(.19,.82,broad);
	float meadow=smoothstep(.26,.82,COLOR.r+.44*(broad-.5)+.22*(small-.5));
	float tall=smoothstep(.47,.79,COLOR.a+.31*(small-.5));
	float bracken=smoothstep(.52,.92,COLOR.r+.67*(broad-.5)+.32*(litter-.5));
	vec3 grass=mix(vec3(.045,.087,.052),vec3(.132,.169,.052),meadow);
	grass=mix(grass,vec3(.221,.178,.073),bracken*.81);
	grass*=1.-.19*tall;
	vec3 soil=mix(vec3(.128,.074,.047),vec3(.315,.199,.106),blend);
	if(use_grass){
		vec3 cover=tiled(grass_tex,p*.091,blend);
		float value=dot(cover,vec3(.28,.58,.14));
		grass=mix(grass,cover*vec3(.69,.85,.96),.23)*clamp(.71+value*1.82,.77,1.24);
	}
	if(use_soil){
		vec3 rock=tiled(soil_tex,p*.114,blend);
		soil=mix(soil,rock*vec3(.84,.84,.83),.58)*(.84+.29*broad);
	}
	// Wheel hollows in old gravel lanes are baked into the road mask.
	// Only foot traffic and real buildings alter the separate wear mask.
	float rut=valley.g*(1.-smoothstep(.01,.18,valley.r))*path;
	float verge=path*(1.-path)*4.;
	soil*=1.-.16*rut;
	vec3 rgb=mix(grass,soil,path);
	rgb*=1.-.19*verge;
	rgb=mix(rgb,vec3(.043,.061,.041)*(.71+.55*broad),woods*.64);
	float bank=smoothstep(.08,.81,shoal+.3*(small-.5));
	vec3 silt=mix(vec3(.188,.143,.097),vec3(.083,.098,.079),smoothstep(.13,.74,shoal));
	rgb=mix(rgb,silt*(.74+.46*small),bank);
	float grit=litter*.58+detail*.42;
	float stone=smoothstep(.626,.74,grit);
	rgb=mix(rgb,vec3(.35,.29,.224),stone*(.045+shoal*.46+path*.14+.25*verge));
	float damp=1.-smoothstep(-.61,-.12,world.y+.13*(detail-.5));
	float pooling=rain*smoothstep(.47,.66,broad+.32*(small-.5)+.11*rut)*max(path,shoal);
	float pavement=0.;
	float spore=0.;
	if(valley_enabled){
		float blight=smoothstep(.04,.88,valley.a+(small-.5)*.28);
		vec3 charcoal=vec3(.134,.234,.303)*dot(rgb,vec3(.28,.62,.10));
		rgb=mix(rgb,charcoal,blight*.94);
		pavement=smoothstep(.37,.69,valley.r+.62*(small-.5)+.57*(detail-.5)+.23*(broad-.5));
		// Broken white paint and rain collect on the same road. Cracks use
		// warped, interrupted contour lines in ground space to avoid tiling.
		float seam=texture(grain,p*.14+vec2(litter,small)*.021).r;
		float crack=(1.-smoothstep(.006,.026,abs(seam-.49)))*smoothstep(.32,.54,small)*relief;
		float repair=smoothstep(.59,.62,seam+.13*(detail-.5));
		float spread=texture(grain,p*.069+vec2(seam,small)*.013).r;
		float decay=blight*smoothstep(.46,.69,spread+.13*(litter-.5));
		float bruise=1.-smoothstep(.017,.095,abs(seam-.52));
		spore=decay*bruise*smoothstep(.53,.73,small+.17*(detail-.5))*(1.-pavement*.63);
		rgb=mix(rgb,vec3(.059,.021,.018)*(.66+grit),decay*.48);
		vec3 asphalt=mix(vec3(.073,.073,.065),vec3(.139,.15,.147),small);
		asphalt*=.82+.37*litter-.21*repair;
		asphalt=mix(asphalt,vec3(.66,.59,.42),valley.g*smoothstep(.37,.68,.59*small+.41*detail)*smoothstep(.24,.56,seam));
		asphalt*=1.-crack*.82;
		rgb=mix(rgb,asphalt*(1.-.26*blight),pavement);
		rgb=mix(rgb,vec3(.235,.039,.013),spore*.93);
		pooling=max(pooling,pavement*(.28+rain*.72)*smoothstep(.41,.6,seam));
	}
	float ripples=.5;
	if(rain>.01) ripples=texture(grain,p*.71+vec2(clock*.05,clock*.14)).r;
	float sill=textureLod(footing_tex,uv,.75).r;
	float soft=textureLod(footing_tex,uv,2.38).r;
	float apron=textureLod(footing_tex,uv,3.55).r;
	float footing=min(.77,(sill*.47+soft*.36+apron*.32)*(.88+.24*detail));
	rgb*=1.-footing*vec3(.99,.97,.89);
	// Broad, slow cloud shadows and broken shafts of sunlight in the canopy.
	// Sample in world metres so the light stays put when the camera rotates.
	if(valley_enabled){
		vec2 cloud_uv = (p-vec2(.34,.10)*clock)*.0042;
		float overcast = textureLod(grain,cloud_uv,2.4).r;
		float gap = textureLod(grain,p*.026+vec2(-.005,.001)*clock,1.9).r;
		float shaft = smoothstep(.47,.67,overcast*.74+gap*.26);
		float leaf = smoothstep(.31,.64,gap+.14*(small-.5));
		float shade = mix(.70+.43*shaft,.55+.55*leaf,woods);
		float green = (1.-path)*(1.-pavement)*(1.-shoal);
		rgb*=mix(vec3(1.),vec3(.82,1.,.98),green*.82);
		rgb*=mix(vec3(1.),mix(vec3(.91,.97,1.12),vec3(1.09,1.025,.93),shaft)*shade,(1.-rain)*(1.-night));
	}
	pooling*=1.-footing;
	ALBEDO=rgb*(.72+.56*grit)*(1.-rain*.23-pooling*.23-.21*damp)*(1.-.15*woods);
	ROUGHNESS=max(.09,.93-.33*rain-.42*pooling-.16*damp-.1*pavement);
	SPECULAR=.19+.42*pooling;
	EMISSION=vec3(.151,.027,.009)*spore*(.18+night*.9)*(.93+.07*sin(clock*1.7+p.x));
	// Procedural mesh has no UV tangents. Perturb the actual world normal.
	vec3 wrinkle=vec3((detail-.5)*(.36-pooling*.27),0.,(litter-.5)*.24+pooling*(ripples-.5)*.2)*relief;
	NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(wrinkle,0.)).xyz);
}
