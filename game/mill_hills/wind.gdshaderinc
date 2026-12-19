// 按世界坐标传递阵风。主波向东南走，叠加较快的叶尖抖动。
uniform float wind_time=0.;
vec2 hill_wind(vec3 p) {
	float phase = dot(p.xz, vec2(.62,.39)) - wind_time*1.72;
	float gust = sin(phase + .48*sin(dot(p.xz,vec2(.26,-.51)) - wind_time*.83));
	float ripple = sin(dot(p,vec3(1.73,.57,1.32))-wind_time*3.9);
	float crosswind = sin(dot(p.xz,vec2(.48,-.69))-wind_time*1.23);
	return vec2(.846,.533)*(.31+.51*gust+.12*ripple) + vec2(-.533,.846)*(.16*crosswind+.075*ripple);
}
