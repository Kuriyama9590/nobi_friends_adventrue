shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://mill_hills/wind.gdshaderinc"
void vertex() {
	// 混合批次中石子、土畦、廊柱的 UV.x 非负，保持原位。
	if (UV.x<0.) {
		vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
		VERTEX.xz-=hill_wind(world)*UV.x;
	}
}
void fragment() {
	ALBEDO=pow(COLOR.rgb,vec3(2.2));
	ROUGHNESS=1.;
}
