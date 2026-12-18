shader_type sky;
uniform float daylight = 1.;
float seed(vec2 p){
	vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float wash(vec2 p){
	vec2 u=smoothstep(vec2(0.),vec2(1.),fract(p)), i=floor(p);
	return mix(mix(seed(i),seed(i+vec2(1,0)),u.x),mix(seed(i+vec2(0,1)),seed(i+1.),u.x),u.y);
}
void sky(){
	vec3 d=EYEDIR;
	float h=max(0.,d.y);
	vec3 top=mix(vec3(.009,.019,.067),vec3(.092,.43,.76),daylight);
	vec3 haze=mix(vec3(.115,.174,.32),vec3(1.,.888,.68),daylight);
	haze+=vec3(.34,.056,.012)*4.*daylight*(1.-daylight);
	vec3 air=mix(haze,top,smoothstep(-.09,.48,h));
	vec2 uv=d.xz/(h+.072);
	vec2 p=uv*vec2(1.45,2.6);
	float tint=wash(p)*.63+wash(p*2.8)*.25+wash(p*6.8)*.12;
	float cloud=smoothstep(.48,.69,tint)*smoothstep(.015,.16,h);
	vec3 chalk=mix(vec3(.11,.16,.275),vec3(1.,.968,.87),daylight);
	air=mix(air,chalk,cloud*(.42+.58*smoothstep(.51,.57,tint)));
	vec2 stars=d.xz/(h+1.)*123.;
	air+=step(.976,seed(floor(stars)))*(1.-smoothstep(.045,.154,length(fract(stars)-.5)))*(1.-daylight)*smoothstep(0.,.23,h);
	COLOR=air;
}
