shader_type canvas_item;
render_mode unshaded;

// 取景框左上角与宽高均用世界坐标，云影、灯晕不会在缩放时漂移。
uniform vec4 frame;
uniform float dusk = 0.0;
uniform vec2 lamp;
uniform vec2 mill;
uniform vec2 room;
uniform bool burning = false;
uniform bool campfire = false;
// 松林营地原点叠加 highlands.gd 中火焰的局部中心 (91,-47)。
uniform vec2 hearth = vec2(-1639.0,533.0);
uniform sampler2D world_screen : hint_screen_texture, filter_linear, repeat_disable;

uniform float portrait = 0.0;
uniform bool indoors = false;

float patch(vec2 tile) {
	vec3 v = fract(vec3(tile.xyx)*vec3(0.1031,0.1030,0.0973));
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}

float vapour(vec2 p) {
	vec2 tile = floor(p);
	vec2 f = smoothstep(vec2(0.0),vec2(1.0),fract(p));
	return mix(mix(patch(tile),patch(tile+vec2(1.0,0.0)),f.x),
			mix(patch(tile+vec2(0.0,1.0)),patch(tile+1.0),f.x),f.y);
}

void fragment() {
	vec2 p = frame.xy + UV*frame.zw;
	vec3 color = textureLod(world_screen,SCREEN_UV,0.0).rgb;
	vec3 day = color;
	vec3 night = color*vec3(0.39,0.48,0.70) + vec3(0.012,0.035,0.091);
	vec2 local = p - room;
	if (indoors) {
		day = color*vec3(0.87,0.81,0.78);
		night = color*vec3(0.55,0.49,0.59)+vec3(0.018,0.025,0.078);
		float sun = (1.0-smoothstep(0.0,380.0,length((local-vec2(750.0,391.0))*vec2(1.0,0.61))));
		day += color*vec3(0.34,0.23,0.11)*sun;
	} else {
		// 两层薄云以不同速度掠过河谷。云下保留偏冷的天光，日落时低处的草色转暖。
		vec2 clouds = (p-vec2(16.0,6.0)*TIME)*vec2(0.0022,0.0034);
		float wisps = vapour(clouds*2.9+vec2(0.064,0.018)*TIME);
		float cloud = smoothstep(0.24,0.76,0.69*vapour(clouds)+0.31*wisps);
		float gold = max(0.0,1.0-abs(dusk-0.46)*2.17);
		day = color*mix(vec3(1.067,1.043,0.965),vec3(0.78,0.865,0.96),cloud);
		day += vec3(0.031,0.018,0.006)*(1.0-cloud);
		day *= vec3(1.0+gold*0.16,1.0-gold*0.13,1.0-gold*0.28);
		night *= 1.055-0.11*cloud;
	}
	float d = length((p-lamp)*vec2(1.0,1.17))/(indoors? 1.94:1.0);
	float g = length((p-lamp-vec2(0.0,47.0))*vec2(0.85,1.7))/(indoors? 2.1:1.0);
	float pulse = 1.0+0.019*sin(TIME*2.74)+0.008*sin(TIME*4.8);
	float light = burning ? 1.0-smoothstep(8.0,224.0*pulse,d) : 0.0;
	float pool = burning ? 1.0-smoothstep(0.0,142.0*pulse,g) : 0.0;
	float wheel = 1.0-smoothstep(0.0,180.0,length(p-mill));
	float bounce = portrait*(1.0-smoothstep(185.0,560.0,length(local-vec2(830.0,497.0))));
	float power = clamp(light*0.96 + pool*0.37 + wheel*0.77 + bounce*0.73,0.0,1.0);
	vec3 base = mix(day,night,smoothstep(0.12,1.0,dusk));
	vec3 warm = color*vec3(1.04,0.96,0.81) + vec3(0.067,0.035,0.004);
	base = mix(base,warm,power);
	if (burning) {
		base += vec3(0.31,0.18,0.043)*exp(-d/29.0)*pulse;
	}
	if (campfire && !indoors) {
		float flicker = 1.0+0.047*sin(TIME*9.0)+0.027*sin(TIME*13.2);
		float distance_fire = length((p-hearth)*vec2(1.0,1.23));
		float spill = 1.0-smoothstep(20.0,294.0*flicker,distance_fire);
		base = mix(base,warm,0.81*spill);
		base += vec3(0.42,0.17,0.027)*exp(-distance_fire/90.0)*flicker;
	}
	float vig = smoothstep(0.38,0.8,distance(UV,vec2(0.5)));
	COLOR = vec4(base*(1.0-vig*(0.10+0.13*dusk)),1.0);
}
