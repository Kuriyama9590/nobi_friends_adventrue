shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

uniform float clock_s;
uniform vec3 moon;
uniform vec4 shooting;
uniform vec4 curve;
uniform float height_shift;
uniform float drift;

void vertex(){
	POSITION=vec4(VERTEX.xy,0.00033,1.);
}
float random2(vec2 p){
	vec3 q=fract(vec3(p.x,p.y,p.x)*vec3(.1031,.1030,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float mist(vec2 p){
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	vec2 u=floor(p);
	return mix(mix(random2(u),random2(u+vec2(1,0)),f.x),mix(random2(u+vec2(0,1)),random2(u+1.),f.x),f.y);
}
float silk(vec2 p){
	return .58*mist(p)+.27*mist(2.1*p)+.15*mist(4.8*p);
}
float spark(vec2 d,float extent){
	vec2 q=abs(d)/extent;
	float core=dot(q,q);
	return exp2(-core*23.)+.59*exp2(-6.3*(min(q.x,q.y)*7.+max(q.x,q.y)))+.08*exp2(-core*.91);
}
float stars(vec2 p,float density,float time,float blink){
	vec2 grid=p*density;
	vec2 k=floor(grid);
	float t=random2(k+7.718);
	vec2 f=fract(grid)-.19-.62*vec2(t,random2(k-5.34));
	float e=.65+.34*sin(time*blink*(.6+t*.4)+t*65.);
	float size=.061+.137*t*t;
	float point=density>28.?exp2(-dot(f,f)*844.):spark(f,size);
	return smoothstep(.39,.77,t)*point*e;
}
void fragment(){
	float aspect=VIEWPORT_SIZE.x/VIEWPORT_SIZE.y;
	vec2 u=SCREEN_UV;
	vec2 p=vec2((u.x-.5)*aspect,u.y);
	vec2 w=p+vec2(drift,height_shift);
	float t=clock_s;
	float horizon=smoothstep(-.06,1.27,w.y);
	vec3 col=mix(vec3(.055,.09,.245),vec3(.275,.509,.743),horizon);
	col+=vec3(.424,.162,.087)*smoothstep(.54,1.24,w.y);
	// 两道薄薄的云幔沿山谷从青色过渡到紫蓝。
	float curl=.054*sin(w.x*4.24+t*.132)+.024*sin(w.x*8.75+t*.072);
	float a=w.y+curl+.074*sin(5.12*w.x+.15*t);
	float cloud=silk(w*vec2(2.35,4.7)+vec2(t*.013,0.));
	float band=exp2(-23.*pow(abs(a-.373),2.));
	col+=vec3(.046,.24,.238)*band*cloud*(.57+.43*mist(vec2(w.x*32.+a*.4,t*.12)));
	col+=vec3(.141,.074,.165)*smoothstep(.51,.978,silk(w*3.+vec2(9.71,-.017*t)));
	col+=vec3(.87,.907,1.)*stars(w,36.,t,2.07);
	col+=vec3(1.,.837,.551)*stars(w+7.2,14.,t,1.91);
	col+=vec3(.907,.82,.713)*stars(w-4.9,6.2,t,1.54)*.81;
	// 绕着月亮的两圈淡淡光晕。边缘有浅凹坑，避开纯白的一块。
	vec2 q=(p-moon.xy)/max(.01,moon.z);
	float r=length(q);
	col+=vec3(.13,.119,.088)*exp2(-.42*r*r)+vec3(.17,.121,.056)*exp2(-max(.0,r-.94)*5.);
	col+=vec3(.018,.021,.03)*exp2(-abs(r-1.32)*36.);
	vec3 disk=mix(vec3(1.,.981,.841),vec3(.967,.782,.49),smoothstep(-.62,1.,q.y)*.84);
	float crater=1.-smoothstep(.21,.252,length(q-vec2(-.55,.342)));
	crater+=1.-smoothstep(.13,.165,length(q-vec2(-.232,.549)));
	crater+=1.-smoothstep(.17,.216,length(q-vec2(.491,-.401)));
	crater+=1.-smoothstep(.084,.11,length(q-vec2(.622,-.102)));
	disk-=vec3(.036,.051,.079)*(crater*.59+silk(q*3.)*.36);
	disk+=vec3(.074,.089,.112)*smoothstep(.84,.985,r);
	float feather=max(.01,fwidth(r)*.65);
	col=mix(col,disk,1.-smoothstep(1.-feather,1.+feather,r));
	float haze=smoothstep(.34,.863,silk((w+vec2(-.017*t,3.3))*vec2(2.3,8.8)));
	col=mix(col,vec3(.704,.714,.898),.62*haze*smoothstep(.486,.993,w.y));
	// 余辉沿已走过的轨迹变宽、剥落。过了月亮以后，只剩被风吹弯的一小缕冷光。
	if(shooting.w>.001){
		vec2 d=p-shooting.xy;
		float x=p.x/shooting.z;
		float life=max(.0,-d.x/shooting.z);
		float dy=p.y-(curve.x+x*(curve.y+x*(curve.z+x*curve.w)));
		float slope=curve.y+x*(2.*curve.z+x*3.*curve.w);
		float base=dy*inversesqrt(1.+slope*slope);
		float flow=19.*x-3.74*t;
		float puff=(.38+.62*mist(vec2(flow*.406,life*3.12-.53*t)));
		float lift=life*life*(.068+.043*sin(6.12*x+t*.819));
		float fall=base-lift;
		float gate=shooting.w*(1.-smoothstep(.0,.013,d.x))*smoothstep(-.967,-.744,x);
		float fade=gate*exp2(-2.62*life)*(1.-smoothstep(.723,1.43,life));
		float width=.003+life*(.026+.017*puff);
		float lane=fall+.012*life*sin(flow);
		float blaze=exp2(-abs(lane)/width);
		float haze_w=exp2(-abs(fall)/(.024+.11*life));
		float a1=fall-life*(.042+.019*sin(7.*x+3.1*t));
		float a2=fall+life*(.077+.036*cos(9.12*x+2.37*t));
		float thread=exp2(-abs(a1)*2.91/width)+.74*exp2(-abs(a2)*2.72/width);
		col+=fade*vec3(.96,.54,.128)*(.51*haze_w*puff+.86*blaze+thread);
		col+=fade*vec3(1.,.893,.592)*(.55*thread+.92*blaze)*exp2(-4.64*life);
		col+=vec3(.193,.579,.988)*fade*(.21*haze_w+.59*exp2(-abs(a2)/width));
		// 星核先亮起，掠过弧顶时收窄。主星芒缓缓旋转，十字光和尾巴不会一齐平移。
		float pulse=.93+.061*sin(t*6.4)+.036*cos(15.3*t);
		float angle=.416*t+.087*sin(t*3.76);
		vec2 twist=mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)))*d;
		float dist=length(d);
		float star=spark(twist*vec2(1.4,.81),.136*pulse);
		star+=.72*spark(vec2(.71*(twist.x+twist.y),.71*(twist.x-twist.y)),.08*pulse);
		col+=shooting.w*(vec3(.841,.427,.039)*exp2(-dist*26.7)+vec3(.21,.191,.164)*exp2(-dist*9.7));
		col+=shooting.w*vec3(1.,.923,.786)*(1.31*star+exp2(-dist*dist*3941.));
	}
	ALBEDO=pow(clamp(col,vec3(.004),vec3(1.32)),vec3(2.2));
}
