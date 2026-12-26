shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
uniform sampler2D depth_map: hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D scene: hint_screen_texture, filter_linear_mipmap, repeat_disable;
#include "res://snow_street/winter_grain.gdshaderinc"
uniform float winter_time=-1.;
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
    bool river=false;
    if(floor_id==0 || floor_id==3){
        if(abs(y)<.006 && abs(p.y-26.8)<2.05)wet=.39;
        if(abs(y-.023)<.005)wet=.095;
        if(abs(y-.008)<.004 && abs(p.x+49.)<15. && abs(p.y+47.)<4.)wet=.32;
        river=p.x>70. && p.x<98. && abs(y+2.81)<.014;
        water=(abs(y-.506)<.019 && length((p-vec2(17.45,-5.07))/vec2(2.83,2.08))<1.) ||
              river;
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
    float t=winter_time<0.?TIME:winter_time;
    float wave=water?.043*sin(t*1.6+18.*p.y+3.*p.x):0.;
    vec3 n=normalize(vec3(.006*ripple+wave,1.,.012*ripple-wave));
    if(river)n=river_normal(p,t);
    vec3 ray=reflect(dir,n);
    float weight=wet*(.21+.79*pow(1.+dir.y,2.))*(1.-smoothstep(24.,38.,distance_m));
    if(river)weight=(.47+.47*pow(1.+dir.y,3.))*(1.-smoothstep(26.,38.,distance_m));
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
                // 河面远处的大步长容易错过桥墩和窄窗。在最后一次跨越处细分。
                if(river){
                    float lo=travel-step_len,hi=travel;
                    for(int j=0;j<4;j++){
                        float mid=(lo+hi)*.5;
                        vec4 p2=clip*vec4(origin+ray*mid,1.);
                        vec2 sample_uv=.5+.5*p2.xy/p2.w;
                        if(p2.w>=view_z(sample_uv,inv)){
                            uv=sample_uv;
                            hi=mid;
                        }else lo=mid;
                    }
                }
                float fade=smoothstep(.0,.065,edge)*(1.-(river?smoothstep(12.,25.,travel):smoothstep(8.,19.,travel)));
                float blur=river?.68+min(1.03,travel*.048):(water?.45:1.36)+min(2.,travel*.17);
                vec3 light=textureLod(scene,uv,blur).rgb;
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
        // 成对取样抵消斜面的线性深度变化。近景收紧搜索半径与断层阈值，
        // 避免细栏杆、灯杆、相邻队友和球台台沿出现大面积灰黑硬界（SNOW-001）。
        vec2 v=vec2(.81,.59);
        float ao=0.;
        float footprint=(PROJECTION_MATRIX[3][3]>.5?1.:d)*2./(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
        float span=winter_time<0.?.112:.126;
        float reach=clamp(span/max(footprint,.0001),2.,winter_time<0.?10.:12.);
        for(int i=0;i<8;i++){
            float u=float(i)/7.;
            float r=1.+(winter_time<0.?u:u*u)*(reach-1.);
            vec2 offset=v*r/VIEWPORT_SIZE;
            float a=d-view_z(uv+offset,INV_PROJECTION_MATRIX);
            float b=d-view_z(uv-offset,INV_PROJECTION_MATRIX);
            float scale=max(.0025,footprint*r);
            float gap=max(abs(a),abs(b));
            float valid=1.-smoothstep(.007+scale*.85,.018+scale*1.9,gap);
            ao+=smoothstep(.14,1.45,(a+b)/scale)*valid;
            v=mat2(vec2(-.737,.676),vec2(-.676,-.737))*v;
        }
        vec3 hue=winter_time<0.?vec3(.040,.043,.046):vec3(.048,.050,.056);
        float near_fade=smoothstep(.65,2.2,d);
        vec3 contact=hue*ao*near_fade*(1.-smoothstep(11.,37.,d));
        c*=1.-min(vec3(.18),contact);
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
    c*=1.02-.22*dot(uv-.5,uv-.5);
    if(winter_time>=0.){
        // 保住毛色、雪顶和灯芯的层次。按最亮通道压高光，同一像素的三个通道一起缩放。
        float peak=max(c.r,max(c.g,c.b));
        float hi=max(0.,peak-.76);
        c*=1.-(hi-hi/(1.+3.32*hi))/max(.001,peak);
        float value=dot(c,vec3(.2126,.7152,.0722));
        c*=mix(vec3(.934,.948,.982),vec3(1.048,1.028,1.006),smoothstep(.032,.502,value));
        // 把受光面略微提清，亮窗边和深度断层避免锐化白边。
        vec3 soft=textureLod(scene,uv,2.53).rgb;
        c+=clamp(c-soft,vec3(-.094),vec3(.084))*.106*smoothstep(.041,.45,value);
    }
    ALBEDO=max(vec3(0.),c);
}
