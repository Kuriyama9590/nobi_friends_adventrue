shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
// 玻璃两面分别可见。人在窗边向外看时尽量减少反光。
#include "res://snow_street/radiance.gdshaderinc"
uniform float night=0.;
varying vec3 world;
varying float face;
void vertex(){
    face=VERTEX.z;
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    if(face<.499)discard;
    vec3 v=normalize(CAMERA_POSITION_WORLD-world);
    float grazing=pow(1.-abs(v.z),2.);
    vec3 reflected=reflect(-v,vec3(0.,0.,1.));
    float sky=smoothstep(-.06,.37,reflected.y);
    float bands=smoothstep(.6,.96,sin(7.*reflected.x+reflected.y*3.));
    float led=exp(-8.*abs(reflected.y+.066+.069*cos(reflected.x*4.)));
    vec3 tint=mix(vec3(.043,.145,.236),vec3(.135,.286,.415),sky);
    ALBEDO=tint+led*vec3(.42,.245,.09)+.094*bands;
    float gradient=smoothstep(.0,3.65,mod(world.y,5.));
    float horizon=exp(-23.*abs(reflected.y+.23+.065*sin(10.*reflected.x)));
    ALBEDO+=gradient*vec3(.021,.056,.077)+horizon*vec3(.041,.116,.151);
    float ridge=reflected.y+.18+.08*sin(reflected.x*6.)+.036*cos(reflected.x*21.);
    float hills=smoothstep(.016,.042,ridge);
    ALBEDO=mix(ALBEDO*.63,ALBEDO,hills)+vec3(.035,.062,.09)*exp(-48.*abs(ridge));
    ALBEDO*=mix(vec3(1.),vec3(.31,.39,.57),night);
    vec3 bokeh=reflected_light(world,reflected);
    ALBEDO+=.64*bokeh*(.4+grazing);
    ALPHA=(.15+.23*grazing+.054*bands+.068*sky+.132*gradient)*(v.z>0.?1.:.162);
}
