shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform vec3 feet[5];
varying vec3 tone;

void vertex() {
	vec2 root = MODEL_MATRIX[3].xz;
	vec2 pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xz;
	float h = max(0.,VERTEX.y);
	// 实例的 alpha 区分石头和草，顶点的 alpha 留给不随花瓣变色的茎与花心。
	tone = mix(COLOR.rgb,COLOR.rgb*INSTANCE_CUSTOM.rgb,COLOR.a);
	if (INSTANCE_CUSTOM.a>.5) {
		float breeze = sin(dot(root,vec2(1.04,.43))-TIME*2.6)*.093+sin(root.y*1.7-TIME*3.8)*.031;
		vec2 force = vec2(breeze,breeze*.49);
		float sink = 0.;
		for (int i=0;i<5;i++) {
			vec2 away = root-feet[i].xz;
			float press = 1.-smoothstep(.06,.72,length(away));
			force += away*press*1.42;
			sink = max(sink,press);
		}
		VERTEX.xz += (vec3(force.x,0.,force.y)*mat3(MODEL_MATRIX)).xz*h*h;
		VERTEX.y *= 1.-.55*sink;
		tone *= .63+.52*smoothstep(0.,.44,h);
	} else {
		tone *= .99+.067*sin(pos.x*31.+pos.y*23.);
	}
}

void fragment() {
	ALBEDO = pow(max(tone,vec3(.01)),vec3(2.2));
	ROUGHNESS = 1.;
}
