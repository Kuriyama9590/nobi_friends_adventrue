shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://snow_street/radiance.gdshaderinc"
uniform float seconds;
uniform vec4 wakes[5];
float waves(vec2 p){
    float w=0.;
    for (int i=0;i<5;i++){
        vec4 a=wakes[i];
        if(a.z>0.){
            float r=distance(p,a.xy);
            w+=a.z*sin(r*27.-a.w*9.)*(1.-smoothstep(.22,1.23,r));
        }
    }
    return w;
}
varying vec3 world;
uniform float night;
void vertex(){
    VERTEX.y+=.036*waves((MODEL_MATRIX*vec4(VERTEX,1.)).xz)+.015*sin(13.*VERTEX.x+seconds*1.7)*cos(11.*VERTEX.z-seconds);
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    // 室内木桶的四面内壁直接截住水面。只有室外石池使用椭圆岸线。
    if(!house_grid && length((UV-.5)*2.)>1.)discard;
    vec2 p=world.xz-(house_grid?vec2(18.,2.44):vec2(17.45,-5.07));
    float r=length(p-(house_grid?vec2(-.97,-.494):vec2(1.77,-.96)));
    float ripples=sin(r*27.-seconds*5.)/(1.+3.*r);
    float stroke=waves(world.xz);
    ripples+=stroke;
    float caustic=sin(9.*p.x+sin(p.y*6.+seconds))+cos(8.*p.y+sin(4.*p.x+seconds));
    vec3 water=mix(vec3(.10,.46,.46),vec3(.23,.71,.67),.5+.25*caustic);
    water+=vec3(.44,.56,.51)*smoothstep(.18,.91,stroke)+vec3(.29)*pow(1.-abs(caustic)*.5,8.)+.25*ripples;
    vec3 V=normalize(CAMERA_POSITION_WORLD-world);
    vec3 n=normalize(vec3(.048*caustic,1.,.07*sin(p.y*15.+seconds)+ripples*.14));
    vec3 rdir=reflect(-V,n);
    float rim=pow(1.-clamp(dot(V,n),0.,1.),2.5);
    vec3 shine=reflected_light(world,rdir)+vec3(.29,.39,.57)*probe(world+n*.42).a;
    vec3 reflected=mix(water,shine+vec3(.17,.25,.32),.09+.49*rim)+.26*shine;
    ALBEDO=pow(max(reflected,vec3(.0)),vec3(2.2))*mix(1.,.58,night);
}