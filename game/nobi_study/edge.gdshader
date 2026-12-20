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
	POSITION=PROJECTION_MATRIX*(MODELVIEW_MATRIX*vec4(VERTEX,1.)-vec4(0.,0.,retreat,0.));
}
void fragment(){ALBEDO=vec3(.016,.011,.014);}
