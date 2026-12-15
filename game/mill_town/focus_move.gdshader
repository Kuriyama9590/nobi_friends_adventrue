shader_type canvas_item;
render_mode unshaded;

// BackBufferCopy 保留当帧推近的街景。由实物所在的中间一带开始对焦到近景。
// 画面边缘略晚一些显现，整段都能看见环境，没有黑帧。
uniform sampler2D outside : hint_screen_texture, repeat_disable, filter_linear;
uniform float blend_in;
uniform vec2 center;
void fragment() {
	vec2 delta=(UV-center)*vec2(1.4,1.);
	float radius=clamp(length(delta),0.,1.);
	float onset=.68*radius;
	float opacity=1.-smoothstep(onset,onset+.32,blend_in);
	float blur=sin(blend_in*3.14159265);
	vec2 s=SCREEN_PIXEL_SIZE*(.8+2.1*radius)*blur;
	vec3 detail=textureLod(outside,SCREEN_UV,0.).rgb;
	vec3 glow=(textureLod(outside,SCREEN_UV+s,0.).rgb
		+textureLod(outside,SCREEN_UV-s,0.).rgb
		+textureLod(outside,SCREEN_UV+vec2(s.x,-s.y),0.).rgb
		+textureLod(outside,SCREEN_UV+vec2(-s.x,s.y),0.).rgb)*.25;
	vec3 paint=mix(detail,glow,blur*.78);
	COLOR=vec4(paint,opacity);
}
