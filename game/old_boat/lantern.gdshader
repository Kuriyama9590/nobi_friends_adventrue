shader_type canvas_item;
render_mode unshaded;

uniform vec2 source = vec2(640.0,400.0);
uniform float darkness = 0.0;
uniform float reach = 350.0;
uniform bool lit = false;

void fragment() {
	vec2 at = UV * vec2(1280.0,800.0);
	float d = distance(at, source);
	float halo = lit ? 1.0 - smoothstep(0.0,reach,d) : 0.0;
	float pool = lit ? 1.0 - smoothstep(0.0,reach*0.57,
		length((at-source-vec2(0.0,72.0))*vec2(0.94,1.7))) : 0.0;
	float light = clamp(halo + pool*0.22,0.0,1.0);
	float shade = darkness * (1.0-light);
	float warm = 0.14*light + (lit ? 0.17 * exp(-d/57.0) : 0.0);
	vec3 mix_color = mix(vec3(0.045,0.074,0.20), vec3(1.0,0.72,0.23),warm/max(shade+warm,0.001));
	COLOR = vec4(mix_color, shade+warm);
}
