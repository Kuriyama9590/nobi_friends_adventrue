shader_type spatial;
render_mode cull_disabled, fog_disabled, ambient_light_disabled, specular_disabled;

// 共用街区日照。材质在导入时按 Blender 部件名分开，顶点始终来自母版。
uniform vec4 sun_ray = vec4(-0.56,0.76,0.34,0.0);
#include "res://snow_street/radiance.gdshaderinc"
uniform sampler2D needles : filter_linear_mipmap_anisotropic, repeat_disable;
uniform int part = 0; // 0 木质，1 针叶，2 覆雪
uniform int family = 0; // 0 挂雪云杉，1 雪冠松，2 幼云杉，3 庭松，4 花楸
varying vec3 place;
varying vec3 world_normal;
varying vec4 crown;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	float height = clamp((place.y-INSTANCE_CUSTOM.y)*INSTANCE_CUSTOM.z,0.,1.);
	float rim = length(place.xz-MODEL_MATRIX[3].xz)*INSTANCE_CUSTOM.z;
	crown = vec4(INSTANCE_CUSTOM.x,height,INSTANCE_CUSTOM.w,smoothstep(.012,.22,rim+.145*height));
}

void fragment() {
	vec3 n = normalize(world_normal) * (FRONT_FACING ? 1. : -1.);
	float height = crown.y;
	float night = sun_ray.w;
	float altitude = smoothstep(-.82,.95,n.y);
	float sun = dot(n,sun_ray.xyz);
	float side = smoothstep(-.48,.86,sun);
	float range_m = distance(CAMERA_POSITION_WORLD,place);
	vec3 color;
	if (part == 1) {
		vec4 sprig = texture(needles,UV);
		// 远景保留细针，裁剪边缘不进透明队列。
		if (sprig.a < mix(.48,.31,smoothstep(7.,40.,range_m))) { discard; }
		vec3 deep = mix(vec3(.103,.246,.247),vec3(.129,.287,.237),crown.x);
		vec3 fresh = mix(vec3(.314,.506,.435),vec3(.400,.553,.410),crown.x);
		float speck = clamp(sprig.g * 1.9,.0,1.);
		color = mix(deep,fresh,.31*height+.31*speck+.18*side+.20*altitude);
		// 庭树的细枝上只有薄霜。花楸原图的浆果保留暖色。
		if (family >= 2) {
			float frost = smoothstep(.52,.98,altitude)*(.23+.77*height)*(.50+.50*speck);
			vec3 crystal = mix(vec3(.60,.75,.79),vec3(.84,.91,.98),side);
			if (family == 4) {
				float berry = smoothstep(.045,.21,sprig.r-sprig.g);
				color = mix(vec3(.294,.390,.425),vec3(.669,.744,.738),.33*height+.34*speck+.33*side);
				color = mix(mix(color,crystal,frost),vec3(.815,.239,.114),berry);
			} else {
				color = mix(color,crystal,frost*(family == 2 ? .87 : .64));
			}
		}
		color *= mix(vec3(.89,.92,.94),vec3(1.07,1.03,.962),side);
		color *= mix(vec3(1.),vec3(.39,.525,.66),night);
	} else if (part == 2) {
		vec3 cool = mix(vec3(.374,.492,.669),vec3(.175,.227,.366),night);
		vec3 light = mix(vec3(.895,.933,.997),vec3(.461,.553,.756),night);
		float soft = clamp(.46*altitude+.25*side+.22*crown.w+.07*height,.0,1.);
		color = mix(cool,light,soft);
		color += vec3(.06,.011,.018)*(1.-abs(.5-night)*2.);
	} else {
		color = mix(vec3(.247,.153,.129),vec3(.559,.362,.235),.16+.36*side+.23*altitude+.19*height);
		color *= mix(vec3(1.),vec3(.51,.55,.72),night);
	}
	// 暖色随点灯程度渐变，原灯泡和辉光仍由街区灯点绘制。
	vec4 grid=probe(place+n*.32);
	color *= (.76+.24*grid.a)*(.78+.22*smoothstep(.025,.34,height));
	color += min(grid.rgb,vec3(.34,.23,.15))*(.16+.52*night);
	color += vec3(.075,.037,.006) * crown.z * night * (1.-smoothstep(.62,.96,height));
	float far_fade=1.-.74*smoothstep(35.,102.,CAMERA_POSITION_WORLD.y);
	float veil=1.-exp(-max(.0,range_m-8.)*.0102);
	float fog=mix(veil,smoothstep(24.,160.,range_m),.24)*far_fade;
	vec3 mist=mix(vec3(.698,.771,.851),vec3(.208,.261,.435),night);
	mist+=vec3(.142,.009,.014)*(1.-abs(.5-night)*2.);
	vec3 linear=pow(max(vec3(0.),mix(color,mist,fog*(.9-.18*night))),vec3(2.2));
	float reach=(1.-smoothstep(19.,30.,range_m))*(1.-fog)*mix(1.,.48,night);
	float direct=smoothstep(.01,.39,sun);
	vec3 shade=mix(vec3(1.),vec3(.70,.785,.918),reach*(.25+.75*direct));
	vec3 tone=mix(vec3(1.056,1.026,.994),vec3(.98,1.02,1.078),night);
	EMISSION=linear*shade;
	ALBEDO=linear*direct*(tone-shade);
}

void light() {
	DIFFUSE_LIGHT+=vec3(ATTENUATION);
}
