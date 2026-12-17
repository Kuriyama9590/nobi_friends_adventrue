shader_type spatial;
render_mode cull_disabled, specular_disabled, depth_prepass_alpha;

// 在原画上保留脸部笔触。头部与躯干分开取柔和的法线，球心跟随头骨移动。
uniform sampler2D drawing : source_color, filter_linear, repeat_disable;
uniform vec2 head;
uniform vec2 belly;
uniform bool fruit;
varying float softness;
uniform vec3 sunlight;

varying vec3 light_sample;
void vertex(){
	vec3 right=MODEL_MATRIX[0].xyz;
	// 取角色朝阳的圆弧表面接收场景阴影。竖直投影面只负责向地面投影。
	vec3 anchor=MODEL_MATRIX[3].xyz;
	vec3 body_point=anchor+vec3(0.,VERTEX.y,0.);
	vec3 tangent=vec3(sunlight.z,0.,-sunlight.x);
	light_sample=body_point+tangent*(VERTEX.x*dot(right,tangent))+sunlight*.12;
}

void fragment(){
	vec4 art=texture(drawing,UV);
	if (art.a < .012) discard;
	LIGHT_VERTEX=(VIEW_MATRIX*vec4(light_sample,1.)).xyz;
	vec2 px=UV*vec2(textureSize(drawing,0));
	vec2 face=(px-head)/(fruit?vec2(80.,89.):vec2(103.,94.));
	vec2 body=(px-belly)/vec2(80.,67.);
	float join=fruit?0.:smoothstep(.33,.52,face.y);
	vec2 arc=mix(face,body,join);
	arc.y=-arc.y;
	NORMAL=normalize(vec3(arc*.85,1.-.22*min(dot(arc,arc),1.)));
	float lower=smoothstep(.44,.91,UV.y);
	float contour=smoothstep(.57,1.,length(arc));
	float fur=smoothstep(.025,.47,max(art.r,max(art.g,art.b)));
	float under_chin=fruit?0.:smoothstep(.27,.54,face.y)*(1.-smoothstep(.54,.75,face.y));
	vec3 paint=art.rgb/max(art.a,.18);
	// 靠地的白绒毛带一点石板反色，收住最暗的勾线。
	paint=mix(vec3(.045,.022,.024),paint,.87+.13*fur);
	paint*=mix(vec3(1.),vec3(1.,.936,.872),lower);
	softness=.98-.12*contour-.125*under_chin-.08*lower;
	float cheek=fur*(1.-.37*lower);
	ALBEDO=paint*softness;
	EMISSION=paint*(.14+.067*cheek)+vec3(.008,.004,.003)*(1.-fur);
	ALPHA=art.a;
}

void light(){
	// 角色用场景的太阳和遮挡。给脸部补柔光，转到背光时也留住表情。
	float lit=smoothstep(-.66,1.,dot(NORMAL,LIGHT));
	DIFFUSE_LIGHT+=LIGHT_COLOR*ATTENUATION*(.015+.31*lit)*softness/PI;
}
