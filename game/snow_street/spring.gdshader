shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://snow_street/radiance.gdshaderinc"
uniform float seconds=0.;
uniform vec4 wakes[5];
uniform float night=0.;
varying vec3 world;

// 角色戏水尾波：xy 为世界 xz，z 为幅度，w 为相位。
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

vec2 feed_point(){
    return house_grid ? vec2(17.03,1.946) : vec2(19.22,-6.03);
}

vec2 pool_center(){
    return house_grid ? vec2(18.,2.44) : vec2(17.45,-5.07);
}

// 片元斜率用的细波高度；顶点起伏在 vertex 里另行软限幅，保证屏幕反射深度稳定。
float wave_field(vec2 xz){
    float t=seconds;
    float h=.0046*sin(dot(xz,vec2(5.1,2.7))+t*1.15)
           +.0036*sin(dot(xz,vec2(-3.4,6.3))-t*.95)
           +.0022*sin(dot(xz,vec2(9.2,-7.4))+t*1.5);
    vec2 q=xz-feed_point();
    float d=length(q);
    vec2 down=normalize(pool_center()-feed_point());
    float spread=.8+.2*dot(q/max(d,.001),down);
    h+=.0062*sin(d*31.-t*5.2)*exp(-d*2.1)*spread;
    h+=.017*waves(xz);
    return h;
}

// 灯焰在水面的柔晕加碎金高光，随距离平方衰减。
vec3 warm_glint(vec3 wp,vec3 n,vec3 v,vec3 lp,float gain){
    vec3 l=lp-wp;
    float d2=dot(l,l);
    vec3 hv=normalize(normalize(l)+v);
    float nh=max(dot(n,hv),0.);
    float lobe=pow(nh,110.)*.72+pow(nh,18.)*.16;
    return vec3(1.,.58,.22)*lobe*(gain/(1.+.2*d2));
}

void vertex(){
    vec3 w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    float disp=wave_field(w.xz);
    // 控制在 ±1.4cm，低于后处理水面的 ±1.9cm 深度容差，避免反射随尾波脱落。
    VERTEX.y+=.014*disp/(.014+abs(disp));
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment(){
    // 室内木桶的四面内壁直接截住水面。只有室外石池使用椭圆岸线。
    if(!house_grid && length((UV-.5)*2.)>1.)discard;
    vec2 center=pool_center();
    vec2 p=world.xz-center;
    vec2 fq=p-(house_grid ? vec2(-.97,-.494) : vec2(1.77,-.96));
    float fr=length(fq);

    // 距岸线近似米数：用于浅水渐变、岸边暗缝与湿边亮线。
    vec2 wall_d=vec2(1.452,.848)-abs(p);
    float shore_m=house_grid
        ? max(min(wall_d.x,wall_d.y),0.)
        : max(1.-length((UV-.5)*2.),0.)*2.15;
    float shallow=1.-smoothstep(.03,house_grid ? .72 : 1.05,shore_m);

    // 由高度场差分求法线，再叠一层随距离淡出的细微波纹，避免远处闪烁。
    float eps=.03;
    float h0=wave_field(world.xz);
    float hx=wave_field(world.xz+vec2(eps,0.));
    float hz=wave_field(world.xz+vec2(0.,eps));
    vec2 slope=vec2(h0-hx,h0-hz)/eps;
    float cam_d=distance(CAMERA_POSITION_WORLD,world);
    float fine_fade=1.-smoothstep(8.,20.,cam_d);
    slope+=fine_fade*.022*vec2(sin(p.y*39.+sin(p.x*21.-seconds*1.3)+seconds*2.1),
                               cos(p.x*35.+cos(p.y*19.+seconds*1.1)-seconds*1.8));
    slope/=1.+.9*length(slope);
    vec3 n=normalize(vec3(slope.x,1.,slope.y));
    vec3 v=PROJECTION_MATRIX[3][3]>.5
        ? normalize((INV_VIEW_MATRIX*vec4(0.,0.,1.,0.)).xyz)
        : normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);

    // 浅透水色：近岸温青、池心深翠；室内夜里只微暖偏，不被街夜压暗。
    vec3 deep_col=house_grid ? vec3(.022,.165,.16) : vec3(.013,.115,.145);
    vec3 shal_col=house_grid ? vec3(.095,.31,.285) : vec3(.08,.29,.275);
    vec3 body=mix(deep_col,shal_col,shallow*.85);
    vec3 night_tint=house_grid ? vec3(1.02,.98,.9) : vec3(.42,.52,.72);
    body*=mix(vec3(1.),night_tint,night);

    // 浅底焦散与池底暗示：室外卵石环、室内原有 .265×.28 米瓷砖缝。
    float c1=sin(p.x*8.3+sin(p.y*5.7+seconds*.7)+seconds*.8)
            +cos(p.y*7.9+cos(p.x*4.9-seconds*.6)-seconds*.7);
    float caustic=pow(clamp(1.-abs(c1)*.42,0.,1.),5.);
    float caustic_light=house_grid ? .85 : mix(.95,.32,night);
    body+=caustic*shallow*caustic_light*vec3(.032,.075,.068);
    if(house_grid){
        float gx=smoothstep(.94,.998,cos((world.x-16.675)*23.7137));
        float gz=smoothstep(.94,.998,cos((world.z-1.74)*22.4399));
        body*=1.-.055*clamp(gx+gz,0.,1.)*(1.-.5*shallow);
    }else{
        float ring_r=length(p/vec2(1.81,1.211));
        float dr=(ring_r-1.)*8.;
        float pebble_ring=exp(-dr*dr)*(.45+.55*cos(atan(p.y/1.211,p.x/1.81+.00001)*12.));
        float grain=.5+.5*sin(p.x*11.3+sin(p.y*8.1))*cos(p.y*10.7+sin(p.x*7.7));
        body=mix(body,body*vec3(.86,.96,.9),clamp(pebble_ring*.5+grain*.22*shallow,0.,1.)*shallow);
    }

    // 天光与体积暖光反射：法线碎化后取样，软压缩防止局部过曝成白片。
    float NoV=clamp(dot(n,v),0.,1.);
    float fres=pow(1.-NoV,3.5);
    float refl_w=clamp(.1+.42*fres+(house_grid ? .04 : .07)*(1.-NoV),0.,.55);
    vec3 rdir=reflect(-v,n);
    float rup=smoothstep(-.05,.75,rdir.y);
    vec4 pr=probe(world+vec3(0.,house_grid ? .2 : .35,0.));
    vec3 sky_col=house_grid ? vec3(.42,.36,.28) : mix(vec3(.26,.41,.62),vec3(.075,.13,.27),night);
    float sky_vis=house_grid ? 1. : pr.a;
    vec3 env=reflected_light(world+vec3(0.,.05,0.),rdir);
    vec3 bounce=env/(1.+env);
    vec3 refl=sky_col*sky_vis*(.35+.65*rup)+bounce*(house_grid ? .85 : .72);
    vec3 col=mix(body,refl,refl_w);
    col+=bounce*(house_grid ? .24 : .14)*(1.-.5*shallow);

    // 注水口：乳白羽流、缓慢外推的气泡团与浅同心亮纹，不糊成白饼。
    float core=exp(-fr*fr/.032);
    float halo=exp(-fr*fr/.14);
    float bub=sin(fr*48.-seconds*6.4+sin(fq.x*23.+seconds*2.))
             *cos(fq.x*34.+sin(fq.y*29.-seconds*2.6));
    float bub_foam=clamp(.35+.4*bub,0.,1.);
    float foam_amt=clamp(core*(.42+.38*bub_foam)+halo*.2*bub_foam,0.,.68);
    vec3 foam_col=house_grid ? vec3(.42,.58,.55) : mix(vec3(.36,.58,.58),vec3(.22,.30,.38),night);
    col=mix(col,foam_col*(house_grid ? 1.05 : mix(1.,.9,night)),foam_amt);
    col+=foam_col*.045*max(sin(fr*31.-seconds*5.2),0.)*exp(-fr*2.2);

    // 暖灯与烛光碎反射放在羽流之后，让泡沫上也跳动暖光。
    if(house_grid){
        float cw=mix(.85,1.25,night);
        col+=cw*(warm_glint(world,n,v,vec3(19.137,5.318,1.749),.95)
                +warm_glint(world,n,v,vec3(19.137,5.318,2.19),.95));
    }else{
        float lw=mix(.8,1.5,night);
        col+=lw*(warm_glint(world,n,v,vec3(14.,1.853,-7.737),.85)
                +warm_glint(world,n,v,vec3(16.15,1.853,-7.737),.85)
                +warm_glint(world,n,v,vec3(18.553,1.853,-7.737),.85)
                +warm_glint(world,n,v,vec3(20.681,1.853,-7.737),.85));
        vec3 sh=normalize(normalize(vec3(-.32,.88,.36))+v);
        float glint=pow(max(dot(n,sh),0.),150.);
        col+=mix(vec3(1.,.94,.82),vec3(.45,.62,1.),night)*glint*.38*sky_vis*(1.-smoothstep(10.,24.,cam_d));
    }

    // 水面边缘层次：贴石暗缝收住水面，外侧一圈窄湿边高光带受光方向变化。
    float contact=1.-smoothstep(0.,.06,shore_m);
    float men=smoothstep(.012,.04,shore_m)*(1.-smoothstep(.04,.115,shore_m));
    vec2 pdir=p/max(length(p),.001);
    float side=.65+.35*dot(pdir,normalize(house_grid ? vec2(1.,-.3) : vec2(-.2,-1.)));
    vec3 men_col=house_grid ? vec3(.26,.36,.33) : mix(vec3(.16,.28,.30),vec3(.38,.31,.22),night);
    col*=1.-.24*contact;
    col+=men_col*men*(.35+.65*side)*(.85+.15*sin(h0*60.));

    ALBEDO=max(col,vec3(0.));
}
