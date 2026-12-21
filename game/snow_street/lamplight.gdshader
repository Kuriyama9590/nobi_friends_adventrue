shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float night;
uniform float seconds;
varying vec3 radiance;
void vertex(){
    vec3 pos=MODEL_MATRIX[3].xyz;
    float width=INSTANCE_CUSTOM.a;
    float d=length(CAMERA_POSITION_WORLD-pos);
    float intensity=(1.-smoothstep(23.,45.,d))*smoothstep(.52,2.25,d);
    vec4 origin=VIEW_MATRIX*vec4(pos,1.);
    origin.xy+=VERTEX.xy*min(3.4,width*5.5+.27);
    origin.z+=width*.48;
    POSITION=PROJECTION_MATRIX*origin;
    float flicker=width<.135?.89+.11*sin(seconds*2.15+float(INSTANCE_ID)*32.5):1.;
    // 北口枝条每隔十几厘米就有一枚串灯，避免相邻辉光累积成白块。
    if(width<.11 && pos.z< -48. && abs(abs(pos.x+49.)-11.16)<2.68)intensity*=.238;
    else if(width<.155)intensity*=.61;
    radiance=pow(INSTANCE_CUSTOM.rgb,vec3(1.76))*intensity*flicker*mix(.205,.396,night);
}
void fragment(){
    float r=length(UV-.5)*2.;
    ALBEDO=radiance;
    ALPHA=exp(-4.47*r)*(1.-smoothstep(.59,1.,r));
}
