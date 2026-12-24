shader_type spatial;
render_mode unshaded, fog_disabled;
// 顶板只有朝下的一面。剖视、楼梯和俯视镜头都能穿过它，不遮住人。
uniform float dusk=0.;
varying vec2 plan;
void vertex(){
    plan=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment(){
    vec2 p=plan;
    vec2 span=abs(mod(p+vec2(.0,.48),vec2(3.36,3.51))-vec2(1.68,1.755));
    float beam=min(span.x,span.y);
    float coffer=smoothstep(.046,.085,beam);
    float shade=smoothstep(.055,.405,beam);
    vec2 light=p-vec2(7.62,8.15);
    vec2 tree=p-vec2(10.38,1.79);
    float warmth=exp(-.089*dot(light,light))+exp(-.163*dot(tree,tree));
    vec3 plaster=mix(vec3(.818,.737,.683),vec3(.767,.641,.551),dusk);
    vec3 c=mix(vec3(.382,.273,.222),plaster*(.85+.15*shade),coffer);
    c*=.815+.185*smoothstep(.02,1.46,min(p.y,min(p.x,20.-p.x)));
    c+=vec3(.161,.118,.078)*warmth;
    ALBEDO=pow(c,vec3(2.2));
}
