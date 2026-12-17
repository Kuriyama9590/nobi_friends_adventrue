shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://mill_3d/cutaway.gdshaderinc"
uniform float breeze;
varying vec2 cloth;

void vertex(){
	cloth=VERTEX.xy;
	float free_end=max(-VERTEX.y,0.);
	vec3 pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float gust=1.95*breeze+pos.x*1.84-pos.z*.52-free_end*3.7;
	float flutter=.62*sin(gust)+.38*sin(gust*2.3+pos.x*3.);
	VERTEX.z+=free_end*(.088+.075*flutter);
	VERTEX.x+=free_end*.051*sin(gust*.86);
	VERTEX.y+=free_end*.017*(1.+flutter);
}
void fragment() {
	if (hidden_by_camera(SCREEN_UV,INV_VIEW_MATRIX[2].xyz,FRAGCOORD.xy)) discard;
	float weave=sin(93.*cloth.x)*sin(92.*cloth.y);
	ALBEDO=pow(COLOR.rgb,vec3(2.2))*(1.+.084*weave);
	ROUGHNESS=1.;
}
