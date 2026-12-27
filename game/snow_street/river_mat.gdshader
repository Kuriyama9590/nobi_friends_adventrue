shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 dye : source_color=vec3(.68,.19,.23);
uniform float dusk;

void fragment(){
	vec2 uv=UV;
	vec2 edge=min(uv,1.-uv)*vec2(3.65,2.65);
	vec2 pattern=uv*vec2(19.,14.);
	vec2 ribbon=smoothstep(vec2(.45),vec2(.55),fract(pattern));
	float line=.31*(ribbon.x+ribbon.y);
	float seam=min(edge.x,edge.y);
	float border=(1.-smoothstep(.045,.056,seam))+.58*step(.085,seam)*(1.-step(.101,seam));
	float thread=sin(uv.x*973.)*sin(uv.y*731.);
	vec3 fabric=mix(vec3(.94,.81,.63),dye,clamp(line+border,0.,1.));
	ALBEDO=fabric*(1.+.038*thread)*mix(vec3(1.),vec3(.58,.61,.78),dusk);
}
