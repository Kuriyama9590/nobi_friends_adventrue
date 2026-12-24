shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
#include "res://snow_street/shop_glass.gdshaderinc"
uniform float dusk = 0.0;
varying vec3 scene;
void vertex(){
    scene=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec3 dir=normalize(scene-CAMERA_POSITION_WORLD);
    vec3 street=shop_lane(scene,dir,dusk);
    // 门槛轻微遮光。这里敞开着，没有窗霜或玻璃反光。
    street*=.84+.16*smoothstep(.03,.29,scene.y);
    ALBEDO=pow(street,vec3(2.2));
}
