shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
uniform float light;
uniform float blink;
uniform float room;
varying vec3 n;
varying vec3 p;
void vertex(){
	n=MODEL_NORMAL_MATRIX*NORMAL;
	p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec3 face=normalize(n);
	vec3 eye=normalize(CAMERA_POSITION_WORLD-p);
	float lit=dot(face,normalize(vec3(.55,.79,.4)));
	float moon=dot(face,normalize(vec3(-.53,.71,-.59)));
	float edge=pow(1.-abs(dot(face,eye)),2.7);
	float cold=pow(max(0.,moon),2.1);
	vec3 c=COLOR.rgb;
	vec3 wrap=mix(vec3(.596,.622,.749),vec3(.773,.731,.728),room);
	wrap+=vec3(.387,.274,.185)*(.46+.52*lit)*(.92+.316*light);
	wrap+=vec3(.061,.142,.227)*cold;
	vec3 tint=c*wrap;
	tint+=vec3(.36,.59,.798)*(.243*edge+.113*cold);
	tint+=vec3(.987,.63,.2)*max(0.,lit)*(.06+.14*light)*edge;
	if(room>.5){
		vec3 toLamp=p-vec3(4.58,5.63,1.39);
		tint+=vec3(.231,.12,.035)*exp2(-1.56*dot(toLamp,toLamp));
		tint+=vec3(.033,.023,.03);
	}
	if(blink>.0 && c.r>.66 && c.g>.36 && c.b<.47){
		float gilded=pow(max(0.,dot(reflect(-eye,face),normalize(vec3(-.61,.48,.313)))),9.);
		tint+=vec3(1.,.84,.354)*gilded*blink;
	}
	ALBEDO=pow(clamp(tint,vec3(.012),vec3(1.14)),vec3(2.2));
}
