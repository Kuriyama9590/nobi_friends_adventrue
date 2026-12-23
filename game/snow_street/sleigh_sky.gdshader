shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;

uniform float clock_s;
uniform vec3 moon;
uniform vec4 shooting;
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
	col+=vec3(.24,.208,.123)*exp2(-.38*r*r)+vec3(.28,.186,.042)*exp2(-max(.0,r-.94)*6.);
	col+=vec3(.018,.021,.03)*exp2(-abs(r-1.32)*36.);
	vec3 disk=mix(vec3(1.,.981,.841),vec3(.967,.782,.49),smoothstep(-.62,1.,q.y)*.84);
	float crater=1.-smoothstep(.21,.252,length(q-vec2(-.55,.342)));
	crater+=1.-smoothstep(.13,.165,length(q-vec2(-.232,.549)));
	crater+=1.-smoothstep(.17,.216,length(q-vec2(.491,-.401)));
	crater+=1.-smoothstep(.084,.11,length(q-vec2(.622,-.102)));
	disk-=vec3(.036,.051,.079)*(crater*.59+silk(q*3.)*.36);
	disk+=vec3(.074,.089,.112)*smoothstep(.84,.985,r);
	col=mix(col,disk,1.-smoothstep(.99,1.009,r));
	float haze=smoothstep(.34,.863,silk((w+vec2(-.017*t,3.3))*vec2(2.3,8.8)));
	col=mix(col,vec3(.704,.714,.898),.62*haze*smoothstep(.486,.993,w.y));
	// 流星抵近时，三束光带跟着同一条弧线，星屑脱离尾迹后逐渐下坠。
	float strength=shooting.w;
	if(strength>.001){
		vec2 d=p-shooting.xy;
		float k=shooting.z;
		float len=max(.0,-d.x);
		float v=d.y+k*len-.217*len*len;
		float width=.019+len*.034;
		float tail=exp2(-2.6*len)*(1.-smoothstep(.0,.015,d.x));
		float hot=exp2(-abs(v)*3.8/width);
		float ribbon=exp2(-abs(v-.06*len*sin(8.1*len-t*4.37))*7.41/width);
		ribbon+=exp2(-abs(v+.048*len*sin(5.2*len-t*3.35))*11.3/width);
		col+=strength*vec3(1.,.53,.072)*tail*(.445*ribbon+.49*hot+.26*exp2(-abs(v)*.65/width));
		col+=strength*vec3(1.,.84,.48)*tail*hot;
		col+=strength*(vec3(.84,.411,.044)*exp2(-length(d)*17.6)+vec3(1.,.867,.59)*spark(d,.146)*1.75);
		for(int i=0;i<2;i++){
			float j=float(i);
			vec2 bits=vec2(d.x*17.+2.9*t+j*.416,(v-.062*len*len)*19.+j*.529);
			vec2 cell=floor(bits);
			float roll=random2(cell+12.*j);
			vec2 flake=fract(bits)-vec2(.19+.6*roll,.16+.675*random2(cell-1.4));
			float driftbit=exp2(-abs(v)*10./max(.018,len+.28));
			col+=vec3(1.,.78,.267)*strength*tail*driftbit*spark(flake,.328)*roll*2.5;
		}
	}
	ALBEDO=pow(clamp(col,vec3(.004),vec3(1.32)),vec3(2.2));
}
