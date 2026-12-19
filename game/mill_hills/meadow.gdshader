shader_type spatial;
#include "res://mill_hills/wind.gdshaderinc"
#include "res://mill_hills/petal.gdshaderinc"
render_mode cull_disabled, specular_disabled;
uniform vec3 feet[5];
uniform vec2 trail[5];
varying float lift;
varying float hue;
void vertex() {
	vec3 world = MODEL_MATRIX[3].xyz;
	lift = smoothstep(.0,.29,VERTEX.y);
	// 让长茎与中途长出的叶子按同一斜率弯折，地表处的位移为零。
	float lever = VERTEX.y*2.42;
	hue=.5+.25*sin(world.x*1.18+world.z*.67)+.25*sin(world.z*1.91-world.x*.43);
	vec2 bend = hill_wind(world)*.078;
	// 只在队伍附近计算每个脚底到短尾迹的距离。重叠时取最大压力，防止连乘压扁。
	vec2 offset=world.xz-feet[0].xz;
	if (dot(offset,offset)<100.0) {
		float pressure=0.;
		vec2 push=vec2(0.);
		for (int i=0; i<5; i++) {
			vec2 delta=world.xz-feet[i].xz;
			vec2 path=trail[i]-feet[i].xz;
			float span=dot(path,path);
			float t=clamp(dot(delta,path)/max(.001,span),0.,1.);
			vec2 away=delta-path*t;
			// 站定时整段尾迹收进脚底，不让尾端的衰减在零长度处突然消失。
			float force=(1.-smoothstep(.04,.68,length(away)))*(1.-.64*t*smoothstep(.0,.16,span));
			force*=1.-smoothstep(.28,.66,abs(world.y-feet[i].y));
			pressure=max(pressure,force);
			push+=(away*.69-path*.13)*force;
		}
		bend=bend*(1.-pressure)+push/max(1.,length(push)*4.5);
		VERTEX.y*=1.-.64*pressure;
	}
	// 草簇实例自带随机朝向和等比缩放，先把世界风和脚步位移转回局部。
	vec3 local=transpose(mat3(MODEL_MATRIX))*vec3(bend.x,0.,bend.y);
	VERTEX.xz += local.xz*lever / max(.01,dot(MODEL_MATRIX[0].xyz,MODEL_MATRIX[0].xyz));
}
void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	ALBEDO=meadow_ink(COLOR.rgb,lift,hue);
}
