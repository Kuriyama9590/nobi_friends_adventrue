shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
varying vec3 local_p;
varying vec3 in_tub;
varying flat vec3 seed;

void vertex(){
	local_p=VERTEX;
	in_tub=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	seed=INSTANCE_CUSTOM.rgb;
}
void fragment(){
	vec3 n=normalize(NORMAL);
	if(dot(n,VIEW)<0.)n=-n;
	vec3 p=local_p;
	vec3 shell=mix(vec3(.183,.036,.009),vec3(.468,.115,.016),seed.x);
	float meridian=atan(p.x,p.z);
	float traces=.048*cos(meridian*47.+seed.x*12.+p.y*.77)+.039*sin(meridian*31.+p.y);
	shell*=1.+traces*(1.-smoothstep(.025,.23,length(fwidth(p))));
	float foot=1.-smoothstep(-.667,-.609,p.y+.032*sin(meridian*5.));
	shell=mix(shell,vec3(.786,.39,.121)*(.809+seed.y*.191),foot);
	float seam=abs(p.y-.24+.18*p.x*p.x-.32*p.x)-(.029+.023*seed.z);
	float cut=(1.-smoothstep(.0,.054,seam))*(1.-smoothstep(.39,.73,abs(p.x)))*smoothstep(.39,.77,p.z);
	shell=mix(shell,vec3(.97,.536,.134),cut);
	vec3 light=normalize(vec3(-.65,.75,.65));
	float gleam=max(0.,dot(n,normalize(light+VIEW)));
	float lustre=pow(gleam,26.)*.316+pow(gleam,6.)*.105;
	float facing=clamp(dot(n,light)*.573+.624,.19,1.);
	vec3 c=shell*facing+vec3(1.,.754,.437)*lustre;
	c+=shell*max(.0,-n.y)*vec3(.317,.211,.128);
	// 桶口一圈有天光，桶内较暗，避免远端的栗子像贴在桶底。
	float lip=smoothstep(-47.06,-46.474,in_tub.z);
	ALBEDO=c*(.476+.52*lip);
}
