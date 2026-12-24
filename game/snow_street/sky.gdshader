shader_type sky;
uniform sampler2D panorama : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;

float sky_hash(vec2 p){
    vec3 p3=fract(p.xyx*.1031);
    p3+=dot(p3,p3.yzx+33.33);
    return fract((p3.x+p3.y)*p3.z);
}
float sky_noise(vec2 p){
    vec2 i=floor(p);
    vec2 f=fract(p);
    vec2 u=f*f*(3.-2.*f);
    return mix(mix(sky_hash(i),sky_hash(i+vec2(1.,0.)),u.x),mix(sky_hash(i+vec2(0.,1.)),sky_hash(i+vec2(1.,1.)),u.x),u.y);
}
float sky_fbm4(vec2 p){
    float s=0.,a=.5,norm=0.;
    mat2 r=mat2(vec2(.8,.6),vec2(-.6,.8));
    for(int i=0;i<4;i++){
        s+=a*sky_noise(p);
        norm+=a;
        p=r*p*2.03+vec2(7.1,3.7);
        a*=.5;
    }
    return s/max(norm,.001);
}
float sky_fbm3(vec2 p){
    float s=0.,a=.5,norm=0.;
    mat2 r=mat2(vec2(.8,.6),vec2(-.6,.8));
    for(int i=0;i<3;i++){
        s+=a*sky_noise(p);
        norm+=a;
        p=r*p*2.03+vec2(5.2,1.3);
        a*=.5;
    }
    return s/max(norm,.001);
}
vec2 sky_rot(vec2 p,float a){
    float c=cos(a),s=sin(a);
    return vec2(c*p.x+s*p.y,-s*p.x+c*p.y);
}
vec3 sky_lin(vec3 c){
    return pow(max(c,vec3(0.)),vec3(2.2));
}
void sky(){
    vec3 dir=normalize(EYEDIR);
    float n=clamp(night,0.,1.);
    float a=atan(dir.x,-dir.z);
    vec2 coord=vec2(.125+a*.159154943,clamp(.5-asin(clamp(dir.y,-1.,1.))*.63662,.002,.998));
    vec3 base_s=textureLod(panorama,coord,0.).rgb;
    vec3 near_s=textureLod(panorama,coord,2.).rgb;
    vec3 soft_s=textureLod(panorama,coord,3.).rgb;
    vec3 base=sky_lin(base_s);
    vec3 near=sky_lin(near_s);
    vec3 soft=sky_lin(soft_s);
    float lum_s=dot(base_s,vec3(.299,.587,.114));
    float blum_s=dot(near_s,vec3(.299,.587,.114));

    // 原画暖色晚霞方位，作为晴日晨光和晨昏暖散射的方向来源。
    vec2 sun_xz=normalize(vec2(-.888,.459));
    vec2 horiz=vec2(dir.x,dir.z)/max(length(vec2(dir.x,dir.z)),.00001);
    float sun_align=dot(horiz,sun_xz);
    float sun_side=clamp(sun_align*.5+.5,0.,1.);
    float warm_glow=pow(max(sun_align,0.),4.);
    float y=max(dir.y,0.);

    // 线性空间三套天光色板，晨昏过渡走桃金与玫瑰紫，避免日夜直线插值发灰。
    vec3 day_low=mix(vec3(.32,.42,.58),vec3(.50,.41,.34),sun_side*.55);
    vec3 day_col=mix(day_low,vec3(.13,.24,.45),smoothstep(.05,.30,y));
    day_col=mix(day_col,vec3(.05,.115,.28),smoothstep(.28,.78,y));

    vec3 dusk_hor=mix(vec3(.40,.23,.31),vec3(.68,.32,.18),warm_glow);
    vec3 dusk_rose=mix(vec3(.48,.22,.29),vec3(.60,.27,.26),warm_glow*.6);
    vec3 dusk_col=mix(dusk_hor,dusk_rose,smoothstep(.03,.15,y));
    dusk_col=mix(dusk_col,vec3(.22,.14,.29),smoothstep(.13,.32,y));
    dusk_col=mix(dusk_col,vec3(.085,.08,.21),smoothstep(.32,.75,y));

    vec3 night_hor=mix(vec3(.065,.10,.19),vec3(.18,.105,.13),warm_glow*.6);
    vec3 night_col=mix(night_hor,vec3(.024,.044,.105),smoothstep(.02,.24,y));
    night_col=mix(night_col,vec3(.013,.022,.056),smoothstep(.22,.75,y));

    float s1=smoothstep(.02,.52,n);
    float s2=smoothstep(.46,.98,n);
    vec3 pal=mix(mix(day_col,dusk_col,s1),night_col,s2);
    float sky_region=1.-smoothstep(.426,.444,coord.y);
    float pal_mix=.72+.12*smoothstep(.10,.50,y);
    vec3 sky_col=mix(base,pal,pal_mix)+(near-soft)*.45;

    // 月亮用平滑角距保留原画月盘与月晕，白天变淡不挖硬边；星点在白天融回邻近天色，入夜恢复。
    vec3 moon_dir=normalize(vec3(.2081,.3538,-.9119));
    float mdot=dot(dir,moon_dir);
    float moon_soft=exp(-max(1.-mdot,0.)*900.);
    float moon_preserve=exp(-max(1.-mdot,0.)*1800.)*(.009+.947*smoothstep(.18,.816,n));
    float star=smoothstep(.045,.15,lum_s-blum_s)*(1.-smoothstep(.80,.95,lum_s))*(1.-smoothstep(.40,.44,coord.y))*(1.-moon_soft);
    float day_fade=1.-smoothstep(0.,.28,n);
    sky_col=mix(sky_col,near,star*day_fade*.85);
    sky_col+=base*(star*smoothstep(.25,.9,n)*.22);

    // 两层薄云：高层拉丝卷云加一层贴近远山的低云带。纯方向域静态噪声，不随帧重烘焙。
    vec2 plane1=vec2(dir.x,dir.z)/max(dir.y+.22,.18);
    vec2 p1=sky_rot(plane1,.45)*vec2(1.15,2.7);
    vec2 warp=vec2(sky_noise(p1*.55+vec2(3.1,1.7)),sky_noise(p1*.55+vec2(9.2,5.4)));
    vec2 q1=p1+(warp-.5)*1.35;
    float f1=sky_fbm4(q1);
    float wisp1=smoothstep(.55,.86,f1)*(.65+.35*smoothstep(.3,.7,warp.x));

    vec2 plane2=vec2(dir.x,dir.z)/max(dir.y+.11,.12);
    vec2 p2=sky_rot(plane2,-.3)*vec2(.75,3.1)+vec2(11.,2.);
    float f2=sky_fbm3(p2);
    float wisp2=smoothstep(.56,.86,f2);

    float band1=smoothstep(.11,.22,dir.y)*(1.-smoothstep(.76,.95,dir.y));
    float band2=smoothstep(.085,.15,dir.y)*(1.-smoothstep(.34,.52,dir.y));
    float alpha1=wisp1*band1*.23;
    float alpha2=wisp2*band2*.14;

    float th=smoothstep(.50,.85,f1);
    vec3 c1_lit_day=mix(vec3(.64,.68,.74),vec3(.70,.64,.58),sun_side*.4);
    vec3 c1_sh_day=mix(vec3(.17,.25,.40),vec3(.45,.30,.25),sun_side*.45);
    vec3 c1_day=mix(c1_lit_day,c1_sh_day,th*.22);
    vec3 c1_dusk_lit=mix(vec3(.50,.32,.45),vec3(.85,.42,.28),warm_glow);
    vec3 c1_dusk=mix(c1_dusk_lit,vec3(.20,.13,.24),th*.5);
    vec3 c1_night=mix(vec3(.035,.055,.11),vec3(.10,.14,.23),th);
    vec3 c1=mix(mix(c1_day,c1_dusk,s1),c1_night,s2);

    vec3 c2_day=mix(vec3(.58,.65,.77),vec3(.72,.54,.40),sun_side*.5);
    vec3 c2_dusk=mix(vec3(.44,.24,.35),vec3(.78,.36,.22),warm_glow);
    vec3 c2=mix(mix(c2_day,c2_dusk,s1),vec3(.08,.115,.20),s2);
    float night_thin=1.-.42*smoothstep(.4,1.,n);

    float cover_mask=sky_region*(1.-.8*moon_soft)*night_thin;
    float a1=clamp(alpha1*cover_mask,0.,.4);
    float a2=clamp(alpha2*cover_mask,0.,.35);
    sky_col=mix(sky_col,c1,a1);
    sky_col=mix(sky_col,c2,a2);
    // 旧天幕里也绘了月面。日间以薄云和天色压去底图上的白斑，黄昏再露出月亮。
    sky_col=mix(sky_col,pal,smoothstep(.416,.714,moon_soft)*(1.-smoothstep(.19,.651,n)));
    sky_col=mix(sky_col,base,moon_preserve*sky_region);
    sky_col+=vec3(.030,.038,.062)*pow(max(mdot,0.),220.)*(.3+.7*n);

    // 原天幕远山与雪原保留轮廓和位置，只做夜间冷色、山脚空气透视与雪顶晨昏微光。
    vec3 m_night_lin=sky_lin(base_s*vec3(.32,.42,.72)+vec3(.02,.04,.10));
    vec3 m_col=mix(base,m_night_lin,n);
    vec3 haze_c=mix(mix(vec3(.28,.38,.54),vec3(.42,.25,.34),s1),vec3(.05,.08,.16),s2);
    float ridge_base=smoothstep(.465,.522,coord.y)*.22+.06;
    m_col=mix(m_col,haze_c,ridge_base);
    float peak=smoothstep(.56,.80,lum_s)*(1.-smoothstep(.3,.8,n));
    float alpenglow=smoothstep(.15,.5,n)*(1.-smoothstep(.55,.95,n));
    vec3 peak_tint=vec3(.20,.12,.05)*(.35+.65*sun_side)+vec3(.25,.08,.06)*alpenglow;
    m_col+=peak_tint*peak*(.6+.6*sun_side);
    vec3 col=mix(m_col,sky_col,sky_region);

    float ground_mask=smoothstep(.520,.528,coord.y);
    vec3 g_col=mix(base,sky_lin(base_s*vec3(.24,.31,.52)+vec3(.015,.03,.07)),n);
    vec3 g_haze=mix(mix(vec3(.34,.44,.60),vec3(.24,.20,.32),s1),vec3(.07,.11,.21),s2);
    g_col=mix(g_col,g_haze,exp(-max(-dir.y,0.)*22.)*.28);
    col=mix(col,g_col,ground_mask);

    float hz_band=exp(-max(dir.y-.05,0.)*18.)*smoothstep(-.03,.03,dir.y);
    col=mix(col,haze_c,.32*hz_band*(1.-.5*ground_mask));
    COLOR=clamp(col,vec3(0.),vec3(2.));
}
