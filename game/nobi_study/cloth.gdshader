shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 dye : source_color;
uniform vec3 trim : source_color;
uniform vec3 environment_tint=vec3(1.);
uniform int weave=0;
varying vec3 p;
void vertex(){p=VERTEX;}
void fragment(){
	vec3 n=normalize(NORMAL);
	vec3 c=dye;
	float x=UV.x, y=UV.y;
	// 经纬沿衣片展开，图案在背缝处闭合。按屏幕像素宽度淡出过细的织纹。
	float stripe=abs(fract(x*16.+.5)-.5);
	float fade=1.-smoothstep(.012,.04,fwidth(x));
	if(weave==1){
		float diamond=stripe*2.+abs(y-.5)*3.9;
		float snow=(1.-smoothstep(.69,.81,diamond))*smoothstep(.19,.32,diamond);
		snow=max(snow,1.-smoothstep(.026,.05,abs(abs(y-.5)-.305)));
		c=mix(c,trim,snow*.98);
	}else if(weave==2){
		float plaid=step(.32,fract(x*11.))*step(fract(x*11.),.63)+step(.48,fract(y*2.));
		c=mix(c,trim,.23*plaid);
		c=mix(c,vec3(.95,.6,.17),.55*max(step(.94,fract(y*2.)),step(.92,fract(x*11.)))*fade);
	}else if(weave==3){
		c=mix(c,trim,smoothstep(.25,.34,stripe)*.16);
	}else if(weave==4){
		c=mix(c,trim,smoothstep(.36,.41,fract(y*3.+x*3.))*.92);
	}else if(weave==5){
		float stitch=abs(fract(x*46.+.5)-.5);
		c*=1.-.19*fade*smoothstep(.2,.48,stitch);
	}
	float k=smoothstep(-.8,.95,dot(n,normalize(vec3(-.58,.72,.49))));
	float edge=pow(1.-clamp(n.z,0.,1.),3.);
	vec3 light=mix(vec3(.41,.38,.5),vec3(1.14,1.07,1.),k);
	vec3 color=c*light+edge*vec3(.052,.032,.02);
	if(weave==6) color+=vec3(1.,.81,.42)*pow(max(dot(n,normalize(vec3(-.4,.53,.75))),0.),24.);
	ALBEDO=mix(color,vec3(.026,.012,.019),1.-smoothstep(.015,.115,abs(PROJECTION_MATRIX[3][3]>.5?n.z:dot(n,normalize(VIEW)))))*environment_tint;
}
