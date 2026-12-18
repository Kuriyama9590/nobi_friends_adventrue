shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float intensity;
void vertex() {
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0],INV_VIEW_MATRIX[1],INV_VIEW_MATRIX[2],MODEL_MATRIX[3]);
}
void fragment() {
	float d=length(UV-.5)*2.;
	float glow=pow(max(0.,1.-d),3.);
	ALBEDO=vec3(1.,.48,.113);
	ALPHA=intensity*glow*.82;
}
