// 两组不同速度的波峰沿观察方向错开。水池、河流沿用同一散步时钟。
uniform float water_time;
uniform float daylight = 1.;
float crest(vec2 p, float t) {
	float drift=sin(p.x*.94+p.y*.37+t*.71)*.16+sin(p.y*1.83-t*.84)*.085;
	vec2 q=p;
	float r=noise_at(vec2(q.x*.79+t*.21,(q.y+drift)*5.1-t*.82));
	float s=noise_at(vec2(q.x*2.65-t*.4,(q.y-drift)*9.+t*.58));
	return r*.66+.34*s;
}
vec3 shallows(vec2 p, float deep, float edge, vec3 eye, float swell, float r) {
	float t=water_time;
	float reflection=pow(1.-clamp(eye.y,0.,1.),2.);
	float wave=sin(32.*edge+3.8*r-2.4*t);
	vec3 water=mix(vec3(.315,.717,.61),vec3(.045,.365,.475),deep);
	water+=vec3(-.028,.139,.146)*swell;
	vec3 reflected=mix(vec3(.16,.36,.36),vec3(.59,.8,.86),smoothstep(.36,.64,deep+r*.27));
	water=mix(water,reflected,reflection*(.32+.32*r));
	float glint=smoothstep(.745,.89,r)*(.39+.61*reflection);
	float lace=(1.-smoothstep(.56,.82,edge))*(.105+.19*smoothstep(.31,.97,wave));
	return water+vec3(.7,.89,.91)*glint+vec3(.74,.69,.48)*lace+(r-.5)*.146;
}
