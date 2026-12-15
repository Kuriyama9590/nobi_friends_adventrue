shader_type canvas_item;
render_mode unshaded;

// 与静态湖床、河床共用顶点。UV.x 存相对水深，UV.y 区分河与湖。
uniform sampler2D riverbed : filter_linear, repeat_disable;
uniform sampler2D reflection : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear, repeat_enable;
uniform vec2 origin;
uniform vec2 extent;
uniform vec4 skiff;
uniform vec4 impulses[12];
uniform int wave_count;
uniform float gate;
uniform float gate_time;
varying vec2 point;

void vertex() {
	point = VERTEX;
}

float swell(vec2 p) {
	return texture(grain,p/512.0).r-0.5;
}

// 图集中的小船、北桥、南桥有不同的吃水线。纵向压缩镜像，波面法线打散远端的倒影。
vec4 reflected(vec2 p,vec2 tilt,float wave) {
	float x = p.x-2210.0;
	float line = 0.0;
	float row = 0.0;
	float reach = 0.0;
	vec2 local = (p-skiff.xy)/skiff.zw;
	if (local.y>0.0 && local.y<380.0 && abs(local.x)<326.0) {
		x = local.x;
		line = 152.0 - x*(0.0013*x+0.087);
		p.y = local.y;
		row = 290.0;
		reach = 207.0;
	} else if (p.y>605.0 && p.y<905.0) {
		line = 146.0 + 0.00007*x*x;
		p.y -= 530.0;
		row = 758.0;
		reach = 159.0;
	} else if (p.y>2420.0 && p.y<2690.0) {
		line = 129.0;
		p.y -= 2340.0;
		row = 1242.0;
		reach = 115.0;
	} else {
		return vec4(0.0);
	}
	float below = p.y - line;
	if (below<0.0 || below>reach) { return vec4(0.0); }
	vec2 offset = tilt*vec2(39.0,16.0)*(0.65+below*0.02);
	vec2 uv = (vec2(640.0+x,row+line-2.1*below)+offset)/vec2(1280.0,1440.0);
	vec4 picture = texture(reflection,uv);
	float fade = (1.0-smoothstep(0.0,reach,below))*(0.53+wave*0.77);
	return vec4(picture.rgb*vec3(0.52,0.63,0.72),picture.a*fade);
}

void fragment() {
	float depth = clamp(UV.x,0.0,1.0);
	// 河心的长波顺流而下，岸边流速小。湖面主要受西北风推动。
	vec2 stream = mix(vec2(1.6,18.0),vec2(5.2,1.4),UV.y);
	float jet = 1.0-smoothstep(16.0,375.0,distance(point,vec2(1851.0,2008.0)));
	vec2 drift = point - TIME*stream;
	float froth = swell((drift - vec2(28.0,83.0)*gate_time)*vec2(0.7,1.3));
	float long_wave = swell(drift*vec2(0.062,0.22));
	vec2 ripple = (drift + vec2(long_wave*16.0,long_wave*7.0))*vec2(0.19,0.89);
	float chop = swell(ripple + TIME*vec2(-2.5,3.5)) + gate*jet*froth;
	float cross = swell((point-vec2(9.0,4.0)*TIME)*vec2(0.54,1.97)+chop*3.8);
	vec2 tilt = vec2(chop+long_wave*0.39,long_wave+cross*0.52);
	// 波前沿水面扩散，纵向按镜头透视收短。arrive 为波峰相位，斜率决定折射。
	float rings = 0.0;
	for (int i=0; i<wave_count; i++) {
		vec4 impact = impulses[i];
		vec2 delta = (point-impact.xy-impact.z*stream*0.55)*vec2(1.0,1.86);
		float r = length(delta);
		float arrive = r-82.0*impact.z;
		if (abs(arrive)<38.0) {
			float slope = sin(0.53*arrive)*exp(-0.0033*arrive*arrive);
			slope *= impact.w*(1.0-smoothstep(0.0,1.95,impact.z));
			tilt += slope*delta/max(1.0,r);
			rings += slope;
		}
	}
	// 浅水能看见石子被波面折射，深水以天光倒影为主。
	vec2 bend = tilt*vec2(9.0,5.2)*smoothstep(0.0,0.11,depth);
	vec3 bed = texture(riverbed,(point+bend-origin)/extent).rgb;
	float sky = smoothstep(-0.31,0.38,long_wave+chop*0.48);
	vec3 sky_color = mix(vec3(0.06,0.26,0.32),vec3(0.51,0.82,0.86),sky);
	vec3 water = mix(bed,sky_color,depth*0.22);
	if (UV.y<0.5) {
		vec4 mirrored = reflected(point,tilt,chop);
		water = mix(water,mirrored.rgb,mirrored.a*smoothstep(0.01,0.22,depth));
	}
	water += vec3(0.47,0.56,0.51)*(rings*0.54+jet*gate*abs(cross));
	float crest = chop+cross*0.54+long_wave*0.41;
	float glint = smoothstep(0.37,0.57,crest);
	float caustic = 1.0-smoothstep(0.0,0.075,abs(chop+cross*0.28-long_wave));
	float shallow = 1.0-smoothstep(0.11,0.54,depth);
	float foam = 1.0-smoothstep(0.005,0.025,abs(depth-0.04-0.085*chop-0.048*long_wave));
	water += vec3(0.75,0.96,1.0)*(chop*0.14+cross*0.055);
	water += vec3(0.98,1.0,0.83)*(glint*0.68 + shallow*caustic*0.066 + foam*0.31);
	COLOR = vec4(water,smoothstep(0.0,0.035,depth));
}
