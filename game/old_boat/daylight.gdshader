shader_type canvas_item;
render_mode unshaded;

// 取景框左上角与宽高均用世界坐标，云影、灯晕不会在缩放时漂移。
uniform vec4 frame;
uniform float dusk = 0.0;
uniform vec2 lamp;
uniform vec2 mill;
uniform vec2 room;
uniform bool burning = false;
uniform sampler2D world_screen : hint_screen_texture, filter_linear, repeat_disable;

uniform float portrait = 0.0;
uniform bool indoors = false;

void fragment() {
	vec2 p = frame.xy + UV*frame.zw;
	vec3 color = textureLod(world_screen,SCREEN_UV,0.0).rgb;
	vec2 clouds = (p - vec2(12.0,5.0)*TIME)*vec2(0.003,0.005);
	float wisps = 0.36*sin(clouds.x+sin(clouds.y*0.68))+0.24*sin(clouds.y*1.61+cos(1.47*clouds.x));
	float cloud = smoothstep(-0.44,0.79,wisps+0.18*cos(dot(clouds,vec2(2.8,1.7))));
	float gold = max(0.0,1.0-abs(dusk-0.46)*2.17);
	vec3 day = color*mix(vec3(1.04,1.01,0.96),vec3(0.81,0.87,0.94),cloud);
	day += vec3(0.066,0.026,0.0)*(1.0-cloud);
	day *= vec3(1.0+gold*0.08,1.0-gold*0.16,1.0-gold*0.25);
	vec3 night = color*vec3(0.39,0.475,0.66) + vec3(0.012,0.035,0.105);
	vec2 local = p - room;
	if (indoors) {
		day = color*vec3(0.87,0.81,0.78);
		night = color*vec3(0.55,0.49,0.59)+vec3(0.018,0.025,0.078);
		float sun = (1.0-smoothstep(0.0,380.0,length((local-vec2(750.0,391.0))*vec2(1.0,0.61))));
		day += color*vec3(0.34,0.23,0.11)*sun;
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
	float vig = smoothstep(0.38,0.8,distance(UV,vec2(0.5)));
	COLOR = vec4(base*(1.0-vig*(0.10+0.13*dusk)),1.0);
}
