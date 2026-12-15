shader_type canvas_item;
render_mode unshaded;

// 首帧在河岸缓存中按地图坐标着色。UV.x 是地表类型，UV.y 是横穿小路的进度。
uniform sampler2D grain : filter_linear, repeat_enable;
varying vec2 ground;

void vertex() {
	ground = VERTEX;
}

float pigment(vec2 p) {
	return texture(grain,p/512.0).r - 0.5;
}

void fragment() {
	if (UV.x > 0.5) {
		vec2 p = ground*vec2(1.0,1.46);
		float field = pigment(p*0.112);
		float clump = pigment(p*vec2(0.35,0.59)+field*29.0);
		float stroke = pigment(p*vec2(1.3,2.2)+clump*5.0);
		float tooth = pigment(p*3.8);
		float wash = field*0.36 + clump*0.22 + stroke*0.14 + tooth*0.09;
		if (UV.x < 1.5) {
			// 沿草甸洼地积起青色，坡面留几团浅黄的干笔。
			float stems = pigment(vec2(4.2*p.x-1.05*p.y,1.45*p.y));
			float crest = smoothstep(0.13,0.42,clump+stroke*0.55+stems*0.33);
			COLOR.rgb += vec3(0.89,0.76,0.41)*wash + vec3(0.105,0.094,0.03)*crest;
			COLOR.rgb += stems*0.154;
		} else if (UV.x < 2.5) {
			// 路心被踩实，两侧泥土显暗，草从边缘零碎地探进来。
			float edge = abs(2.0*UV.y-1.0);
			float wear = edge+field*0.28+clump*0.15+tooth*0.18;
			float rut = 1.0-smoothstep(0.0,0.15,abs(wear-0.37));
			COLOR.rgb += vec3(0.88,0.8,0.58)*(wash*0.53+rut*0.041+tooth*0.14);
			COLOR.rgb -= vec3(0.11,0.088,0.055)*smoothstep(0.55,0.79,wear);
			COLOR.a *= 1.0-smoothstep(0.63,0.92,wear);
		} else {
			COLOR.rgb += vec3(0.59,0.55,0.51)*wash;
		}
	}
}
