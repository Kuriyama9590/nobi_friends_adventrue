shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_disabled;

uniform float clock;
uniform float strength;
uniform float phase;
varying vec2 offset;

float hash(vec2 p) {
	vec3 h = fract(p.xyx*vec3(.1031,.103,.0973));
	h += dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}

float fleck(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash(cell), hash(cell+vec2(1.,0.)), f.x),
		mix(hash(cell+vec2(0.,1.)), hash(cell+vec2(1.,1.)), f.x), f.y);
}

void vertex() {
	// 以轮斗出水处为零点，纵向是随水流向南的米数。
	offset = VERTEX.xz+vec2(.48,.83);
}

void fragment() {
	vec2 p = offset;
	float d = max(0.,p.y);
	p.x -= .16*d;
	vec2 run = vec2(p.x,p.y-clock*1.27);
	float warp = fleck(run*vec2(5.5,3.3));
	float edge = fleck(run*vec2(21.,15.)+warp*1.7);
	float detail = fleck(run*vec2(49.,29.)-warp*2.);
	float white = warp*.44+edge*.38+detail*.18;
	float swirl = smoothstep(.44,.68,white);
	float spread = abs(p.x+.11*(warp-.5))-.46-.075*d;
	float trail = (1.-smoothstep(-.30,.19,spread))*(1.-smoothstep(.15,3.5,d));
	float foam = smoothstep(-.23,.03,p.y)*trail*swirl;
	float pulse = .85+.15*cos(phase*6.2831853);
	float lip = min(abs(p.y),abs(p.y+2.24)*1.7);
	float contact = (1.-smoothstep(.0,.23,lip))*(1.-smoothstep(-.04,.12,spread));
	float fringe = abs(abs(offset.x)-.54+(warp-.5)*.13);
	float sides = (1.-smoothstep(.00,.09,fringe))*(1.-smoothstep(.94,1.32,abs(p.y+1.12)));
	float boundary = smoothstep(-.76,-.60,offset.x)*(1.-smoothstep(1.39,1.69,offset.x));
	float amount = max(contact*pulse, sides*.46)*(.48+.52*swirl);
	ALBEDO = mix(vec3(.22,.66,.70),vec3(.95,1.,.94),smoothstep(.27,.68,white));
	ALPHA = clamp(foam*strength+amount*(.33+.67*strength),0.,.91)*boundary;
}
