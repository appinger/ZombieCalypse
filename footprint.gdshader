shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform bool map_grid=false;
uniform vec3 tint:source_color;
varying vec3 world;
void vertex(){
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec2 edge=min(UV,1.-UV);
	float d=min(edge.x,edge.y);
	if(map_grid){
		vec2 line=abs(fract(world.xz)-.5)/max(fwidth(world.xz),vec2(.0001));
		float opacity=1.-smoothstep(.15,.95,min(line.x,line.y));
		ALBEDO=d<.003?vec3(.86,.43,.12):vec3(.83,.78,.58);
		ALPHA=d<.003?.89:.3*opacity;
	}else{
		ALBEDO=tint;
		ALPHA=d<.016?.97:.24;
	}
}
