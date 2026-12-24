shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;

uniform float light = 0.677;
uniform float blink = 0.0;
uniform vec2 lids = vec2(0.);
uniform vec2 glance = vec2(0.);
varying vec3 wp;
varying vec3 wn;
varying vec3 lp;
varying vec3 ln;

float hash(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1.,0.)),f.x),mix(hash(i+vec2(0.,1.)),hash(i+1.),f.x),f.y);
}

void vertex(){
	if(abs(UV.x+4.)<.08){
		float lid=mix(lids.x,lids.y,COLOR.b);
		VERTEX.zy+=vec2(UV.x+4.,UV.y)*lid;
	}
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=MODEL_NORMAL_MATRIX*NORMAL;
	lp=VERTEX;
	ln=NORMAL;
}

float tuft(vec2 p){
	return (noise(p)-.5)*(1.-smoothstep(.42,1.65,length(fwidth(p))));
}

float spot(vec2 xy,vec2 anchor,vec2 radius){
	vec2 d=(xy-anchor)/radius;
	return exp2(-1.44*dot(d,d));
}

// 额头、颊部和下颌的浅毛连成一片。吻端的褐色鼻镜只有上缘带一点月光。
vec3 markings(vec3 c,vec3 p,float fiber){
	vec2 xy=p.xy;
	float fuzz=fiber*.004;
	vec2 orbit=vec2(.667,1.444);
	float brow=spot(xy+fuzz,orbit+vec2(-.001,.036),vec2(.056,.02));
	float brow_edge=spot(xy+fuzz,orbit+vec2(-.011,.032),vec2(.047,.011));
	float cheek=spot(xy+fuzz,vec2(.659,1.385),vec2(.095,.057));
	float orbital=spot(xy+fuzz,orbit,vec2(.051,.037));
	c=mix(c,vec3(1.,.796,.534),brow*.69);
	c=mix(c,vec3(1.,.854,.587),brow_edge*.71);
	c=mix(c,vec3(1.,.763,.522),cheek*.68);
	c=mix(c,vec3(.596,.263,.159),.43*orbital);
	float side=abs(p.z);
	float seam=1.276+.032*(1.-smoothstep(.793,.895,p.x))+.002*smoothstep(.919,.962,p.x);
	float jaw=1.-smoothstep(1.313,1.376,p.y+(p.x-.727)*.268+fuzz);
	float chin=smoothstep(.705,.809,p.x)*(1.-smoothstep(seam+.003,seam+.043,p.y+fuzz));
	c=mix(c,vec3(1.,.906,.746),max(jaw*.94,chin));
	float muzzle=smoothstep(.877,.927,p.x-.015*smoothstep(.018,.066,side)+.32*(p.y-1.337)+fuzz*.5);
	muzzle*=smoothstep(seam+.015,seam+.04,p.y);
	c=mix(c,vec3(.31,.164,.176),muzzle);
	c+=vec3(.29,.208,.153)*spot(vec2(p.x,side),vec2(.929,.032),vec2(.012,.022))*smoothstep(1.337,1.368,p.y);
	float line=smoothstep(.79,.838,p.x)*(1.-smoothstep(.001,.0035,abs(p.y-seam)));
	c=mix(c,vec3(.354,.161,.144),line*.85);
	return c;
}

vec3 eyes(vec3 p,float index){
	float lid=mix(lids.x,lids.y,index);
	float look=mix(glance.x,glance.y,index);
	vec2 q=(p.xy-vec2(.167,.204))/vec2(.031,.025);
	q.y+=q.x*.1;
	float frame=sqrt(max(.001,1.-q.x*q.x));
	vec2 iris=q-vec2(.126+look,.021+.039*look);
	vec3 chestnut=mix(vec3(.136,.074,.099),vec3(.659,.329,.126),smoothstep(.41,.91,length(iris)));
	chestnut=mix(vec3(.135,.069,.09),chestnut,1.-smoothstep(-.82,.13,iris.y));
	chestnut+=vec3(.188,.2,.255)*spot(iris,vec2(.05,.5),vec2(.78,.37));
	vec3 shine=vec3(1.15,1.08,.946)*(1.-smoothstep(.172,.265,length(iris-vec2(-.24,.34))));
	shine+=vec3(.838,.938,1.)*(1.-smoothstep(.083,.14,length(iris-vec2(.276,.091))));
	chestnut+=shine*(1.-smoothstep(.12,.61,lid));
	float lash=smoothstep(frame*.49,frame*.875,abs(q.y-.04));
	return mix(chestnut,vec3(.179,.079,.084),max(lash,lid*.9));
}

void fragment(){
	vec3 eye=normalize(CAMERA_POSITION_WORLD-wp);
	vec3 n=normalize(wn);
	vec3 c=COLOR.rgb;
	float part=-UV.x;
	bool skull=abs(part-3.)<.15;
	bool coat=part>.5 && abs(part-4.)>.2;
	bool cornea=abs(part-4.)<.2;
	bool neck=abs(part-2.)<.15;
	bool torso=abs(part-1.)<.15;
	float gold=smoothstep(.21,.33,c.g-c.b)*smoothstep(.62,.80,c.r);
	float red=(1.-smoothstep(.30,.48,c.g/max(c.r,.001)))*smoothstep(.43,.62,c.r);

	// 毛色取自模型的局部位置。长短两层毛束共享走向，远处淡出比像素还细的部分。
	vec3 p=skull ? lp+vec3(.50,1.24,0.) : lp;
	vec2 flow=vec2(p.x,p.y-.166*p.x+.35*abs(p.z));
	if(neck)flow=vec2(p.y,p.z+.129*p.y);
	if(part>5.5)flow=vec2(p.y,p.x+.22*p.z);
	if(skull)flow=vec2(p.x,p.y+.441*p.x+.29*abs(p.z));
	float clump=noise(flow*vec2(16.,29.))-.5;
	flow.y+=.012*clump;
	float locks=tuft(flow*vec2(32.,179.));
	float hairs=tuft(flow*vec2(86.,393.));
	float fiber=clump*.21+locks*.50+hairs*.69;
	if(part>5.5)fiber*=.48;
	if(neck){
		vec2 outer=vec2(p.y,p.x-.39*p.y+.026*clump);
		float ridge=tuft(outer*vec2(42.,198.))*.57+tuft(outer*vec2(116.,463.))*.56;
		fiber=mix(fiber,ridge,smoothstep(.28,.88,abs(ln.z)));
	}
	if(skull)c=markings(c,p,fiber);
	if(neck){
		float chest=smoothstep(-.112,.119,p.x-.438*p.y+.134+fiber*.023);
		chest*=smoothstep(.733,.968,p.y+.027*fiber);
		c=mix(c,vec3(1.,.909,.765),chest*.92);
	}
	if(torso){
		float rump=spot(p.xy+fiber*.013,vec2(-.582,.805),vec2(.12,.183));
		float belly=1.-smoothstep(.702,.777,p.y+fiber*.014+.032*cos(4.*p.x));
		c=mix(c,vec3(1.,.878,.704),max(rump,belly)*.86);
	}
	if(coat){
		// 靠近火光的一侧留在蜂蜜色，背脊、腿和暗部压回栗褐色。
		float brown=smoothstep(.09,.246,c.r-c.g)*(1.-smoothstep(.61,.83,c.g));
		c=mix(c,c*vec3(.844,.91,.981)+vec3(.0,.012,.034),brown);
		c*=1.+fiber*(neck?.086:.069);
	}

	// 跟雪橇共用暖补光和蓝色月光，暗部不再盖一层发灰的毛噪点。
	vec3 sun=normalize(vec3(.55,.79,.4));
	vec3 moon=normalize(vec3(-.53,.71,-.59));
	float lit=dot(n,sun);
	float cold=pow(max(0.,dot(n,moon)),2.1);
	float edge=pow(1.-clamp(abs(dot(n,eye)),0.,1.),2.7);
	vec3 wrap=vec3(.596,.622,.749);
	wrap+=vec3(.387,.274,.185)*(.46+.52*lit)*(.92+.316*light);
	wrap+=vec3(.061,.142,.227)*cold;
	vec3 tint=c*wrap;
	tint+=vec3(.36,.59,.798)*(.243*edge+.113*cold);
	tint+=vec3(.987,.63,.2)*max(0.,lit)*(.06+.14*light)*edge;
	if(coat)tint+=vec3(.078,.061,.032)*edge;
	if(gold>.0 || red>.0){
		float spec=pow(max(0.,dot(reflect(-eye,n),sun)),24.);
		tint+=vec3(1.,.783,.436)*spec*.34*gold+vec3(.143,.054,.039)*spec*red;
		tint+=vec3(1.,.846,.45)*pow(max(.0,dot(reflect(-eye,n),moon)),10.)*gold*blink;
	}
	if(cornea)tint=eyes(lp,COLOR.b);
	ALBEDO=pow(clamp(tint,vec3(.009),vec3(1.16)),vec3(2.2));
}
