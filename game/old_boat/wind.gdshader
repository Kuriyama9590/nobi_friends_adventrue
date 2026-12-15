shader_type canvas_item;

uniform float height = 220.0;
uniform float phase;
// 保持树根原位，阵风只推动枝梢。
void vertex() {
	float tip = clamp(-VERTEX.y/height,0.0,1.0);
	float wind = sin(TIME*1.2+phase)+0.34*sin(TIME*2.8+VERTEX.y*0.042+phase);
	VERTEX.x += tip*tip*5.3*wind;
}
