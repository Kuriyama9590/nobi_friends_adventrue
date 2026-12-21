shader_type spatial;
render_mode unshaded, cull_back, blend_mix, shadows_disabled;
void fragment(){
	float rim = pow(1.0-clamp(dot(VIEW,NORMAL),0.0,1.0),2.0);
	float gleam = smoothstep(.959,.985,dot(NORMAL,normalize(vec3(-.4,.52,.68))));
	ALBEDO = mix(vec3(.45,.84,.95),vec3(.99,.99,1.),gleam);
	ALPHA = .09+.61*rim+.49*gleam;
}
