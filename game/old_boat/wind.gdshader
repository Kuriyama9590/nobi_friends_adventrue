shader_type canvas_item;

uniform float height = 220.0;
uniform float phase;
// 风从西北吹过。树干先弯，枝端滞后，叶梢在短阵风中反光。
void vertex() {
	// 柳冠和灌木的原点在叶团中心，整棵松树与芦苇则在根部。
	float local_top = (UV.x > 1.5 && UV.y > 0.5) ? (height > 100.0 ? 0.76 : 0.35) : 0.0;
	float tip = clamp(local_top-VERTEX.y/height,0.0,1.0);
	float gust = sin(TIME*1.2-0.5*phase-tip*0.53);
	float flick = sin(TIME*3.9-phase-0.047*VERTEX.x+0.028*VERTEX.y);
	float twig = sin(TIME*2.4-0.65*phase+0.031*VERTEX.y+0.012*VERTEX.x);
	float bend = tip*tip*(2.1+6.2*gust)+tip*(1.9*twig+0.95*flick);
	VERTEX.x += bend;
	VERTEX.y += tip*(0.97*twig+0.58*flick)+0.15*bend;
	COLOR.rgb *= 1.0+tip*(0.044*gust+0.029*flick);
	// 一小丛松针就有十余层笔触，逐层按同一透明度混合会再次盖住人物。
	if (UV.x > 1.5) {
		COLOR.a = COLOR.a*COLOR.a*COLOR.a;
	}
}
