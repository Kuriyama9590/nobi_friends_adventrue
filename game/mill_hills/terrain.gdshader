shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D zones : filter_nearest, repeat_disable;
uniform vec2 extent;
uniform sampler2D road_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D cropland : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform sampler2D bases : filter_linear_mipmap, repeat_disable;
uniform sampler2D lamp_glow : filter_linear, repeat_disable;
varying vec2 at;
float grain(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.103,.0973));
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise_at(vec2 p) {
	vec2 i=floor(p), f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(grain(i),grain(i+vec2(1,0)),f.x),mix(grain(i+vec2(0,1)),grain(i+1.),f.x),f.y);
}
float zone(vec2 p) {
	return texture(zones,p/extent).r*255.;
}
#include "res://mill_hills/water.gdshaderinc"
uniform sampler2D water_mask : filter_linear_mipmap, repeat_disable;
void vertex() { at=VERTEX.xz; }
void fragment() {
	float k=zone(at);
	float wash=noise_at(at*.54)*.62+noise_at(at*2.1)*.38;
	float grit=noise_at(at*9.);
	float field=noise_at(at*.108+wash*.38);
	vec3 grass=mix(vec3(.155,.389,.263),vec3(.706,.786,.313),wash*.63+field*.37);
	grass+=vec3(.094,.087,.038)*(noise_at(at*vec2(5.4,12.))-.5);
	grass+=vec3(.043,.029,-.012)*smoothstep(.46,.59,wash);
	vec2 base_uv=(at+vec2(grit-.5,wash-.5)*.106)/extent;
	float contact=textureLod(bases,base_uv,1.1).r*.52+textureLod(bases,base_uv,2.68).r*.48;
	vec3 c=grass;
	float seed=grain(floor(at*18.));
	if (k<75.) {
		// 草坪近处用错开的短叶代替方粒，沿道路与远景逐渐淡出。
		vec2 turf=at*vec2(4.9,5.8)+vec2(wash,field)*1.4;
		turf.x+=.5*mod(floor(turf.y),2.);
		float fleck=grain(floor(turf));
		float jitter_leaf=fract(fleck*31.3);
		vec2 blade=fract(turf)-.5;
		blade.y+=.37*(jitter_leaf-.5);
		blade.x+=blade.y*(fleck*1.45-.65)+.32*(fract(fleck*9.3)-.5);
		float stroke=1.-smoothstep(.25,1.,length(blade*vec2(11.,4.1)));
		float lawn=(1.-smoothstep(.024,.09,length(fwidth(at))))*(1.-step(25.,k));
		grass+=vec3(.078,.069,.042)*stroke*lawn*smoothstep(.23,.86,jitter_leaf)*(fleck>.42?1.:-.66);
		seed=mix(seed,.5,lawn);
		// 近处保留铺石轮廓，较宽的一圈用来染出由干土到草根的过渡。
		vec2 jitter=vec2(wash-.5,grit-.5)*.26;
		vec2 road_uv=(at+jitter)/extent;
		float paving=textureLod(road_mask,road_uv,.27).r;
		float halo=textureLod(road_mask,road_uv,1.91).r;
		float fringe=4.*halo*(1.-halo);
		float crumbs=noise_at(at*17.);
		float worn=paving*.72+halo*.28+(grit-.5)*.32+(crumbs-.5)*.19;
		float blend=smoothstep(.38,.63,worn);
		vec2 p=(at+jitter*.083)*vec2(1.36,2.15);
		p.x+=.5*mod(floor(p.y),2.);
		vec2 edge=abs(fract(p)-.5)-vec2(.385,.33);
		float line=length(max(edge,vec2(0.)));
		float seed2=grain(floor(p));
		vec3 stone=mix(vec3(.70,.58,.48),vec3(.865,.746,.602),seed2);
		stone+=.137*(wash-.5)+.044*step(.95,seed2);
		float patina=noise_at(at*vec2(2.8,4.4))*.71+.29*grit;
		stone+=vec3(.102,.094,.077)*(patina-.5);
		stone+=vec3(.053,.023,-.024)*(grain(floor(p)+7.)-.5);
		float bevel=smoothstep(.041,.094,line)*(1.-smoothstep(.105,.138,line));
		float near=1.-smoothstep(.04,.25,length(fwidth(p)));
		stone+=bevel*near*.115*sign(.5-fract(p.y))+.064*(noise_at(at*.27)-.5);
		vec3 ridge=vec3(sign(fract(p.x)-.5)*step(edge.y,edge.x),0.,sign(fract(p.y)-.5)*step(edge.x,edge.y));
		NORMAL=normalize(NORMAL+mat3(VIEW_MATRIX)*ridge*.27*bevel*blend*near);
		float groove=smoothstep(.092,.129,line+patina*.019);
		vec3 joint=mix(vec3(.416,.354,.283),vec3(.382,.447,.198),smoothstep(.63,.955,patina+contact*.56));
		stone=mix(stone,joint+grit*.129,groove);
		stone+=near*(.066*bevel-.059*groove)*step(.53,patina);
		vec3 soil=mix(vec3(.425,.367,.245),vec3(.765,.667,.475),.48*wash+.52*grit);
		soil+=(crumbs-.5)*.131;
		vec3 moss=mix(grass*.72,vec3(.612,.681,.288),smoothstep(.27,.73,patina));
		float sprouts=smoothstep(.27,.76,patina+.36*(crumbs-.5));
		float chips=fringe*smoothstep(.45,.86,grit+.22*(crumbs-.5));
		stone=mix(stone,moss,fringe*groove*(.32+.65*sprouts));
		stone*=1.-.136*fringe-.08*chips;
		vec3 shoulder=mix(grass,soil,fringe*(.92-.7*sprouts));
		shoulder=mix(shoulder,moss,fringe*sprouts*.59);
		float bed=textureLod(cropland,road_uv,.48).r;
		float row=.5+.5*cos(at.x*12.566+wash*2.);
		vec3 tilled=mix(vec3(.388,.258,.136),vec3(.73,.554,.265),grit*.55+row*.27+wash*.18);
		shoulder=mix(shoulder,tilled,.94*smoothstep(.08,.9,bed+grit*.13));
		c=mix(shoulder,stone,blend);
		// 三处摊区共用磨浅的砖坪，边缘和原有石路平接。
		if(at.x>210. && at.x<239. && at.y>122. && at.y<133.) {
			float bend=smoothstep(225.,234.,at.x);
			vec2 yard=abs(vec2(at.x-224.5,at.y-128.2+bend*2.))-vec2(12.95,3.52);
			float fair=1.-smoothstep(-.13,.45,max(yard.x,yard.y)+.37*(wash-.5));
			vec3 clay=mix(stone,vec3(.77,.52,.31),.36);
			clay*=1.-.16*groove;
			c=mix(c,clay,fair*(1.-blend));
		}
		// 干燥的石屑点缀在泥带里，靠远景导数淡出。
		vec2 grit_uv=at*vec2(9.,12.);
		float dust=1.-smoothstep(.11,.28,length(fract(grit_uv)-.5));
		c+=vec3(.23,.195,.137)*near*dust*step(.7,grain(floor(grit_uv)))*fringe*(1.-blend);
		// 五版操场和野餐毯沿地面弯曲，保留原来的道路、水域和碰撞采样。
		vec2 track=(at-vec2(83.6,82.))/vec2(7.6,2.2);
		if (dot(track,track)<1.) {
			c=mix(vec3(.79,.45,.27),vec3(.98,.86,.63),.15*wash);
		}
		vec2 rug=abs(at-vec2(50.,194.));
		if (rug.x<5. && rug.y<4.) {
			vec2 stripe=step(vec2(.7),fract(at*.5));
			c=mix(vec3(.99,.9,.69),vec3(.82,.27,.2),.48*(stripe.x+stripe.y));
			if(rug.x>4.79 || rug.y>3.79)c=vec3(.67,.21,.14);
		}
	} else if (k<125.) {
		c=mix(vec3(.63,.55,.35),vec3(.84,.75,.52),wash);
	} else if(k<175.) {
		vec3 eye=mat3(INV_VIEW_MATRIX)*VIEW;
		vec2 p=at/extent;
		float edge=textureLod(water_mask,p,2.25).r;
		float deep=smoothstep(.42,.98,textureLod(water_mask,p,4.7).r);
		float river=smoothstep(114.,157.,at.y);
		vec2 current=at-vec2(.034,.095)*water_time;
		float swell=noise_at(current*vec2(.38,.56));
		float ripple=crest(current,water_time);
		if(river>0.)ripple=mix(ripple,crest(at.yx-vec2(.37,.04)*water_time,water_time),river);
		c=shallows(current,deep,edge,eye,swell,ripple);
		// 在水面反射方向查找灯光落点。用同一组波峰打散暖色光带。
		vec2 reflected_ray=-eye.xz/max(.09,eye.y);
		vec2 offset=vec2(ripple-.5,swell-.5)*1.68;
		vec2 shore_uv=(at+reflected_ray*2.86+offset)/extent;
		float lantern=texture(lamp_glow,shore_uv).r;
		float silver=smoothstep(.68,.86,ripple);
		EMISSION=vec3(.08,.14,.2)*(1.-daylight)*(.17+silver)+vec3(.026,.054,.07)*daylight;
		EMISSION+=vec3(.86,.375,.074)*lantern*(1.-daylight)*(.23+.84*smoothstep(.38,.78,ripple));
		seed=.5;
		grit=.5;
	} else {
		float plank=at.x>170. || (at.x>53.&&at.x<82.&&at.y<132.) ? at.x : at.y;
		float board=fract(plank*3.);
		float fiber=noise_at(vec2(at.x+at.y,plank*29.+wash));
		c=vec3(.58,.345,.192)+.12*grain(vec2(floor(plank*3.),.2))-.19*smoothstep(.89,.99,board);
		c+=.117*(fiber-.5)+.048*(1.-smoothstep(.0,.11,board));
	}
	if(k<125. || k>=175.) c*=1.-vec3(.412,.39,.335)*contact;
	ALBEDO=pow(max(c+(seed-.5)*.044+(grit-.5)*.07,vec3(0.)),vec3(2.2));
	float pool=texture(lamp_glow,at/extent).r*(1.-daylight);
	EMISSION+=vec3(.47,.213,.047)*pool*(.43+.8*c);
	ROUGHNESS=.93;
}
