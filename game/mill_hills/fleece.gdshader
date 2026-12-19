shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "res://mill_hills/wool.gdshaderinc"

void fragment() {
	vec3 base=pow(COLOR.rgb,vec3(2.2));
	ALBEDO=base;
	if (COLOR.a<.5) {
		ALBEDO=wool_surface(base,NORMAL,VIEW);
	}
	ROUGHNESS=.98;
}
