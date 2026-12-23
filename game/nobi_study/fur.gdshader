shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D lines : source_color, filter_linear, repeat_disable;
uniform vec3 coat : source_color = vec3(1.0);
uniform vec3 environment_tint=vec3(1.);
uniform int marking=0;
uniform bool soft_bibi=false;
uniform bool pool_bibi=false;
uniform int feature = 0;
varying vec3 local;
varying vec3 normal_in_model;

#include "res://nobi_study/ear_motion.gdshaderinc"
void vertex(){
	local=VERTEX;
	normal_in_model=NORMAL;
	if(feature==1) bend_ear(VERTEX,NORMAL,marking==2 ? UV.y : 0.);
}

void fragment(){
	vec3 n=normalize(NORMAL);
	vec3 fur=coat;
	vec3 p=local;
	float tint=1.0;
	float fold_line=0.;
	float ear=marking==2 ? UV.x : 0.;
	float root=smoothstep(27.,62.,p.y);
	if(feature==1){
		float hairline=13.0*exp(-pow(abs(p.x)*0.052,1.73))-2.0+0.00048*p.x*p.x;
		hairline -= (1.0-smoothstep(-28.0,28.0,p.z))*9.0;
		fur=mix(vec3(1.0),vec3(0.729,0.723,0.751),smoothstep(hairline-0.65,hairline+0.65,p.y));
		vec3 forward=normalize(mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX)*vec3(0.,0.,1.));
		// 正面按画稿投影，转过四分之三后让鼻梁先过轮廓，再收近眼。
		// 相机绕到后脑时保持线条在脸的正侧，不能从背面看到五官。
		float turn=forward.x*(.38-.63*(1.-smoothstep(.0,.76,forward.z)));
		vec2 surface=vec2(p.x/90.,p.z/69.);
		float ink_x=(surface.x*cos(turn)+surface.y*sin(turn))*90.;
		float ink_z=surface.y*cos(turn)-surface.x*sin(turn);
		if(marking==1){
			vec2 base=vec2(p.x-66.,p.y-42.);
			float lobe=1.-length(base/vec2(66.,49.));
			lobe=48.*max(lobe,min((p.x-1.)/66.,(p.y-42.)/49.));
			float spot=20.5-length(vec2(ink_x+39.,p.y+5.));
			float patch=max(lobe,ink_z>0. ? spot : -1.);
			fur=mix(vec3(1.),vec3(.61,.43,.315),smoothstep(-.65,.65,patch));
		}
		if(marking==2){
			float muzzle=20.-length(vec2(ink_x*.94,p.y+1.));
			fur=mix(vec3(1.),vec3(.864,.606,.463),smoothstep(-.7,.7,muzzle)*step(.1,ink_z));
			// 同一块杏色从耳冠绕到后脑，边界沿着头的弧度转向。
			float front_side=smoothstep(-42.,51.,p.z);
			vec2 lobe=vec2(p.x-56.,p.y-58.);
			float bottom=mix(58.,41.,front_side)+4.*smoothstep(65.,89.,p.x);
			float boundary=1.-length(lobe/vec2(54.,bottom));
			float line_x=1.+.008*pow(clamp(p.y-34.,0.,32.),2.);
			if(round_bibi) line_x=5.+.014*pow(clamp(p.y-40.,0.,30.),2.);
			if(soft_bibi) line_x=1.+.009*pow(clamp(p.y-40.,0.,29.),2.);
			if(pool_bibi) line_x=3.;
			float crown=max(boundary,min((p.x-7.)/54.,(p.y-58.)/bottom));
			// 后脑杏色斑沿曲面圆转，前额保留原画的分界线。
			float split=(p.x-line_x)/54.;
			float roundness=.34*(1.-smoothstep(-43.,-4.,p.z));
			float blend=max(0.,roundness-abs(crown-split));
			crown=min(crown,split)-.25*blend*blend/max(.001,roundness);
			if(pool_bibi){
				// 后脑的杏色斑沿耳根收成圆弧，避免沿着下颊绕一圈。
				float cap=1.-length((p.xy-vec2(83.,70.))/vec2(80.,66.));
				crown=mix(crown,cap,1.-smoothstep(-26.,32.,p.z));
			}
			fur=mix(fur,vec3(.864,.606,.463),smoothstep(-.013,.013,crown));
			// 杏色耳瓣下的柔影绕着太阳穴向后收，保留脸部画线。
			float depth=length((p-vec3(71.,44.,56.))/vec3(50.,62.,66.));
			tint-=.52*(1.-smoothstep(.36,1.14,depth))*(1.-root);
			float seam=abs(p.x-line_x);
			float start=round_bibi ? 39. : 31.;
			float crease=(1.-smoothstep(1.4,2.4,seam))*smoothstep(start,start+3.,p.y)*smoothstep(-10.,-4.,p.z)*smoothstep(-.5,-.1,forward.z);
			if(pool_bibi){
				// 耳冠分界在两种毛色的上层，随侧转淡出。
				fold_line=crease*smoothstep(8.,24.,p.z)*smoothstep(42.,45.,p.y)*smoothstep(.12,.47,forward.z);
			}else{
				fur=mix(fur,vec3(.012,.009,.009),crease);
			}
		}
		if(marking==3){
			float split=6.-.067*p.y;
			fur=mix(vec3(.557,.551,.565),vec3(1.),smoothstep(split-.6,split+.6,p.x));
		}
		float pink_angle=forward.x*.27*smoothstep(-.52,.54,forward.z);
		float cheek_x=(surface.x*cos(pink_angle)+surface.y*sin(pink_angle))*90.;
		vec2 cheek=vec2(abs(cheek_x)-72.0,p.y+23.0);
		float blush=1.0-smoothstep(3.0,19.0,length(cheek*vec2(0.94,1.06)));
		float hatches=1.0-smoothstep(1.0,2.2,length(vec2(abs(cheek.x-0.10*cheek.y)-4.5,max(abs(cheek.y)-7.5,0.0))));
		fur=mix(fur,vec3(1.0,.28,.32),(.57*blush+.24*hatches)*smoothstep(.0,.25,surface.y*cos(pink_angle)-surface.x*sin(pink_angle)));
		if(marking==3){
			float band=abs(p.y-(-.396*p.x+.212*p.z+6.*smoothstep(0.,50.,-p.x)));
			fur=mix(fur,vec3(.006,.004,.006),1.-smoothstep(1.6,2.6,band));
		}
		// 正面手绘线条投到体表。背面没有 UV 副本。
		if (ink_z>0.0) {
			vec2 tex=vec2(ink_x,-p.y)/192.0+vec2(0.5);
			vec4 face=texture(lines,tex);
			fur=mix(fur,face.rgb,face.a);
		}
		tint-=0.09*smoothstep(32.0,80.0,p.y)*exp(-abs(p.x)*.12);
	}
	if(feature==5){
		float golden=smoothstep(-76.,60.,p.y);
		fur=mix(vec3(.97,.31,.052),vec3(1.,.535,.125),golden);
		if(p.z>0.){
			vec2 pink=vec2(abs(p.x)-50.,p.y+14.);
			float glow=1.-smoothstep(0.,16.,length(pink));
			float strokes=1.-smoothstep(1.5,3.,length(vec2(abs(pink.x-.13*pink.y)-4.,max(0.,abs(pink.y)-6.))));
			fur=mix(fur,vec3(.88,.126,.028),glow*.44+strokes*.38);
			vec4 ink=texture(lines,vec2(p.x,-p.y)/192.+vec2(.5));
			fur=mix(fur,ink.rgb,ink.a);
		}
	}
	if(feature==6){
		// 叶片中央的短叶脉，前后均附在真实叶面。
		float stem=abs(p.x+.004*p.y*p.y);
		float vein=(1.-smoothstep(1.6,3.2,stem))*smoothstep(-24.,-18.,p.y)*(1.-smoothstep(6.,10.,p.y));
		fur=mix(fur,vec3(.028,.16,.012),vein);
	}
	if(ear>0.){
		// 耳瓣背光面及靠近耳根的内侧随网格转动。
		fur=mix(fur,vec3(.864,.606,.463),smoothstep(.08,.85,ear));
		tint=mix(tint,1.,ear);
		tint-=.19*ear*(1.-root)*(1.-smoothstep(-.85,.3,normal_in_model.y));
		float under=1.-smoothstep(-.85,.15,dot(normal_in_model,vec3(.54,0.,.84)));
		fur*=mix(vec3(1.),vec3(.75,.58,.52),ear*under*(1.-root));
	}
	if(feature==2){tint-=.29*smoothstep(-.2,.6,normal_in_model.y);
		tint*=1.0-.18*smoothstep(7.,18.,p.y);}
	if(feature==3){tint-=.13*smoothstep(-.3,.85,normal_in_model.y);}
	float key = dot(n,normalize(vec3(-.52,.74,.43)));
	float soft = smoothstep(-.76,.77,key);
	vec3 light=mix(vec3(.57,.56,.63),vec3(1.04,1.01,.972),soft);
	light+=vec3(.23,.19,.125)*smoothstep(.29,.90,dot(n,normalize(vec3(.84,.35,-.45))));
	float rim=pow(1.0-clamp(n.z,0.,1.),3.0);
	light+=vec3(.19,.14,.085)*rim;
	if(ear>0.){
		// 耳背的回光弱于白毛。让圆润的受光面随镜头移动，保留转向背光的厚度。
		float roll=smoothstep(-.55,.84,dot(n,normalize(vec3(-.45,.74,.55))));
		light=mix(light, mix(vec3(.45,.37,.39),vec3(1.17,1.12,1.08),roll),.64*ear*(1.-root));
	}
	// 画面边缘也按真实视线计算轮廓。斜向拍摄时不能把侧脸涂成黑块。
	float edge=clamp(PROJECTION_MATRIX[3][3]>.5?n.z:dot(n,normalize(VIEW)),0.0,1.0);
	float pen=1.0-smoothstep(.07,.12,edge);
	if(feature==1) {
		pen*=1.-mix(smoothstep(10.,26.,p.y),smoothstep(26.,49.,p.y),ear);
	}
	if (feature==1 && normal_in_model.y<-.30) {
		pen=max(pen,1.0-smoothstep(-51.3,-50.25,p.y-0.00078*p.x*p.x-0.00023*p.z*p.z));
	}
	ALBEDO=mix(fur*light*tint,vec3(.016,.011,.014),max(pen,fold_line))*environment_tint;
}
