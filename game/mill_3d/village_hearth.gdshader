shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

// 烟道口是锚点，微风让烟缕越升越偏向东面。共用镇上的时间，不读取系统时钟。
uniform float breeze;
uniform float night;
varying float age;
varying float offset;

void vertex(){
	vec3 origin=MODEL_MATRIX[3].xyz;
	offset=origin.x*.17+origin.z*.084;
	age=fract(breeze*.207+float(INSTANCE_ID)/9.+offset);
	float gust=sin(2.2*breeze-8.*age+offset);
	vec3 drift=vec3(1.76*age*age+gust*.19*age,3.65*age,.33*age*cos(offset+age*5.));
	vec3 center=(VIEW_MATRIX*vec4(origin+drift,1.)).xyz;
	center.xy+=VERTEX.xy*(.62+age*2.15);
	POSITION=PROJECTION_MATRIX*vec4(center,1.);
}
void fragment(){
	vec2 p=(UV-.5)*2.;
	float curl=sin(offset+age*7.+4.*p.y+2.*p.x);
	p.x+=.13*curl;
	p.y+=.11*sin(offset+age*8.+p.x*5.);
	float density=1.-smoothstep(.06,1.,dot(p,p));
	float fade=smoothstep(0.,.14,age)*(1.-smoothstep(.38,1.,age));
	ALBEDO=mix(vec3(.94,.89,.76),vec3(.59,.66,.79),night);
	ALPHA=density*fade*mix(.24,.085,night);
}
