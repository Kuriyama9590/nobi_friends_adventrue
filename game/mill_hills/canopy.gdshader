shader_type spatial;
#include "res://mill_hills/wind.gdshaderinc"
render_mode cull_disabled, specular_disabled;
#include "res://mill_3d/cutaway.gdshaderinc"

instance uniform float tree_limit = 0.;
varying vec3 rest_position;
varying float foliage;
varying flat float pine_mask;

void vertex() {
	foliage = 1.-step(.75,COLOR.a);
	pine_mask = 1.-step(.375,COLOR.a);
	rest_position=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if (foliage>.5) {
		// 同一阵风下松枝比阔叶稳，固定木质不参与形变。
		vec2 breeze=hill_wind(rest_position)*mix(1.,.62,pine_mask);
		VERTEX.xz+=breeze*.108;
		VERTEX.y-=dot(breeze,breeze)*.011;
	}
}

float seed(vec3 q) {
	q = fract(q*vec3(.1031,.1013,.0973));
	q += dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}

float wash(vec2 p) {
	vec2 i=floor(p);
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(seed(vec3(i,1.)),seed(vec3(i+vec2(1.,0.),1.)),f.x),
		mix(seed(vec3(i+vec2(0.,1.),1.)),seed(vec3(i+1.,1.)),f.x),f.y);
}

#include "res://mill_hills/foliage.gdshaderinc"

// 保留街景里看得见的短叶笔触，沿三个投影面混色，避免侧面拉长。
float leaves(vec2 p) {
	float hue=wash(p*2.36);
	vec2 cell=p*vec2(5.5,8.8)+hue*1.29;
	float fade=1.-smoothstep(.23,1.,length(fwidth(cell)));
	cell.x+=.5*mod(floor(cell.y),2.);
	float tint=seed(vec3(floor(cell),3.));
	vec2 leaf=fract(cell)-.5;
	leaf.y+=leaf.x*(tint-.5)*1.37;
	float brush=1.-smoothstep(.25,.475,abs(leaf.y)*1.41+leaf.x*leaf.x*1.92);
	return fade*brush*(tint-.27)*.32+.11*(hue-.44);
}

void fragment() {
	if (tree_limit<=0. || -VERTEX.z<tree_limit){
		if (tree_limit>0. && -VERTEX.z<2.35 && dot(INV_VIEW_MATRIX[2].xyz,window_dir)>.997) discard;
		if (hidden_by_camera(SCREEN_UV,INV_VIEW_MATRIX[2].xyz,FRAGCOORD.xy)) discard;
	}
	vec3 ink = COLOR.rgb;
	vec2 p=vec2(rest_position.x+.72*rest_position.z,rest_position.y+.24*rest_position.x-.3*rest_position.z);
	if(foliage>.4) {
		vec3 normal=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
		ink=paint_foliage(ink,rest_position,normal,pine_mask);
		if (pine_mask<.5) {
			vec3 strokes=vec3(leaves(rest_position.zy),leaves(rest_position.xz),leaves(rest_position.xy));
			ink+=vec3(1.,.84,.38)*dot(normal*normal,strokes);
		}
	} else if(ink.r<.69) {
		vec2 line=vec2((rest_position.x+rest_position.z*.64)*19.,rest_position.y*1.26);
		float vein=wash(line+wash(p*1.55)*2.);
		ink+=vec3(.156,.109,.076)*(vein-.52);
	}
	ALBEDO = pow(max(ink,vec3(.01)),vec3(2.2));
	ROUGHNESS = 1.;
}
