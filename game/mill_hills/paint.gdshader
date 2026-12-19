shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://mill_3d/cutaway.gdshaderinc"
#include "res://mill_hills/wind.gdshaderinc"
varying vec3 pos;
varying vec3 face;
instance uniform vec2 levels = vec2(0.,6.);
// 立面坐标、图集像素原点。长廊等非房屋构件不采样深度图。
instance uniform vec4 lot = vec4(0.);
instance uniform vec4 chart = vec4(0.);
uniform sampler2D relief : filter_linear_mipmap, repeat_disable;
// 顶点色第四通道只标材质，保持不透明。灯芯/表盘、玻璃、灰泥、瓦、布、木石。
uniform float window_light : hint_range(0.,1.) = 0.;

float hash(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise2(vec2 p){
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y)-.5;
}

void vertex() {
	face=NORMAL;
	if (UV.x<0.) VERTEX.xz-=hill_wind(VERTEX)*UV.x;
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
// 上方凸出的梁、窗沿、门楣遮住天光。比较构件自身厚度，保留迎光面。
float shelter(vec3 rel) {
	vec2 local=vec2(dot(rel.xz,chart.xy),dot(rel.xz,vec2(-chart.y,chart.x)));
	vec2 plane=abs(local)-lot.zw;
	bool side=plane.x>plane.y;
	float h=max(plane.x,plane.y);
	float axis=side ? local.x : local.y;
	float band=(side ? 2. : 0.)+step(axis,0.);
	vec2 uv=vec2(.5+(side ? local.y : local.x)/(2.+2.*(side ? lot.w : lot.z)),(rel.y+2.)/16.);
	vec2 pixel=1./vec2(textureSize(relief,0));
	vec2 at=(chart.zw+160.*(clamp(uv,vec2(.045),vec2(.955))+vec2(band,0.)))*pixel;
	float near=textureLod(relief,at+pixel*vec2(.32,.63),.65).r;
	float wide=textureLod(relief,at+pixel*vec2(.55,1.85),2.1).r;
	float contact=.41*smoothstep(.005,.096,near-h)+.27*smoothstep(.002,.092,wide-h);
	return contact*(1.-smoothstep(.04,.32,abs(h-.06)))*(1.-smoothstep(10.,12.,rel.y));
}

void fragment() {
	if (hidden_by_camera(SCREEN_UV,INV_VIEW_MATRIX[2].xyz,FRAGCOORD.xy)) discard;
	vec3 ink=COLOR.rgb;
	vec2 p=pos.xy+pos.z*vec2(.49,.81);
	float broad=noise2(p*.83);
	float grain=noise2(p*7.2)+.48*noise2(p*39.);
	float height=pos.y-levels.x;
	float slope=abs(face.y);
	float a=COLOR.a;
	float ao=0.;
	if(lot.z>0. && slope<.65) ao=shelter(vec3(pos.x-lot.x,height,pos.z-lot.y));
	float foot=smoothstep(-.19,1.37,height+.31*broad+.08*grain);
	float eave=1.-smoothstep(.03,.98,abs(levels.y-pos.y));
	vec3 shade=mix(vec3(.45,.48,.56),vec3(1.),foot)*(1.-.34*eave*(1.-slope));
	shade*=1.-vec3(1.,.93,.83)*ao;
	float flecks=.21*broad+.13*grain;
	if(a>.95 && ink.b*1.12<ink.g && ink.g*1.16<ink.r && ink.r<.83) {
		// 长边 UV 沿梁木延伸。纤维遇节疤弯曲，远景消去细线。
		vec2 wood=UV+floor(vec2(levels.x))*1.7;
		vec2 knot=fract(wood*vec2(.51,2.6)+.29)-.5;
		float bend=noise2(wood*vec2(.82,4.));
		float ring=length(knot*vec2(1.45,1.));
		float arc=.068*exp(-ring*10.);
		float along=wood.y+.044*bend+arc;
		float fine=1.-smoothstep(.012,.057,fwidth(along));
		float cut=noise2(vec2(wood.x*1.22,along*22.));
		flecks+=.52*cut+.23*noise2(vec2(wood.x*.65,floor(along*7.)))+
			fine*(.115*sin(along*290.+3.*cut)-arc*11.);
		ink+=vec3(.055,.027,.005)*cut;
	} else if(a>.8 && a<.9) {
		flecks+=.19*noise2(p*vec2(6.,1.2))+.09*noise2(p*45.);
	} else if(a>.7 && a<.8) {
		flecks+=.16*grain+.18*noise2(p*vec2(3.,12.));
		if(a<.76) {
			float fade=1.-smoothstep(.055,.25,length(fwidth(UV)));
			float lip=smoothstep(.92,1.,UV.y);
			float seam=1.-smoothstep(0.,.044,min(UV.x,1.-UV.x));
			flecks+=fade*(.32*lip-.29*seam-.21*(1.-smoothstep(.0,.21,UV.y)));
		}
	} else if(a>.6 && a<.7) {
		float scrape=noise2(p*vec2(2.,6.)+grain*.19);
		ink+=vec3(.05,.028,-.039)*(broad+scrape);
		flecks+=.136*scrape-.055+.13*grain;
		flecks=.35*flecks+.03;
	}
	ALBEDO=pow(max(ink,vec3(.001)),vec3(2.2))*shade*max(.19,1.+flecks);
	NORMAL=normalize(NORMAL+vec3(grain,broad,grain-broad)*.089);
	if(a>.073 && a<.45) {
		// 用视线与玻璃夹角画天色、远树和斜掠的天光，夜里透出下暖上暗的室内灯。
		vec3 ray=reflect(-(mat3(INV_VIEW_MATRIX)*VIEW),normalize(face));
		float hedge=noise2(ray.xz*9.+p*.31)*.22+noise2(p*3.2)*.061;
		float sky=smoothstep(-.09,.09,ray.y+hedge);
		float gleam=fract(dot(pos.xz,vec2(.45,-.45))-.29*pos.y+.67*(ray.x-ray.z));
		float streak=smoothstep(.55,.61,gleam)*(1.-smoothstep(.71,.75,gleam))
			+.56*smoothstep(.77,.79,gleam)*(1.-smoothstep(.80,.82,gleam));
		vec3 pane=mix(vec3(.032,.098,.118),vec3(.24,.47,.57),sky);
		float glow=clamp(.66-.64*ray.y+.27*grain+.23*broad,.16,1.);
		if(a<.16) pane+=vec3(.48,.212,.044)*glow*(1.-sky*.9);
		pane+=vec3(.26,.29,.26)*streak;
		float rim=1.;
		if (a<.35) {
			float edge=min(UV.x,1.-UV.x);
			float down=1.-UV.y;
			rim=.64+.36*smoothstep(.0,.091,min(edge,min(UV.y,down)));
			// 内部暖帘收拢在两侧，和外部天光的视差相反。
			float gather=edge+.11*sin(down*3.9)+.026*ray.x;
			float curtain=(1.-smoothstep(.16,.175,gather))*step(a,.16);
			float fold=.88+.12*cos(gather*119.);
			pane=mix(pane*vec3(.83,1.,1.05),vec3(.86,.58,.32)*fold,curtain*.72);
			glow=(.36+.84*down+.13*grain)*mix(1.,.66*fold,curtain);
		}
		ALBEDO=pane*(1.-window_light)*shade*rim;
		EMISSION=pane*.16*(1.-window_light)+vec3(1.65,.74,.19)*window_light*
			(1.-a)*(.22+.93*glow)*(1.-.64*ao)*rim;
	} else if(a<.55) {
		EMISSION=vec3(1.36,.63,.14)*window_light*(1.-a);
	}
	ROUGHNESS=1.;
}
