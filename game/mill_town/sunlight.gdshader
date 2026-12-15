shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D noise_map : filter_linear, repeat_enable;
uniform vec4 view;
uniform vec2 cast;
uniform vec2 leader;
uniform float dark;
uniform float evening;
uniform float clock_time;
uniform vec4 walls[16];
uniform int wall_count;
uniform vec4 trees[32];
uniform int tree_count;
uniform vec4 glow[24];
uniform int glow_count;

float noise_at(vec2 p) {
	return texture(noise_map,p/384.0).r;
}

float rectangle(vec2 d,vec2 r) {
	vec2 q = abs(d)-r;
	return length(max(vec2(0.),q))+min(max(q.x,q.y),0.);
}

void fragment() {
	vec3 paint = textureLod(scene,SCREEN_UV,0.0).rgb;
	vec2 p = view.xy + UV*view.zw;
	float tm = clock_time;
	vec2 breeze = vec2(tm,tm*0.41);
	// 三种空间尺度分别负责长云、疏枝和叶间亮斑。投影在世界里移动。
	float sky = noise_at(p*0.014-breeze*0.29)*0.68 + noise_at(p*0.036-breeze*0.48)*0.32;
	float sun = smoothstep(0.21,0.78,sky);
	vec2 bough = p+vec2(5.0,2.0)*sin(p.y*.023+tm*1.27)+breeze;
	float leaves = noise_at(bough*.25)*.68+noise_at(bough*.55)*.32;
	float shade = 0.0;
	float occlusion = 0.0;
	for(int i=0;i<16;i++){
		if(i>=wall_count) break;
		vec2 d = p-walls[i].xy;
		vec2 r = walls[i].zw;
		float edge = rectangle(d,r);
		if(edge < -20. || edge > 300.) continue;
		float contact = smoothstep(-16.,12.,edge);
		float h = clamp(r.y*.007,.52,1.32);
		vec2 vec = cast*h;
		// 墙体沿太阳方向投影。檐口离地越远，半影越宽，斜光留下斜边。
		vec2 normal=normalize(vec2(-vec.y,vec.x));
		vec2 width=r-vec2(10.);
		float side=abs(dot(d,normal))-dot(width,abs(normal));
		float inner = max(side,rectangle(d-vec*.5,width+abs(vec*.5)));
		float penumbra = mix(11.,53.,smoothstep(0.,114.,edge));
		float cone = (1.0-smoothstep(-penumbra,penumbra*1.21,inner))*contact;
		shade = max(shade,cone*(1.-smoothstep(50.,260.,edge)));
		occlusion=max(occlusion,contact*(1.-smoothstep(2.,55.,edge)));
	}
	for(int i=0;i<32;i++){
		if(i>=tree_count) break;
		vec2 d = p-trees[i].xy;
		float rad=trees[i].z;
		vec2 local = (d-cast*.64*rad/94.)*vec2(1.,1.25);
		float radius = dot(local,local)/(rad*rad);
		if(radius>2.6) continue;
		float leaf = 1.0-smoothstep(0.26,.80,leaves+radius*.24-.19);
		shade=max(shade,leaf*(1.-smoothstep(.45,2.15,radius))*.86);
		occlusion=max(occlusion,(1.0-smoothstep(0.0,rad*.56,length(d*vec2(1.,1.62))))*.57);
	}
	// 天光保留暗部冷色，日落时直射光偏暖。色调在连续时钟上平滑过渡。
	vec3 fill = vec3(.79,.85,.93);
	vec3 direct = mix(vec3(1.05,1.026,.965),vec3(1.16,.86,.63),evening);
	float sunlight = clamp((.42+.62*sun)*(1.-shade),0.,1.);
	vec3 day = paint*mix(fill,direct,sunlight);
	day=mix(day,day*vec3(.79,.83,.89),shade*.77);
	day+=vec3(.032,.021,.009)*sunlight;
	vec3 moon = paint*vec3(.295,.385,.60)+vec3(.021,.042,.098);
	moon+=paint*vec3(.085,.099,.109)*(sun+.48*(1.-smoothstep(0.,430.,length(p-leader))));
	vec3 base=mix(day,moon,dark)*(1.-occlusion*.25);
	float warm=0.;
	float flare=0.;
	for(int i=0;i<24;i++){
		if(i>=glow_count)break;
		vec2 d=p-glow[i].xy;
		float r=glow[i].z;
		float d2=dot(d,d)/(r*r);
		if(d2>5.) continue;
		float power=glow[i].w*(.98+.013*sin(tm*2.6+glow[i].x*.1)+.007*sin(tm*4.7));
		vec2 land=(d-vec2(0.,r*.45))*vec2(.81,1.46);
		warm+=power*(.85*exp(-d2*3.1)+.55*exp(-dot(land,land)*2.7/(r*r)));
		flare+=power*(.32*exp(-d2*22.)+.73*exp(-d2*187.));
	}
	warm=1.-exp(-warm*1.67);
	base=mix(base,paint*vec3(1.05,.80,.51)+vec3(.071,.041,.008),warm);
	base+=vec3(1.,.68,.27)*flare;
	float rim=smoothstep(.28,.73,length(UV-.5));
	base*=1.-rim*(.107+dark*.136);
	COLOR=vec4(base,1.);
}
