shader_type canvas_item;
render_mode unshaded;

// 每块矢量部件自带局部坐标。只给原有的填色加漫反射，保留墨线和单独的表情层。
instance uniform vec4 oval = vec4(0.0,0.0,1.0,1.0);
instance uniform int part = 0;
uniform vec3 skylight = vec3(-0.51,-0.72,0.0);
uniform vec3 lantern = vec3(0.0);
varying vec2 local;
varying vec4 axes;

void vertex() {
	local = (VERTEX - oval.xy)/oval.zw;
	// 左右镜像与低头时，光仍来自同一侧。
	axes = vec4(normalize(MODEL_MATRIX[0].xy),normalize(MODEL_MATRIX[1].xy));
}

void fragment() {
	vec2 q = local;
	if (part == 1) {
		// 两瓣耳朵分别受光，脸心留平，眼睛和腮红不随转头漂移。
		vec2 ear = vec2((abs(q.x)-0.43)*1.95*sign(q.x),(q.y+0.42)*1.78);
		q = mix(q,ear,smoothstep(0.24,0.64,-q.y));
	}
	vec2 n = q*mix(vec2(1.0),abs(q),0.54);
	float r2 = dot(n,n);
	n *= inversesqrt(max(1.0,r2));
	float face = sqrt(max(0.0,1.0-r2));
	vec2 screen = axes.xy*n.x+axes.zw*n.y;
	float key = dot(screen,skylight.xy)+0.72*face;
	float shade = 1.0-smoothstep(-0.72,0.68,key);
	// 脚边和下巴的接触影。日光从左上方照入，夜里保留冷色的天光。
	if (part == 2) shade += 0.42*(1.0-smoothstep(-0.30,0.26,q.y));
	vec3 light = vec3(1.0)-shade*mix(vec3(0.24,0.21,0.17),vec3(0.27,0.20,0.10),skylight.z);
	light += vec3(0.055,0.042,0.018)*smoothstep(0.78,1.02,key)*(1.0-skylight.z);
	float glint = smoothstep(-0.33,0.91,dot(screen,lantern.xy)+0.15*face);
	light += vec3(0.21,0.14,0.043)*glint*lantern.z;
	float fill = smoothstep(0.18,0.59,max(COLOR.r,max(COLOR.g,COLOR.b)));
	if (part == 3) {
		fill *= smoothstep(0.71,0.82,COLOR.g)*smoothstep(0.04,0.10,COLOR.g-COLOR.b);
	}
	COLOR.rgb *= mix(vec3(1.0),light,fill);
}
