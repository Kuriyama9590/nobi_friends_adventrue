shader_type spatial;
render_mode cull_back, fog_disabled, ambient_light_disabled, specular_disabled;
#include "res://snow_street/winter_grain.gdshaderinc"
#include "res://snow_street/winter_surface.gdshaderinc"

// 同一张木作批次在迎光面、墙脚和遮住顶灯的区域用连续的室内坐标取光。
uniform float after_dark = 0.0;
uniform vec4 pool[5];
varying vec3 pos;
varying vec3 normal;
void vertex() {
	pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	normal = MODEL_NORMAL_MATRIX*NORMAL;
}
float soft_disk(vec2 p) {
	return exp2(-dot(p,p)*1.76);
}
float strip(float u,float half_width,float feather) {
	return 1.-smoothstep(half_width-feather,half_width+feather,abs(u));
}
float key_light(vec3 at,vec3 n,vec3 lamp,float radius) {
	vec3 v = lamp-at;
	float d2 = dot(v,v);
	float facing = max(.0,dot(n,v*inversesqrt(max(.001,d2))));
	return (.3+.7*facing)*exp2(-1.65*d2/(radius*radius));
}
float weave(float u,float period,float width) {
	float a=abs(fract(u/period+.5)-.5);
	float fw = clamp(fwidth(u)/period,.001,.3);
	return 1.-smoothstep(width-fw,width+fw,a);
}
// 斜射的冬日光线。用真实窗框、横梁和门上半截的玻璃开口投影到地板。
float sunlight(vec3 p) {
	float dz = max(0.,4.7-p.z);
	vec2 uv = p.xy+vec2(-.39,.70)*dz;
	float k = .021+.023*dz;
	float left = strip(uv.x-1.63,.997,k);
	float right = strip(uv.x-5.63,.427,k);
	float center = strip(uv.x-3.92,.627,k)*strip(uv.y-1.54,.64,k);
	float pane = (left+right)*strip(uv.y-1.447,.756,k);
	float rails = strip(uv.x-1.63,.023,k)+strip(uv.x-1.055,.023,k)+strip(uv.x-2.205,.023,k)+strip(uv.x-5.63,.023,k);
	pane *= 1.-(.8*min(rails,1.));
	pane *= 1.-.8*strip(uv.y-2.072,.023,k);
	return clamp(pane+.94*center,0.,1.);
}
void fragment() {
	vec3 n=normalize(normal);
	vec3 p=pos;
	vec3 textile=COLOR.rgb;
	float wall=min(min(p.x,6.6-p.x),min(p.z,4.68-p.z));
	float base=min(min(abs(p.x),abs(6.6-p.x)),min(abs(p.z),abs(4.68-p.z)));
	float ups=max(0.,n.y);
	float floor_mask=1.-smoothstep(.09,.112,p.y);
	float behind=1.-smoothstep(.015,.049,base);
	float vertical=1.-abs(n.y);
	float wall_u=(abs(n.x)>.7?p.z:p.x);
	float hem=1.-smoothstep(.014,.044,abs(p.y-1.076));
	float plaster=behind*vertical*smoothstep(1.08,1.16,p.y)*(1.-step(3.22,p.y));
	// 细竖纹墙纸。每隔一列的菱形错半格，保持正看有纹、远看仍然安静。
	float tiny=weave(wall_u,.123,.045);
	vec2 stitch=vec2(wall_u/.246,p.y/.245);
	stitch.y+=mod(floor(stitch.x),2.)*.50;
	vec2 cell=abs(fract(stitch)-.5);
	float ink=1.-smoothstep(.049,.10,cell.x+cell.y*.68);
	textile*=1.-plaster*(.041*tiny+.095*ink);
	// 沿板长方向取木纹，桌面与木地板的纹理方向相互垂直。
	float grain_u=mix(p.z,p.x,smoothstep(.50,.85,p.y))+p.y*.71;
	float grain_v=p.x+p.z*.42;
	float grain=grain_u*89.+sin(grain_v*8.+sin(45.*grain_u))*1.9;
	float iswood=smoothstep(.075,.22,textile.r-textile.b)*(1.-plaster);
	float rug=strip(p.x-3.45,2.102,.003)*strip(p.z-2.65,1.302,.003)*floor_mask;
	float fleck=winter_noise(vec2(grain_v*2.7,grain_u*49.))-.5;
	textile*=1.+(.013*sin(grain)+.011*sin(grain*.39)+.038*fleck)*(1.-rug)*iswood;
	textile*=1.-rug*(.036*weave(p.x,.026,.2)+.029*weave(p.z,.019,.19));
	// 店内木作、墙纸和织毯共用街区的粗糙度和纹理。整批合并的木板按实际铺设方向分缝。
	vec3 eye=CAMERA_POSITION_WORLD-p;
	float kind=rug>.5?9.:(plaster>.5?1.:(iswood>.26?2.:0.));
	if(kind>.5){
		vec3 board=abs(n.y)<.53?vec3(p.y,wall_u,0.):(p.y>.3?p.zxy:p.xzy);
		float seed=kind==2.?floor(board.y*4.75)*6.17:0.;
		winter_detail(p,vec3(0.),board,vec3(1.),seed,kind,normalize(eye),normalize(vec3(-.21,.72,.79)),
			after_dark,length(eye),n,textile);
	}
	float day=1.-after_dark;
	vec3 ambient=mix(vec3(.86,.842,.83),vec3(.912,.873,.84),after_dark);
	float heading=dot(normalize(vec3(-.37,.84,-.30)),n);
	vec3 light = ambient*(.88+.093*heading+.035*ups);
	float span=soft_disk((p.xz-vec2(3.54,2.36))/vec2(3.1,2.58));
	light+=vec3(.226,.211,.187)*span*(.46+.54*ups);
	vec3 honey=vec3(1.,.805,.589);
	float spot=0.;
	// 工作台灯和墙上的三盏小灯在夜里接管照明。
	spot+=key_light(p,n,vec3(.39,1.30,3.22),1.29)*.76;
	spot+=key_light(p,n,vec3(.25,2.76,1.35),1.88)*.54;
	spot+=key_light(p,n,vec3(.25,2.76,3.55),1.86)*.52;
	spot+=key_light(p,n,vec3(6.37,2.73,2.25),2.12)*.66;
	spot+=key_light(p,n,vec3(3.30,2.47,.31),2.02)*.46;
	spot+=key_light(p,n,vec3(5.09,2.53,.53),2.25)*.45;
	spot+=key_light(p,n,vec3(1.48,2.68,.58),2.1)*.44;
	// 窗帘、木门和上方灯串得到一小圈金边。
	spot+=soft_disk(vec2((p.z-4.61)/.54,(p.y-2.675)/.576))*(.45+.072*cos(p.x*17.));
	// 顶灯的反射铺到地毯两头和试衣镜前，邻近光斑柔和相接。
	spot+=key_light(p,n,vec3(2.,2.92,2.58),3.04)*.33;
	spot+=key_light(p,n,vec3(5.32,2.92,2.74),2.78)*.31;
	spot=spot/(1.+.65*spot);
	light+=honey*spot*(.51+.224*after_dark);
	light+=key_light(p,n,vec3(3.15,1.2,4.55),2.81)*mix(vec3(.245,.224,.194),vec3(.089,.121,.175),after_dark);
	float sun=sunlight(p)*day*max(.0,dot(n,normalize(vec3(-.39,.7,1.))));
	light+=vec3(.53,.432,.277)*sun;
	float contact=1.;
	// 近处的木沿、踢脚和衣架用窄接触带补充方向光的投影。
	float near_floor=exp2(-7.2*max(.0,p.y-.057));
	contact*=1.-.205*near_floor*vertical;
	contact*=1.-.246*ups*exp2(-5.1*max(.0,wall));
	contact*=1.-.265*behind*vertical*exp2(-abs(p.y-.989)*19.)*(1.-hem);
	float west=strip(p.z-2.7,1.026,.091)*strip(p.y-2.29,.214,.11)*exp2(-max(.0,p.x)*7.2);
	float east=strip(p.z-2.39,1.62,.11)*strip(p.y-2.182,.142,.093)*exp2(-max(.0,6.6-p.x)*8.4);
	float back=strip(p.x-1.54,1.31,.12)*strip(p.y-2.126,.192,.092)*exp2(-max(.0,p.z)*7.5);
	contact*=1.-.32*(west+east+back)*vertical;
	if(p.y<.12) {
		float desk=strip(p.x-.36,.539,.234)*strip(p.z-2.716,1.125,.265);
		float rack=strip(p.x-1.46,1.38,.29)*strip(p.z-.40,.55,.22);
		float glass=strip(p.x-4.87,1.19,.38)*strip(p.z-.34,.426,.18);
		contact*=1.-.38*max(desk,max(rack,glass));
		for(int i=0;i<5;i++) {
			vec4 actor=pool[i];
			vec2 delta=(p.xz-actor.xy)/max(.05,actor.z);
			float shape=soft_disk((delta-vec2(.14,-.16))*vec2(.79,1.10));
			float foot=soft_disk(delta*vec2(1.25,1.82));
			contact*=(1.-actor.w*(.217*shape+.34*foot));
			if (sun>0.) {
				float cast=soft_disk(vec2(dot(delta,vec2(.93,.36))*1.02,dot(delta,vec2(-.36,.93))*.35+.44));
				contact*=1.-.103*cast*actor.w*sun;
			}
		}
	}
	float facing=max(0.,dot(n,normalize(vec3(.12,.82,-.56))));
	vec3 result=textile*light*contact;
	result+=honey*(.028+.047*spot+.012*facing)*contact;
	float peak=max(result.r,max(result.g,result.b));
	float rolloff=max(.0,peak-.832);
	result*=1.-(rolloff-rolloff/(1.+5.7*rolloff))/max(.001,peak);
	vec3 src=pow(clamp(result,vec3(.016),vec3(1.25)),vec3(2.2));
	float direct=clamp(.16*ups+.409*sun,.0,.49);
	EMISSION=src*(1.-direct);
	ALBEDO=src*direct;
}
void light(){
	DIFFUSE_LIGHT+=vec3(ATTENUATION);
}
