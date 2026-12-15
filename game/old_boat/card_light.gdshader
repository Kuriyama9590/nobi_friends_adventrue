shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// 六个角色在透明视口内按实际骨架采样。只给纸面染色和描光，保留原造型和表情。
uniform vec2 flame;
uniform float glow = 1.0;

void fragment() {
	vec4 ink = texture(TEXTURE,UV);
	vec2 pos = UV / TEXTURE_PIXEL_SIZE;
	float warmth = 1.0 - smoothstep(12.0,340.0,length(pos-flame));
	float paper = fract(sin(dot(floor(pos*0.52),vec2(12.98,78.21)))*3729.12);
	vec3 tint = mix(vec3(1.0,0.91,0.84),vec3(1.07,0.94,0.73),warmth);
	ink.rgb = ink.rgb*tint+ink.a*(vec3(0.078,0.035,0.028)+0.045*(paper-0.5));
	float rim = 1.0 - texture(TEXTURE,UV-vec2(3.0,6.0)*TEXTURE_PIXEL_SIZE).a;
	vec3 gold = vec3(1.0,0.77,0.29);
	float halo = exp(-length(pos-flame)*0.021)*glow;
	ink.rgb += gold*ink.a*(0.44*rim+0.32*halo);
	ink.rgb += gold*(1.0-ink.a)*halo;
	ink.a += (1.0-ink.a)*halo*0.53;
	COLOR = ink;
}
