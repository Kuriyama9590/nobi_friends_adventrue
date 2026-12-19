shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://mill_hills/wind.gdshaderinc"
varying float warmth;
varying float light;
uniform vec3 feet[5];

void vertex() {
	vec3 root=MODEL_MATRIX[3].xyz;
	float h=max(0.,VERTEX.y);
	vec2 flow=hill_wind(root);
	float flex=h*h/(.61+h);
	vec2 shift=flow*flex*.36;
	if (distance(root.xz,feet[0].xz)<6.) {
		for (int i=0;i<5;i++) {
			vec2 away=root.xz-feet[i].xz;
			float weight=1.-smoothstep(.02,.57,dot(away,away));
			shift+=away*(weight*flex*.83);
		}
		shift/=max(1.,length(shift)/.335);
	}
	// 植株随机绕 Y 轴转向，风和脚步始终按同一世界方向吹拂。
	vec3 local=transpose(mat3(MODEL_MATRIX))*vec3(shift.x,0.,shift.y);
	VERTEX.xz+=local.xz;
	VERTEX.y-=.5*dot(shift,shift)/max(.1,h);
	// 穗子倾斜时迎光面变化，麦浪在远处仍能读出方向。
	warmth=.5+.25*sin(root.x*.75+root.z*.57)+.25*cos(root.z*1.12-root.x*.35);
	float seed=fract(dot(root.xz,vec2(27.23,31.41)))-.5;
	light=(.43+.49*smoothstep(.15,1.02,h)+.32*flow.x*smoothstep(.3,.93,h))*(1.+seed*.18);
	NORMAL=normalize(mix(NORMAL,vec3(0.,1.,0.),.67)-local*.78);
}
void fragment() {
	vec3 straw=mix(vec3(.87,.74,.55),vec3(1.01,1.06,.98),warmth);
	vec3 hue=mix(straw,vec3(1.,.98,.93),.27*COLOR.a);
	// 双面薄叶保持柔和的透光，随距离压低细小明暗的闪烁。
	vec3 up=mat3(VIEW_MATRIX)*vec3(0.,1.,0.);
	NORMAL=normalize(mix(NORMAL,up,.26+.48*smoothstep(4.,19.,-VERTEX.z)));
	float far_field=smoothstep(14.,32.,-VERTEX.z);
	vec3 grain=mix(COLOR.rgb,vec3(.86,.655,.305),far_field*.68);
	ALBEDO=pow(grain,vec3(2.2))*hue*light;
	ROUGHNESS=1.;
}
