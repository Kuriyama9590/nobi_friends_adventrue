shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://mill_3d/cutaway.gdshaderinc"

varying vec3 place;
varying float foliage;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	foliage = smoothstep(-.025,.052,COLOR.g-COLOR.r);
	place = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float breeze = sin(dot(root.xz,vec2(1.04,.43))-TIME*2.6);
	float pulse = .34*sin(place.z*2.7+place.y-TIME*3.1);
	float bend = (.005+.003*VERTEX.y)*max(0.,VERTEX.y);
	VERTEX.x += (breeze+pulse)*bend*foliage;
}

float seed(vec3 q) {
	q = fract(q*vec3(.1031,.1013,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

void fragment() {
	if (hidden_by_camera(SCREEN_UV,INV_VIEW_MATRIX[2].xyz,FRAGCOORD.xy)) discard;
	vec3 ink = COLOR.rgb;
	float small = seed(floor(place*19.));
	float large = seed(floor(place*6.2+small*.38));
	ink += (.069*small+.103*large-.08)*mix(.36,1.,foliage);
	ink *= mix(vec3(.65,.697,.71),vec3(1.),smoothstep(-.04,.68,place.y));
	ALBEDO = pow(max(ink,vec3(.01)),vec3(2.2));
	ROUGHNESS = 1.;
}
