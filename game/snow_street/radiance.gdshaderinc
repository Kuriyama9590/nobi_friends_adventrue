// RGB 存储漫反射辐照度的平方根，A 为天光可见度。纹理轴为 X、Z、高度。
uniform sampler3D radiance_grid : filter_linear, repeat_disable;
uniform bool house_grid = false;
vec4 probe(vec3 point){
    vec3 uv = house_grid ? (point.xzy+vec3(2.,2.,.22))/vec3(24.64,19.36,8.8)
                         : (point.xzy+vec3(110.,110.,.55))/vec3(220.,220.,17.6);
    vec4 g=textureLod(radiance_grid,clamp(uv,.001,.999),0.);
    return vec4(g.rgb*g.rgb,g.a);
}
// 粗糙表面按反射方向分段采样邻近灯色；越远的光带越宽、越淡。
vec3 reflected_light(vec3 p, vec3 r){
    float scale=house_grid?.57:1.;
    vec3 a=probe(p+r*(1.15*scale)).rgb;
    vec3 b=probe(p+r*(2.55*scale)).rgb;
    vec3 c=probe(p+r*(4.35*scale)).rgb;
    return a*.56+b*.44+c*.32;
}
