shader_type spatial;
render_mode cull_front, unshaded;
uniform float thickness=1.6;
uniform bool head=false;
uniform bool folded_ear=false;
#include "res://nobi_study/ear_motion.gdshaderinc"
void vertex(){
	if(head) bend_ear(VERTEX,NORMAL,folded_ear ? UV.y : 0.);
	// 背面描边向远离镜头的方向退到耳冠之后。正交投影下外轮廓不变，
	// 避免远耳的轮廓线压在近耳内侧。
	float retreat=head ? smoothstep(9.,36.,VERTEX.y)*0.47 : 0.;
	float width=thickness;
	if (folded_ear){
		retreat=mix(retreat,.002+.52*smoothstep(26.,57.,VERTEX.y),UV.x);
		width=mix(width,2.1,UV.x);
	}
	VERTEX+=NORMAL*width;
	// 透视镜头下只推远深度，保持每个顶点的屏幕坐标。
	// 直接减 view.z 会让画面两侧的背壳缩向中央，露出一整片黑耳朵。
	vec4 view=MODELVIEW_MATRIX*vec4(VERTEX,1.);
	vec4 clip=PROJECTION_MATRIX*view;
	vec4 behind=PROJECTION_MATRIX*(view-vec4(0.,0.,retreat,0.));
	clip.z=mix(clip.z,behind.z*clip.w/max(.0001,behind.w),smoothstep(.035,.095,clip.w));
	POSITION=clip;
}
void fragment(){ALBEDO=vec3(.016,.011,.014);}
