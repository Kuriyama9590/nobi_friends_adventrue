shader_type spatial;
#include "res://mill_hills/wind.gdshaderinc"
render_mode cull_disabled, specular_disabled;
uniform vec3 feet[5];
varying float lift;
varying float hue;
void vertex() {
	vec3 world = MODEL_MATRIX[3].xyz;
	lift = smoothstep(.0,.225,VERTEX.y);
	hue=.5+.25*sin(world.x*1.18+world.z*.67)+.25*sin(world.z*1.91-world.x*.43);
	vec2 bend = hill_wind(world)*.074;
	for (int i=0; i<5; i++){
		vec2 delta = world.xz-feet[i].xz;
		float close = 1.-smoothstep(.05,.67,length(delta));
		bend += delta * close * .68;
		VERTEX.y *= 1.-.55*close;
	}
	// 草簇实例自带随机朝向和等比缩放，先把世界风和脚步位移转回局部。
	vec3 local=transpose(mat3(MODEL_MATRIX))*vec3(bend.x,0.,bend.y);
	VERTEX.xz += local.xz*lift / max(.01,dot(MODEL_MATRIX[0].xyz,MODEL_MATRIX[0].xyz));
}
void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	vec3 ink=COLOR.rgb;
	if (ink.g>ink.r) ink*=mix(vec3(.76,.91,1.04),vec3(1.095,1.045,.88),hue);
	ALBEDO=pow(ink,vec3(2.2))*mix(vec3(.43,.51,.48),vec3(1.14,1.12,.97),lift);
}
