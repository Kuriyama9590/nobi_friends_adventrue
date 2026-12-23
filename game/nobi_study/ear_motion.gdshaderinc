uniform float flick=0.;
uniform float breath=0.;
uniform float ear_touch=0.;
uniform mat4 ear_motion;
uniform bool round_bibi=false;
// 同一接触平面投到两张脸的局部空间，毛色和描边一起压平。
// w 为头心到接触面的有符号距离。单人预览保持零向量。
uniform vec4 cheek_plane=vec4(0.);

// 同一张皮肤上，脸不动，耳根随头顶呼吸，垂耳末端随关节摆动。
void bend_ear(inout vec3 p,inout vec3 n,float weight){
	float tip=smoothstep(41.,96.,p.y);
	float side=sign(ear_touch);
	float pressure=smoothstep(1.,33.,p.x*side)*abs(ear_touch)*tip*tip;
	p+=pressure*vec3(3.3*side,-8.6,-4.7);
	n=normalize(n+pressure*vec3(.08*side,.039,-.075));
	vec3 root=p+tip*vec3(1.8*breath,0.,flick+.038*p.x*breath);
	if(weight>0.){
		p=mix(root,(ear_motion*vec4(p,1.)).xyz,weight);
		n=normalize(mix(n,mat3(ear_motion)*n,weight));
	}else{
		p=root;
	}
	if(cheek_plane.w<0.){
		vec3 axis=cheek_plane.xyz;
		// 脸颊贴实，越靠近耳冠越早让开，保留垂耳外沿的圆弧。
		float crown=smoothstep(16.,108.,p.y);
		float radius=9.+26.*crown;
		float d=dot(axis,p)+cheek_plane.w+16.*crown*crown;
		float blend=clamp(.5+.5*d/radius,0.,1.);
		float push=radius*blend*blend+max(d-radius,0.);
		// 长垂耳夹在两颊间时仍保留厚度。压缩量在接触点与原曲线相切。
		if(round_bibi && d>0.){
			float ratio=radius/(radius+2.*d);
			push=d+.25*radius*ratio;
			blend=1.-.5*ratio*ratio;
		}
		p-=axis*(push/max(dot(axis,axis),.001));
		n=normalize(mix(n,normalize(axis),blend));
	}
}
