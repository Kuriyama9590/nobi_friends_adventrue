shader_type spatial;
render_mode unshaded,cull_disabled;
uniform float night;
varying vec3 pos;
varying vec3 norm;
void vertex(){pos=VERTEX;norm=NORMAL;}
float hash(vec2 p){
	vec3 q=fract(vec3(p.xyx)*vec3(.1031,.103,.0973));
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
void fragment(){
	vec2 q=pos.xz+pos.y*vec2(.47,.81)+UV2.y;
	float broad=noise(q*8.);
	float grain=noise(q*73.);
	float small=noise(q*163.);
	vec3 n=normalize(norm+(.054*grain-.027));
	vec3 sun=normalize(vec3(-.42,.85,.39));
	float light=max(0.,dot(n,sun));
	float wet=1.-smoothstep(.51,.587,pos.y+.03*broad);
	vec3 c=COLOR.rgb;
	if(UV2.x<.5){
		float layer=q.y*33.+q.x*9.+broad*3.+.38*grain;
		c*=.75+.26*broad+.16*grain+.14*small;
		c+=.078*pow(abs(sin(layer)),24.)*smoothstep(.45,.85,broad);
		c+=.12*smoothstep(.81,.95,small);
		c=mix(c,c*vec3(.58,.73,.76),wet*.86);
		vec3 view=normalize(INV_VIEW_MATRIX[3].xyz-pos);
		c+=wet*(.115*pow(1.-max(0.,dot(n,view)),3.)+.28*pow(max(0.,dot(normalize(sun+view),n)),19.));
	}else{
		c*=.983+.034*grain;
	}
	c*=mix(vec3(.61,.65,.78),vec3(1.08,1.01,.97),light);
	c*=mix(vec3(1.),vec3(.62,.68,.85),night);
	c+=vec3(.18,.092,.033)*night*(.5+.5*cos(pos.x*3.));
	ALBEDO=pow(c,vec3(2.2));
}
