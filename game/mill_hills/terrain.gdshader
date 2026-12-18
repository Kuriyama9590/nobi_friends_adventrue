shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D zones : filter_nearest, repeat_disable;
uniform vec2 extent;
varying vec2 at;
float grain(vec2 p) {
	return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5);
}
void vertex() { at=VERTEX.xz; }
void fragment() {
	float k=texture(zones,at/extent).r*255.;
	vec3 c=vec3(.48,.66,.28);
	float seed=grain(floor(at*18.));
	if (k<25.) {
		c+=.025*sin(at.y*2.+at.x*.45)+.06*sin(at.y*.57+sin(at.x*.79))+.05*seed;
	} else if (k<75.) {
		vec2 p=at*vec2(1.19,2.2);
		p.x+=.5*mod(floor(p.y),2.);
		vec2 edge=abs(fract(p)-.5);
		c=vec3(.81,.66,.46)+.09*grain(floor(p))-.1*smoothstep(.43,.5,max(edge.x,edge.y));
	} else if(k<125.) {
		c=vec3(.73,.72,.49);
	} else if(k<175.) {
		float wave=sin(at.y*16.+sin(at.x*2.3+TIME*1.1)+TIME*1.45);
		c=vec3(.13,.57,.62)+.035*wave+.085*smoothstep(.95,1.,wave)*sin(at.x*4.+TIME);
	} else {
		float plank=at.x>170. || (at.x>53.&&at.x<82.&&at.y<132.) ? at.x : at.y;
		c=vec3(.67,.41,.23)+.06*grain(vec2(floor(plank*3.),.2))-.14*step(.95,fract(plank*3.));
	}
	ALBEDO=pow(max(c+seed*.035,vec3(0.)),vec3(2.2));
	ROUGHNESS=.93;
}