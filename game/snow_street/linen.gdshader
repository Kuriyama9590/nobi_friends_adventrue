shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 bed_tones[5];
varying vec3 up;
varying float bed_x;
void vertex(){ up=NORMAL; bed_x=VERTEX.x; }
float band(float q,float r){
	float e=max(.0006,fwidth(q)*.58);
	return 1.-smoothstep(r-e,r+e,abs(q));
}
float stitch(float q,float n){
	return band(fract(q*n+.5)-.5,.32);
}
void fragment(){
	vec2 p=UV;
	float lip=UV2.y;
	vec3 n=normalize(up);
	float s=.75+.25*max(0.,dot(n,normalize(vec3(-.43,.8,.43))));
	vec3 c=COLOR.rgb;
	vec3 cream=vec3(1.,.918,.76);
	float l=UV2.x;
	if(l>1.5 && l<2.5){
		vec4 tint=bed_tones[clamp(int(floor((bed_x-2.)/1.6)),0,4)];
		c=mix(c,tint.rgb*max(c.r,max(c.g,c.b))*1.35,tint.a);
		vec2 warp=p*5.14;
		float tartan=band(fract(warp.x)-.5,.13)+band(fract(warp.y)-.5,.13);
		c*=.92+.073*tartan;
		float hem=abs(p.y-.422);
		c=mix(c,c*vec3(.58,.55,.64),band(hem,.114)*.8);
		c=mix(c,cream,band(hem-.114,.007)+.66*band(hem-.132,.003));
		vec2 q=vec2(fract(p.x/.34+.5)-.5,(p.y-.422)/.34);
		q=abs(q);
		float tip=max(q.x,q.y);
		float sprig=min(q.x,q.y);
		float flake=max(band(sprig,.021),band(sprig-abs(tip-.132),.022)*step(.13,tip)*step(tip,.195));
		flake=max(flake,band(tip-sprig,.026)*step(tip,.148))*step(tip,.242);
		float diamond=band(.42-q.x+q.y,.029);
		c=mix(c,cream,clamp(max(flake,diamond),0.,1.)*band(hem,.098));
		c=mix(c,cream,.7*band(lip-.03,.003)*stitch(p.x+p.y,48.));
	}else{
		c*=.956+.044*band(fract(p.x*13.)-.5,.26);
		c=mix(c,vec3(.7,.43,.25),.65*band(lip-.038,.005));
		if(l>2.5){
			c=mix(c,vec3(.68,.24,.22),.9*band(p.y-.257,.007));
			c=mix(c,vec3(.73,.5,.21),band(p.y-.277,.004));
		}
	}
	float aa=1.-smoothstep(.0018,.0055,length(fwidth(p)));
	float weave=sin(p.x*1130.)*sin(p.y*1180.)+.47*sin(p.y*738.+sin(p.x*403.));
	c*=1.+aa*.069*weave;
	c*=.91+.09*smoothstep(.012,.048,lip);
	ALBEDO=pow(c*s*vec3(1.,.978,.98),vec3(2.2));
}
