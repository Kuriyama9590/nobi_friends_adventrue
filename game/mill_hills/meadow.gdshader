shader_type spatial;
uniform float wind_time=0.;
render_mode cull_disabled, specular_disabled;
uniform vec3 feet[5];
varying float lift;
varying float hue;
void vertex() {
	vec3 world = MODEL_MATRIX[3].xyz;
	lift = smoothstep(.0,.225,VERTEX.y);
	hue=.5+.25*sin(world.x*1.18+world.z*.67)+.25*sin(world.z*1.91-world.x*.43);
	vec2 bend = vec2(.042*sin(world.x*.91 + world.z*1.36 + wind_time*2.)+.018, .02*cos(world.z + wind_time));
	for (int i=0; i<5; i++){
		vec2 delta = world.xz-feet[i].xz;
		float close = 1.-smoothstep(.05,.67,length(delta));
		bend += delta * close * .68;
		VERTEX.y *= 1.-.55*close;
	}
	VERTEX.xz += bend*lift;
}
void fragment() {
	NORMAL = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	vec3 ink=COLOR.rgb;
	if (ink.g>ink.r) ink*=mix(vec3(.76,.91,1.04),vec3(1.095,1.045,.88),hue);
	ALBEDO=pow(ink,vec3(2.2))*mix(vec3(.43,.51,.48),vec3(1.14,1.12,.97),lift);
}
