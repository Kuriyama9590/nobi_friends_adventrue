shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
uniform sampler2D depth_map: hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D scene: hint_screen_texture, filter_linear_mipmap, repeat_disable;
void vertex(){
    POSITION=vec4(VERTEX.xy,1.,1.);
}
float view_z(vec2 uv,mat4 inv){
    vec4 v=inv*vec4(uv*2.-1.,textureLod(depth_map,uv,0.).r,1.);
    return -v.z/v.w;
}
// 只扩散高亮区域，保留木纹与边缘线。按屏幕分辨率选择采样尺度。
uniform float halo_strength=0.0;
uniform int floor_id=0;

// 只对湿路、抛光地板与水面追踪当前屏幕可见的物体。屏幕边缘渐隐到体积反光。
vec3 floor_reflection(vec3 src,vec3 origin,mat4 clip,mat4 inv,vec2 screen,vec3 eye){
    float y=origin.y;
    vec2 p=origin.xz;
    float wet=0.;
    bool water=false;
    if(floor_id==0 || floor_id==3){
        if(abs(y)<.006 && abs(p.y-26.8)<2.05)wet=.39;
        if(abs(y-.023)<.005)wet=.095;
        if(abs(y-.008)<.004 && abs(p.x+49.)<15. && abs(p.y+47.)<4.)wet=.32;
        water=(abs(y-.506)<.019 && length((p-vec2(17.45,-5.07))/vec2(2.83,2.08))<1.) ||
              (p.x>76. && p.x<91. && y< -2.7);
    }else if(floor_id>=6){
        // 店铺使用离线光场，原来的地面强反射会把柜下商品映到脚边。
        return src;
    }else if(floor_id>=4){
        if(abs(mod(y,5.)-.06)<.007)wet=.23;
    }else{
        if(abs(y-.45)<.006 || abs(y-4.05)<.006)wet=.16;
        water=abs(y-4.762)<.019 && all(lessThan(abs(p-vec2(18.,2.44)),vec2(1.452,.848)));
    }
    if(water)wet=.68;
    if(wet==.0)return src;
    vec3 incident=origin-eye;
    float distance_m=length(incident);
    if(distance_m>38.)return src;
    vec3 dir=normalize(incident);
    if(dir.y>=-.015)return src;
    float ripple=sin(58.*p.y+sin(21.*p.x))*cos(16.*p.x+3.*p.y);
    float wave=water?.043*sin(TIME*1.6+18.*p.y+3.*p.x):0.;
    vec3 n=normalize(vec3(.006*ripple+wave,1.,.012*ripple-wave));
    vec3 ray=reflect(dir,n);
    float weight=wet*(.21+.79*pow(1.+dir.y,2.))*(1.-smoothstep(24.,38.,distance_m));
    float travel=.07;
    for(int i=0;i<15;i++){
        float step_len=.11+travel*.29;
        travel+=step_len;
        vec4 test=clip*vec4(origin+ray*travel,1.);
        if(test.w<.1)break;
        vec2 uv=.5+.5*test.xy/test.w;
        vec2 margin=min(uv,1.-uv);
        float edge=min(margin.x,margin.y);
        if(edge<.0)break;
        float gap=test.w-view_z(uv,inv);
        if(gap>=0.){
            if(gap<.16+step_len*1.12 && length(uv-screen)>.003){
                float fade=smoothstep(.0,.065,edge)*(1.-smoothstep(8.,19.,travel));
                vec3 light=textureLod(scene,uv,(water?.45:1.36)+min(2.,travel*.17)).rgb;
                return mix(src,light,weight*fade);
            }
            break;
        }
    }
    return src;
}
vec3 soft_light(vec2 uv,float lod,float threshold){
    vec3 v=textureLod(scene,uv,lod).rgb;
    return v*smoothstep(threshold,threshold+.38,max(v.r,max(v.g,v.b)));
}
void fragment(){
    vec2 uv=SCREEN_UV;
    float d=view_z(uv,INV_PROJECTION_MATRIX);
    vec3 c=textureLod(scene,uv,0.).rgb;
    if(d<110.){
        // 成对取样抵消斜面的线性深度变化。近景只看数厘米内的遮挡，
        // 耳朵、花瓣与身后的街面之间的深度断层不参与接触阴影。
        vec2 v=vec2(.81,.59);
        float ao=0.;
        float footprint=(PROJECTION_MATRIX[3][3]>.5?1.:d)*2./(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
        float reach=clamp(.118/max(footprint,.00001),2.,13.);
        for(int i=0;i<8;i++){
            float r=1.+float(i)*(reach-1.)/7.;
            vec2 offset=v*r/VIEWPORT_SIZE;
            float a=d-view_z(uv+offset,INV_PROJECTION_MATRIX);
            float b=d-view_z(uv-offset,INV_PROJECTION_MATRIX);
            float scale=max(.0025,footprint*r);
            float gap=max(abs(a),abs(b));
            float valid=1.-smoothstep(.009+scale*1.3,.026+scale*3.2,gap);
            ao+=smoothstep(.11,1.42,(a+b)/scale)*valid;
            v=mat2(vec2(-.737,.676),vec2(-.676,-.737))*v;
        }
        vec3 contact=vec3(.043,.047,.049)*ao*(1.-smoothstep(11.,37.,d));
        c*=1.-min(vec3(.31),contact);
    }
    if(d<38.){
        vec4 pos=INV_PROJECTION_MATRIX*vec4(uv*2.-1.,textureLod(depth_map,uv,0.).r,1.);
        vec3 point=(INV_VIEW_MATRIX*vec4(pos.xyz/pos.w,1.)).xyz;
        c=floor_reflection(c,point,PROJECTION_MATRIX*VIEW_MATRIX,INV_PROJECTION_MATRIX,uv,CAMERA_POSITION_WORLD);
    }
    if(halo_strength>.001){
        float level=clamp(log2(VIEWPORT_SIZE.y/800.),-1.,1.5);
        vec3 aura=soft_light(uv,level+2.36,.61)*.15;
        for(int i=0;i<4;i++){
            vec2 dir=vec2(i<2?1.:-1.,i%2==0?1.:-1.);
            aura+=soft_light(uv+dir*.007*VIEWPORT_SIZE.y/VIEWPORT_SIZE,level+3.92,.39)*.054;
        }
        aura+=soft_light(uv,level+5.35,.235)*.14;
        c+=aura*halo_strength*max(vec3(.0),1.-c);
    }
    ALBEDO=c*(1.04-.38*dot(uv-.5,uv-.5));
}
