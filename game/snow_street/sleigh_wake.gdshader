shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled, blend_add, depth_draw_never;
uniform float clock_s;

// 一根亮芯，两束弯曲的细丝，外围的暖光比芯线散得更快。
void fragment(){
	float age=UV.x;
	float side=COLOR.b*2.-1.;
	float phase=age*19.+side*1.84-clock_s*1.67;
	float y=UV.y-.072*sin(phase)*age;
	float width=max(fwidth(y)*.62,.039-.018*age);
	float core=exp2(-abs(y)*1.28/width);
	float spread=.06+.26*sin(age*2.75);
	float thread=exp2(-abs(y-spread*sin(phase*.81))*2.1/width);
	thread+=.72*exp2(-abs(y+spread*cos(phase*.73))*2.45/width);
	float soft=exp2(-y*y*12.5);
	float veil=exp2(-abs(y)*9.7);
	float tail=pow(max(.0,1.-age),1.34)*smoothstep(.0,.017,age);
	ALBEDO=vec3(1.,.44,.066)*(.197*soft+.49*veil)+vec3(1.,.79,.365)*(core*1.76+thread*.769);
	ALPHA=COLOR.a*tail;
}
