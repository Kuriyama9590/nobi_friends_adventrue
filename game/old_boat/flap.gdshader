shader_type canvas_item;
render_mode unshaded;

// 与舱门同色的两幅软帘。合上时换景，再沿缝线向两侧展开。
uniform float closure = 0.0;

void fragment() {
	float side = sign(UV.x-0.5);
	float drape = (0.5-UV.y)*0.16+0.12*sin(UV.y*3.14);
	float edge = closure*(1.0-drape*(1.0-closure));
	float u = abs(UV.x-0.5)*2.0+edge-1.0;
	float fold = 0.54 + 0.22*sin(u*24.0+UV.y*1.2)+0.21*cos(u*9.3);
	vec3 cloth = mix(vec3(0.055,0.19,0.21),vec3(0.23,0.54,0.48),fold);
	cloth *= 0.99+0.01*cos(UV.y*880.0);
	if (u<0.02) cloth = vec3(0.19,0.12,0.1);
	if (u>0.034 && u<0.041 && fract(UV.y*37.0+side*0.4)<0.61) cloth = vec3(1.0,0.85,0.57);
	COLOR = vec4(cloth,smoothstep(-0.012,0.0,u));
}
