// x 为机器号，y 为洗、等转烘、烘、待取，z 为已经过的秒数。w 是走近的机位。
uniform vec4 wash_cycle=vec4(0.);
varying flat vec2 drum_id;

float linen_oval(vec2 p,vec2 size){
	vec2 uv=p/size;
	return 1.-smoothstep(.86,1.05,dot(uv,uv));
}

vec3 drum_glass(vec2 at, vec3 eye, vec3 n, float dusk){
	float id=drum_id.x;
	bool dry=drum_id.y>0.;
	bool chosen=wash_cycle.x==id;
	bool loaded=chosen && ((wash_cycle.y>2.)==dry || id>5.);
	bool moving=loaded && (wash_cycle.y==1. || wash_cycle.y==3.);
	bool picking=wash_cycle.w==id && !dry;
	float t=loaded?wash_cycle.z:0.;
	float r=length(at);
	float theta=atan(at.y,at.x+.0001);
	float rad=sin(15.*theta+id*1.37);
	float depth=smoothstep(-1.,.84,at.y);
	vec3 inside=mix(vec3(.245,.413,.497),vec3(.086,.194,.255),depth);
	// 机内不锈钢、密封圈和观察窗的厚度。
	inside+=vec3(.176,.229,.242)*smoothstep(.53,.74,r)*(.96-.24*rad);
	inside*=1.-.55*smoothstep(.712,.782,r);
	inside+=vec3(.077,.096,.118)*smoothstep(.79,.88,r);
	float rot=moving?(wash_cycle.y==1.?1.96*sin(t*2.4):t*3.86):0.;
	float ca=cos(rot),sa=sin(rot);
	vec2 q=mat2(vec2(ca,sa),vec2(-sa,ca))*at;
	if(loaded || (!chosen && mod(id+(dry?2.:.0),3.)<1.)){
		// 主角的红围巾和奶油色条纹。其他格子只在门底露出卷着的同色小毛巾。
		vec3 wool=loaded?vec3(.88,.246,.163):(dry?vec3(.91,.659,.444):vec3(.365,.667,.681));
		float height=loaded?.375:.628;
		vec2 fold=vec2(q.x,q.y+height-.18*sin(q.x*4.+id));
		float curve=linen_oval(fold,vec2(.86,.278));
		float rows=linen_oval(vec2(q.x+.184,q.y+height+.16+.081*cos(q.x*5.)),vec2(.641,.229));
		float stripe=1.-smoothstep(.035,.062,abs(abs(fold.x+.194*fold.y)-.328));
		vec3 cloth=mix(wool,vec3(.999,.896,.704),stripe*.87)*(.854+.12*cos(fold.y*13.));
		inside=mix(inside,wool*vec3(.78,.74,.73),rows);
		inside=mix(inside,cloth,curve);
	}
	if(loaded && wash_cycle.y==1.){
		float water=.06+.08*sin(3.8*at.x+t*4.)-.046*sin(9.*at.x-t*2.);
		inside=mix(inside,vec3(.249,.793,.943),.35*(1.-smoothstep(water-.01,water+.01,at.y)));
		for(int i=0;i<12;i++){
			float j=float(i);
			float x=sin(j*32.+.2*sin(t*3.+j))*.729;
			float y=water+.74*fract(j*.39+t*.53)*fract(j*.91)-.079;
			float bubble=length(at-vec2(x,y));
			float size=.027+.053*fract(j*.308);
			inside+=vec3(.57,.624,.636)*(1.-smoothstep(.0,.026,abs(bubble-size)));
		}
	}
	if(loaded && wash_cycle.y>=3.){
		inside+=vec3(.371,.153,.03)*(.94+.06*sin(t*4.))*(.6+.4*rad*r);
	}
	float shine=linen_oval(at-vec2(-.316,.537),vec2(.322,.086))*.35;
	shine+=linen_oval(at-vec2(-.608,.383),vec2(.064,.068))*.56;
	shine+=smoothstep(.72,.87,r)*(1.-smoothstep(.87,.96,r))*(.33+.23*sin(2.*theta+.4));
	shine+=.27*pow(max(0.,dot(n,normalize(eye+vec3(-.7,1.,.2)))),14.);
	float reflect=1.-smoothstep(.073,.174,abs(at.y-.49*at.x-.35));
	inside+=vec3(.91,.977,1.)*(shine+.127*reflect);
	vec3 edgeTint=loaded?vec3(.922,.737,.344):picking?vec3(.545,1.,.907):vec3(.357,.542,.632);
	inside=mix(inside,edgeTint,smoothstep(.887,.935,r));
	inside*=1.-.088*dusk;
	return inside;
}
