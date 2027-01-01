shader_type spatial;
#ifdef WINTER_WEB
render_mode cull_disabled, fog_disabled, unshaded;
#else
render_mode cull_disabled, fog_disabled, ambient_light_disabled, specular_disabled;
#endif
uniform vec4 sun_ray=vec4(0.);
// 实例自定义数据保存 sRGB 和原场景的材质编号。
uniform sampler2D portraits : filter_linear_mipmap, repeat_disable;
uniform sampler2D market_ink : filter_linear_mipmap, repeat_disable;
uniform sampler2D shop : filter_linear_mipmap, repeat_disable;
uniform sampler2D lights : filter_linear_mipmap, repeat_disable, hint_default_black;
#include "res://snow_street/radiance.gdshaderinc"
#include "res://snow_street/winter_grain.gdshaderinc"
uniform bool shop_room=false;
uniform int visitor_zone=0;
#include "res://snow_street/winter_finish.gdshaderinc"
#include "res://snow_street/winter_surface.gdshaderinc"
#include "res://snow_street/neighbors.gdshaderinc"
#include "res://snow_street/shop_illumination.gdshaderinc"
#include "res://snow_street/drum_glass.gdshaderinc"
uniform float beat=0.0;
uniform vec4 headlamps[4];
uniform vec4 north_beams[6];
uniform vec4 contact_points[5];
uniform bool garden_portrait=false;
uniform float tile_glow[46];
uniform float night = 0.0;
uniform float seconds = 0.0;
uniform bool calm_water=false;
// 浅湾的五处水纹与角色同源。xy 为世界坐标，z 为动作强度，w 为身高比。
uniform vec4 river_wakes[5];
uniform vec2 home_lights=vec2(1.,1.); // 树灯、炉火
varying vec3 local;
varying vec3 fiber;
varying flat vec3 meters;
varying vec3 world;
varying vec3 normal_w;
varying flat vec4 color;
varying flat float grainSeed;
varying flat float window_pane;
varying flat float shade_glass;
#ifdef FAMILY_TRACKS_SNOW
#include "res://snow_street/family_tracks_snow.gdshaderinc"
#endif
void vertex(){
#ifdef FAMILY_TRACKS_SNOW
    snow_receiver=float((snow_mask[INSTANCE_ID>>5]>>(INSTANCE_ID&31))&1);
#endif
    color=INSTANCE_CUSTOM;
    local=VERTEX;
    vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
    meters=size;
    // 荷叶灯罩和铜边的尺寸来自 snow_fittings.hanging23。
    shade_glass=shop_room && abs(size.x-.667)<.002 && abs(size.y-.331)<.002 && abs(size.z-.667)<.002?1.:0.;
    window_pane=abs(size.y-1.432)<.003 && abs(size.z-.058)<.001?1.:0.;
    if(abs(VERTEX.x)>1.5){
        float r=min(.135,min(size.x,min(size.y,size.z))*.31);
        VERTEX=(sign(VERTEX)*(.5*size-r)+NORMAL*r)/size;
        NORMAL=normalize(NORMAL*size);
        if(color.a==1.)local=VERTEX;
    }
    // 双鼓后的音柱以固定底边伸缩。鼓点的瞬时亮度来自本次按键和应答。
    vec3 anchor=MODEL_MATRIX[3].xyz;
    drum_id=vec2(0.);
    if(visitor_zone==27 && abs(size.x-.728)<.001 && abs(size.y-.037)<.001 && abs(size.z-.728)<.001){
        float id=anchor.z<2.?1.+round((anchor.x-6.67)/1.08):6.+round((anchor.z-3.61)/1.28);
        drum_id=vec2(id,anchor.y>1.45?1.:0.);
    }
    if(color.a==1. && abs(anchor.z+71.404)<.012 && abs(anchor.x+49.)<4.1 && anchor.y>5.5){
        float travel=.56+.29*cos(10.472*seconds+anchor.x*4.9)+beat*.42;
        VERTEX.y=(VERTEX.y+.5)*travel-.5;
    }
    normal_w=normalize(mat3(MODEL_MATRIX)*(NORMAL/(size*size)));
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    grainSeed=dot(MODEL_MATRIX[3].xyz,vec3(18.7,52.19,63.42));
    fiber=VERTEX*size;
    if(size.y>max(size.x,size.z))fiber=fiber.yzx;
    else if(size.z>size.x)fiber=fiber.zxy;
}
// 河道水面专用辅助（仅供下方 material==4 水块调用；曲线与岸灯参数对应 邻里庭院.js 的 riverCurve06 / bankLampPos06）。
vec2 riverCurveW(float z){
    float u1=(z-26.8)/11.5;
    float u2=(z+4.)/10.;
    float meander=1.-max(exp(-u1*u1),exp(-u2*u2));
    float cx=83.2+meander*(4.4*sin(z*.049+.6)+2.2*sin(z*.108-1.1)+1.2*sin(z*.019));
    float hw=7.8;
    if(z<-4.){
        float t=clamp((-4.-z)/112.,0.,1.);
        hw=7.8-4.6*t*t*(3.-2.*t)+meander*.4*sin(z*.11);
    }else if(z>26.8){
        float t=clamp((z-26.8)/108.,0.,1.);
        hw=7.8-3.8*t*t*(3.-2.*t)+meander*.4*sin(z*.11+2.);
    }
    return vec2(cx,hw);
}
vec3 bankLampPosW(float z,float side,int k){
    if(abs(z-26.8)<8.||abs(z+4.)<6.5)return vec3(0.,-999.,0.);
    if(k==5||k==10||(side<0.&&(k==3||k==6||k==11)))return vec3(0.,-999.,0.);
    vec2 rc=riverCurveW(z);
    float x=rc.x+side*(rc.y+2.85)-side*.42;
    return vec3(x,2.283,z);
}
vec3 water_lamp(vec3 L,vec3 R){
    float depth=dot(L,R);
    vec3 gap=L-depth*R;
    float d=dot(gap,gap);
    float width=.103+.00134*max(depth,0.)*max(depth,0.);
    float glow=exp(-d/width)+.28*exp(-d/(width*6.));
    return vec3(1.,.694,.341)*glow*exp(-max(0.,depth)*.039)*step(0.,depth);
}
float riverHouseZ(int i){
    if(i==0)return -64.;
    if(i==1)return -32.;
    if(i==2)return -21.5;
    if(i==3)return 46.;
    if(i==4)return 58.;
    if(i==5)return -61.;
    if(i==6)return -34.;
    if(i==7)return -23.;
    if(i==8)return 44.;
    return 56.;
}
#ifdef WINTER_WEB
// 网页的雪镇只有一盏不投影的平行光。按 GLES3 对发光和直射分别做色彩转换，
// 在这里合成，省掉为每种光源、阴影和实例组合单独编译的通用光照程序。
vec3 web_linear(vec3 c){
    return c*(c*(c*.305306011+.682171111)+.012522878);
}
vec3 web_sun(vec3 src,vec3 diffuse){
    vec3 target=web_linear(src)+web_linear(diffuse);
    vec3 c=max(src,diffuse);
    // 从较亮的一项起步，反求兼容渲染器变换前的颜色。没有直射时返回原色。
    c+=(target-web_linear(c))/(c*(.915918033*c+1.364342222)+.012522878);
    c+=(target-web_linear(c))/(c*(.915918033*c+1.364342222)+.012522878);
    return c;
}
#ifdef WINTER_HOME
#define house_grid true
#else
#define house_grid false
#endif
#ifdef WINTER_SHOP
#define shop_room true
#else
#define shop_room false
#endif
#endif
#ifndef WINTER_WEB
vec3 home_srgb(vec3 c) {
    vec3 positive = max(c, vec3(0.));
    return mix(12.92 * positive, 1.055 * pow(positive, vec3(1./2.4)) - .055, step(vec3(.0031308), positive));
}
#endif
void fragment(){
    vec3 eye=CAMERA_POSITION_WORLD;
    float material=round(color.a);
    vec3 n=normalize(normal_w);
    vec3 V=normalize(eye-world);
    if(dot(n,V)<0.)n=-n;
    float lit=.74+.27*dot(n,vec3(-.42,.83,.35));
    vec3 base=color.rgb*lit*(shop_room?vec3(1.):vec3(.68,.78,1.));

    vec2 p=world.xz;
    bool winter=dot(sun_ray.xyz,sun_ray.xyz)>.4;
    float range_m=distance(eye,world);
    vec3 key_dir=winter?sun_ray.xyz:normalize(vec3(-.55,.82,.44));
    float near_surface=1.-smoothstep(3.2,13.,distance(eye,world));
    if(material==2.||material==10.){
        float patina=winter_wood(fiber,grainSeed,(.5-abs(local))*meters);
        base*=vec3(1.)+patina*vec3(.86,1.11,1.24);
        float varnish=pow(max(0.,dot(n,normalize(V+key_dir))),material==10.?31.:17.);
        base+=vec3(1.,.867,.736)*varnish*(material==10.?.158:.058)*(.85+1.64*patina);
    }
    if(material==4.||material==5.){
        vec3 halfway=normalize(V+key_dir);
        float glint=max(0.,dot(n,halfway));
        float grazing=pow(max(0.,1.-abs(dot(n,V))),3.);
        if(material==5.){
            vec3 metal=mix(vec3(.91,.88,.824),color.rgb,.51);
            float stroke=sin(257.*fiber.y+3.*sin(44.*fiber.x))*.051*near_surface*(1.-smoothstep(.003,.018,fwidth(fiber.y)));
            vec3 mirror=reflect(-V,n);
            float band=smoothstep(-.12,.16,mirror.y);
            float fine_line=exp(-abs(mirror.y-.24)*20.);
            base*=mix(vec3(.841,.819,.801),vec3(1.147,1.196,1.22),band);
            base+=metal*fine_line*.167;
            base*=.84+.154*n.y+stroke;
            base+=metal*(.324*pow(glint,41.)+.122*pow(glint,8.)+.18*grazing);
        }else{
            base+=vec3(1.,.976,.945)*(.197*pow(glint,61.)+.045*pow(glint,18.)+.077*grazing);
        }
    }
    if(material==0. && range_m<22. && (!winter || color.a==.0)){
        // 墙灰、门柱和台面用低对比颗粒，雪的背光保留浅蓝。
        vec2 page=abs(n.y)>.66?world.xz:vec2(abs(n.x)>.73?world.z:world.x,world.y);
        float fleck=(winter_noise(page*72.)-.5)*(1.-smoothstep(.004,.016,length(fwidth(page))));
        float wash=winter_noise(page*2.85)-.5;
        base*=1.+(.064*fleck+.041*wash)*(1.-smoothstep(10.,22.,range_m));
    }
    if(material==3. && world.y>.21){
        float wool=sin(311.*fiber.y+27.*fiber.z)*cos(226.*fiber.x+199.*fiber.z);
        float detail=1.-smoothstep(.003,.016,fwidth(fiber.x+fiber.z));
        base*=.988+.089*wool*near_surface*detail+.029*cos(13.*local.x)+.06*(winter_noise(fiber.xy*42.)-.5)*near_surface;
        base+=vec3(.036,.03,.025)*pow(max(0.,1.-abs(dot(n,V))),2.);
    }
    if(material==18.)base*=.74+.35*local.z;
    if(material==6.)base*=winter_paving(p);
    if(!winter && material==26.){
      // 细小常绿叶沿三维表面分布，远景衰减，避免垂直墙面拉丝。
      vec3 q=world*vec3(6.,8.,6.);
      float leaf=sin(3.3*q.y+sin(q.x*3.)+cos(q.z*3.5));
      float fleck=sin(q.x*9.3+sin(q.z*5.9)+q.y*4.1)*sin(q.z*8.2+cos(q.y*9.8)-q.x*5.1);
      float nearMix=1.-smoothstep(6.,28.,distance(eye,world));
      base*=1.+nearMix*(.078*leaf+.14*fleck);
      base+=vec3(.029,.046,.022)*nearMix*smoothstep(.59,.93,leaf)*fleck;
    }
    if(material==12.){
      float grit=winter_noise(p*47.)-.5;
      base*=1.+.13*grit*near_surface+.074*(winter_noise(p*4.)-.5);
    }
    // 每根灯杆将自己的灯罩位置写入光照图，院门和斑马线避让后仍能对齐。
    vec3 pool=shop_room?vec3(0.):texture(lights,p/192.+.5).rgb;
    float lane=pool.r*(1.-smoothstep(1.,4.7,world.y));
    float market=exp(-.036*(p.x+49.)*(p.x+49.))*smoothstep(-42.,-35.,p.y)*(1.-smoothstep(17.,22.,p.y));
    float home=exp(-length((p-vec2(11.,14.))*vec2(.16,.38)))+.67*exp(-length(p-vec2(14.,20.))*.41);
    float store=exp(-length((p-vec2(-51.,35.))*vec2(.156,.48)));
    float shopLight=(.4+.6*smoothstep(33.,35.,p.y))*(1.-smoothstep(41.,44.,p.y))*(1.-smoothstep(5.9,7.4,abs(p.x+51.)));
    float square=1.-smoothstep(10.,17.,abs(p.x+49.));
    float hall=square*(1.-smoothstep(-51.,-43.,p.y))*smoothstep(-74.,-72.,p.y);
    float light=hall*.68+lane*.96+market*.69+home+store*.7+.72*shopLight;
    if(shop_room)light=0.;
    else base*=mix(vec3(1.),vec3(.48,.55,.72),night);
#if !defined(WINTER_HOME) && !defined(WINTER_SHOP)
    if(material==4.&&world.y< -2.5){
      vec2 rc=riverCurveW(p.y);
      if(abs(p.x-rc.x)<rc.y+1.4){
        float waterY=-2.81;
        float water_time=calm_water?0.:seconds;
        float flowT=water_time*.85;
        vec3 ripple=river_normal(p,water_time);
        vec3 R=reflect(-V,ripple);
        float fres=pow(1.-clamp(dot(V,ripple),0.,1.),3.);
        float along=p.y;
        float wave=22.*ripple.x;
        float edgeDist=rc.y-abs(p.x-rc.x);
        vec3 deep=mix(vec3(.114,.284,.343),vec3(.059,.118,.204),night);
        vec3 shallow=mix(vec3(.214,.394,.427),vec3(.111,.186,.276),night);
        vec3 wb=mix(shallow,deep,smoothstep(.1,3.1,edgeDist));
        float clouds=winter_noise(p*.36+ripple.xz*3.);
        vec3 skyRef=mix(vec3(.648,.747,.839),vec3(.166,.281,.451),night);
        skyRef+=vec3(.245,.077,.018)*(1.-abs(night*2.-1.));
        wb=mix(wb,skyRef,clamp(.107+.69*fres,.07,.89)*(.88+.26*clouds));
        wb+=vec3(.064,.074,.087)*(.7*wave+7.*ripple.z)*(.74+.26*fres);
        // 雪岸水缘薄冰亮线
        float bay=smoothstep(6.8,8.3,p.y)*(1.-smoothstep(17.,18.8,p.y))*(1.-smoothstep(3.2,5.4,edgeDist))*(1.-step(rc.x,p.x));
        float iceRim=(1.-smoothstep(.04,.32,edgeDist))*(.65+.35*sin(along*5.+water_time))*(1.-bay);
        wb+=vec3(.2,.28,.36)*iceRim;
        if(bay>0.){
            float sand=1.-smoothstep(.0,1.65,edgeDist);
            wb=mix(wb,mix(vec3(.38,.58,.53),vec3(.12,.26,.31),night),bay*(.18+.46*sand));
            float foam=0.;
            for(int k=0;k<5;k++){
                vec4 mark=river_wakes[k];
                if(mark.z<=0.)continue;
                float radius=length(p-mark.xy);
                float t=radius-.23*mark.w;
                float fade=smoothstep(-.13,.07,t)*(1.-smoothstep(.1,.86,t));
                float ring=.5+.5*cos(t*29.-water_time*6.5+float(k)*1.67+ripple.z*9.);
                foam+=mark.z*fade*(.23+.77*ring*ring*ring*ring);
            }
            wb+=mix(vec3(.57,.57,.53),vec3(.28,.35,.39),night)*min(1.,foam)*bay;
        }
        // 反射方向指向水面上方，直接与真灯求距离。灯罩保留亮芯和被水波拉开的柔光。
        vec3 reflAcc=vec3(0.);
        for(int k=0;k<16;k++){
            float zk=-114.+float(k)*16.;
            if(abs(zk-p.y)>43.)continue;
            for(int side=0;side<2;side++){
                vec3 lp=bankLampPosW(zk,side==0?-1.:1.,k);
                if(lp.y< -100.)continue;
                reflAcc+=water_lamp(lp-world,R);
            }
        }
        for(int i=0;i<4;i++){
            vec3 lamp=vec3(i<2?74.24:92.76,2.301,i%2==0?21.15:32.45);
            reflAcc+=water_lamp(lamp-world,R);
        }
        // 桥洞下水色加深，拱肋随水波弯折。
        float bu=(p.y-26.8)/7.;
        float bridgeBand=exp(-bu*bu);
        float archRipple=.6+.4*cos(p.x*2.6+wave*2.2+flowT*.6);
        wb*=1.-.35*bridgeBand;
        wb+=vec3(.157,.064,.053)*bridgeBand*archRipple*(.4+.6*fres);
        // 沿河屋舍窗户倒影：反射光线与各家临河立面求交，按真实窗格位置着色
        vec3 winAcc=vec3(0.);
        for(int i=0;i<10;i++){
            float hz=riverHouseZ(i);
            if(abs(hz-p.y)>62.)continue;
            float side=i<5?-1.:1.;
            vec2 hrc=riverCurveW(hz);
            float fx=hrc.x+side*(hrc.y+3.8);
            if(abs(R.x)<.015)continue;
            float t=(fx-world.x)/R.x;
            if(t<=0.)continue;
            float hy=waterY+R.y*t;
            float dz=(p.y+R.z*t)-hz;
            // 三扇窗到门框终止，不能把窗灯沿整段河面无限重复。
            if(abs(dz)>3.3)continue;
            float du=abs(mod(dz+.875,1.75)-.875);
            float win=(1.-smoothstep(.43,.53,du))*(1.-smoothstep(.5,.61,abs(hy-1.62)));
            win*=.8+.2*smoothstep(.014,.04,du);
            float loft=(1.-smoothstep(.34,.44,abs(dz)))*(1.-smoothstep(.26,.35,abs(hy-3.95)));
            float wall=(1.-smoothstep(2.7,3.05,abs(dz)))*(1.-smoothstep(3.2,4.2,abs(hy-2.1)));
            winAcc+=(vec3(1.,.62,.23)*win+vec3(1.,.7,.32)*loft*.75+vec3(.55,.34,.16)*wall*.12)*exp(-t*.03);
        }
        base=wb+(reflAcc+winAcc)*(.69+.42*fres)*mix(.68,1.26,night);
        // 远景雾色渐隐，河流通向远山峡口而看不到末端硬切
        float haze=max(1.-smoothstep(-134.,-102.,p.y),smoothstep(112.,146.,p.y));
        vec3 hazeCol=mix(vec3(.4,.49,.63),vec3(.14,.22,.36),night);
        base=mix(base,hazeCol,haze*.94);
        light=0.;
      }
    }
#endif
    base+=vec3(.41,.225,.067)*light*max(.21,lit)*(.36+color.r*.6);
    if(material==12.)base+=vec3(.37,.22,.096)*lane*pow(1.-abs(dot(V,n)),2.);
    if(p.x< -45.&&p.x> -57.&&p.y<=42.&&p.y>=34.86&&world.y<3.)
      base=mix(base,color.rgb*.85+vec3(.14,.118,.081),.72);
    float arcade_lane=(1.-smoothstep(5.45,6.65,abs(p.x+49.)))*smoothstep(-36.8,-33.6,p.y)*(1.-smoothstep(15.7,18.9,p.y));
    if(world.y<3.1)base+=color.rgb*arcade_lane*.248;
    if(world.y<.075 && world.y>-.11 && n.y>.85){
      float veins=sin(p.y*32.+cos(p.x*22.))*sin(p.x*41.+p.y*3.);
      float sheen=cos(2.58*p.x+.03*veins)*.5+.5;
      base*=1.+arcade_lane*(.018*veins+.055*sheen-.095);
    }
    if(p.x< -79.&&abs(p.y-26.8)<4.38&&world.y<6.26)base*=.33+.61*smoothstep(-87.,-79.,p.x);
    if(abs(p.y-26.8)<6.28&&p.x>74.&&p.x<93.&&world.y>0.){
      base+=vec3(.26,.104,.032)*exp(-.32*abs(p.x-83.5))*max(0.,1.-abs(world.y-1.)*.19);
    }
    if(abs(p.x-6.)<2.35&&abs(p.y-59.53)<2.05&&world.y>.17){
      base+=vec3(.286,.124,.037)*color.rgb*exp(-.29*abs(world.y-1.82));
    }
    if(hall>0.){
      float inside=hall*(1.-smoothstep(-51.5,-50.8,p.y));
      if(material==3. && n.y>.91 && world.y>.05){
        vec2 local_floor=p+vec2(64.,73.);
        float wall=min(min(local_floor.x,30.-local_floor.x),min(local_floor.y,22.-local_floor.y));
        inside*=.34+.66*smoothstep(.1,1.74,wall);
      }
      vec3 warm=color.rgb*(.76+.22*n.y+.1*n.z)*vec3(1.,.91,.86);
      if(material==3.){
        vec2 t=world.xz*1.6;
        float edging=step(.93,max(abs(fract(t.x)-.5),abs(fract(t.y)-.5))*2.);
        warm*=.88+.12*mod(floor(t.x)+floor(t.y),2.)-.103*edging;
      }
      base=mix(base,warm,.78*inside);
      base+=color.rgb*vec3(.27,.14,.033)*hall*(1.-inside);
    }
    if(material==5. && world.z< -49.4 && world.z> -73.2 && world.x> -64.6 && world.x< -33.4 && color.r>.82 && color.b>.86){
      float brushing=pow(1.-abs(dot(V,n)),2.);
      base=color.rgb*(.64+.21*n.y+.08*n.z+.19*brushing)*mix(vec3(.92,.97,1.),vec3(.57,.72,.93),night);
      base+=vec3(.101,.092,.069)*smoothstep(.16,.48,fract(world.y+.12));
    }
    // 北口东侧竖屏，低速漂移的极光、月亮和带积雪的远山。
    if(material==14. && world.z< -49.9 && world.z> -50.1 && world.x> -39.2 && world.x< -34.1){
      vec2 uv=vec2(local.x,local.y*1.81);
      float t=seconds*.29;
      vec3 sky=mix(vec3(.46,.265,.57),vec3(.027,.095,.235),smoothstep(-.6,.69,uv.y));
      vec2 cell=floor(uv*16.);
      float star=fract(sin(dot(cell,vec2(33.13,54.97)))*721.039);
      sky+=step(.77,star)*(1.-smoothstep(.018,.078,length(fract(uv*16.)-.5)))*.84;
      float arc=uv.y-.253+.226*sin(3.78*uv.x+t)+.05*sin(10.*uv.x-t);
      float aurora=exp(-abs(arc)*(arc<0.?23.:3.75));
      sky+=mix(vec3(.033,.8,.58),vec3(.12,.33,.69),.54+.4*sin(4.7*uv.x-t))*aurora*(.77+.085*cos(46.*uv.x+t));
      sky=mix(sky,vec3(1.,.884,.694),1.-smoothstep(.136,.144,length(uv-vec2(.163,-.143))));
      for(int i=0;i<3;i++){
        float k=float(i);
        float ridge=uv.y+.41+.114*k+.119*sin(7.8*uv.x+2.6*k)+.051*cos(15.*uv.x+k);
        vec3 mount=mix(vec3(.16,.35,.56),vec3(.016,.098,.181),.5*k);
        sky=mix(sky,mix(mount,vec3(.65,.89,.91),smoothstep(-.046,0.,ridge)*.87),1.-smoothstep(-.006,.004,ridge));
      }
      base=sky;
    }
    // 拱廊、橱窗与广场的近地反光。只作用于地面，避免给路人上色。
    if(world.y<.068 && world.y>-.18 && n.y>.79){
      float u=abs(p.x+49.);
      float stall=arcade_lane*smoothstep(4.3,5.2,abs(p.y+9.));
      float side=exp(-2.4*abs(u-4.31))*stall;
      base*=1.-.53*side;
      float glow=exp(-.52*abs(u-3.08))*stall;
      float cells=sin((p.y+35.)*.8976);
      base+=vec3(.115,.058,.018)*glow*(.53+.47*cells);
      if(p.y< -43. && p.y> -51. && u<15.){
        vec2 tile=fract(vec2(p.x*1.23,p.y*1.78));
        vec2 dist=min(tile,1.-tile);
        float joint=1.-smoothstep(.006,.022,min(dist.x,dist.y));
        float grit=fract(sin(dot(floor(p*68.),vec2(2.71,30.1)))*4311.9);
        base*=1.-.093*joint+.07*(grit-.5);
        float reflection=cos(2.1*p.x+.035*sin(58.*p.y));
        base+=vec3(.32,.182,.069)*exp(-.49*abs(p.y+50.8))*(.64+.3*reflection+.2*grit);
        float aurora=exp(-.27*abs(p.x+36.6)-.46*abs(p.y+49.86));
        base+=vec3(.012,.196,.287)*aurora*(.84+.45*grit);
        base+=vec3(.115,.111,.086)*exp(-.69*abs(p.y+48.4))*(1.-smoothstep(3.3,4.9,u));
      }
    }
    // 暮色下的局部反射。房间没有外景光照图，使用默认黑色。
    if(world.y>-.22 && world.y<4.9 && abs(p.x)<95.7 && abs(p.y)<95.7){
        float up=smoothstep(.44,.93,n.y);
        float ground=up*(1.-smoothstep(.06,.42,world.y));
        float radiance=pool.b*(1.-smoothstep(.37,4.9,world.y));
        base+=radiance*mix(vec3(.213,.096,.029),vec3(.417,.201,.057),night)
              *(.29+.71*up)*(.26+.8*color.rgb);
        base*=1.-(.44-.047*night)*pool.g*ground;
        base*=1.-.17*pool.g*(1.-smoothstep(.08,.56,world.y))*(1.-up);
        // 湿雪与磨光路砖上沿观察方向的细碎高光。
        if(ground>.01){
            float scatter=sin(p.x*137.+sin(p.y*31.))*cos(p.y*163.+sin(p.x*61.));
            float wet=pow(1.-abs(V.y),2.)*(.64+.25*scatter);
            base+=vec3(.192,.131,.066)*radiance*wet;
            bool underpass=p.y< -57.8 && p.x> -32.;
            if(abs(p.y-26.8)<4.22 || underpass){
                float road=underpass?1.-smoothstep(2.8,3.4,abs(p.y+62.)):1.-smoothstep(1.71,2.21,abs(p.y-26.8));
                float grain=fract(sin(dot(floor(p*82.),vec2(45.353,1.456)))*17375.37);
                base*=1.+road*(.082*grain-.057+.022*sin(p.y*24.));
                for(int k=0;k<6;k++){
                    if(!underpass && k>=4)break;
                    vec4 car=underpass?north_beams[k]:headlamps[min(3,k)];
                    float c=cos(car.z),s=sin(car.z);
                    vec2 q=mat2(vec2(c,s),vec2(-s,c))*(p-car.xy);
                    float dx=q.x-1.46;
                    float dy=abs(q.y)-.54;
                    float spread=.25+max(dx,0.)*.255;
                    float cone=smoothstep(.16,.8,dx)*(1.-smoothstep(1.38,7.92,dx));
                    cone*=exp(-1.52*dy*dy/(spread*spread));
                    float stop=car.w*exp(-1.6*abs(q.x+2.12)-6.*dy*dy);
                    base*=1.-.61*exp(-.49*q.x*q.x-1.54*q.y*q.y);
                    base+=(vec3(.38,.302,.16)*cone+vec3(.61,.042,.019)*stop)*(.49+.61*night)*(.71+.32*grain);
                }
            }
        }
    }
    if(world.y<.08 && abs(p.y+45.36)<1.24 && abs(p.x+49.)<13.14){
        float key=(abs(p.x+49.)-3.93)/.381;
        int idx=int(round(key));
        if(idx>=0 && idx<23){
            float on=tile_glow[idx+(p.x> -49.?23:0)];
            vec3 tint=mix(vec3(.32,1.,.9),vec3(1.,.67,.29),step(.0,sin(float(idx)*2.63)));
            float lit_key=1.-smoothstep(.49,.59,abs(p.y+45.36));
            base=mix(base,tint,on*lit_key*(.39+.53*color.r));
            float spill=exp(-2.72*abs(p.y+45.36))*(1.-smoothstep(.17,.5,abs(key-float(idx))));
            base+=tint*.236*on*spill;
        }
    }
    if(material==1.){
        float pulse=hall*.24*(beat+.091*cos(seconds*10.472+p.x*.7));
        float edge=pow(1.-abs(dot(V,n)),2.4);
        base=color.rgb*(1.+pulse-.13*edge);
        bool paper_lantern=!house_grid && !shop_room && color.r>.97 && color.g<.89 && meters.y>.301 && meters.y<.9 && abs(meters.x-meters.z)<.018 && meters.y>1.26*meters.x && meters.y<1.52*meters.x;
        if(paper_lantern){
            float h=abs(local.y);
            float rib=.5+.5*cos(69.115*local.y);
            float wire=smoothstep(.884,.993,rib)*(1.-smoothstep(.012,.062,fwidth(local.y)));
            float core=(1.-smoothstep(.071,.476,h))*(1.-.7*edge);
            float bright=1.-smoothstep(.393,.484,h);
            base=base*(.684+.292*bright+.048*core)*(1.-.177*wire-.041*rib);
            base+=vec3(.129,.205,.093)*core*core;
        }else if(color.r>.95 && color.g<.47 && abs(local.y)<.501 && abs(p.y-26.8)>2.85){
            float rib=.948+.052*cos(69.*local.y);
            float centre=1.-smoothstep(.01,.53,abs(local.y));
            base=base*mix(.73,1.17,centre)*rib+vec3(.047,.107,.018)*centre;
        }
        if(winter && !house_grid && !shop_room && meters.y>.84 && meters.y<3.2 && color.g>.56 && color.r>.88 && abs(n.y)<.08 && min(meters.x,meters.z)<.322 && max(meters.x,meters.z)>.74){
            vec2 face=vec2(meters.x>meters.z?local.x:local.z,local.y);
            base=winter_glow(base,face,vec2(max(meters.x,meters.z),meters.y),n,V,grainSeed,night);
        }
        if(winter && house_grid && abs(world.y-.754)<.043 && abs(p.x-11.095)<.189 && abs(p.y-6.69)<.451){
            base=mix(vec3(.201,.136,.115),base,home_lights.y);
        }
        if(world.z< -48. && world.y>1.33 && abs(abs(p.x+49.)-11.16)<2.42 && world.z> -50.81){
            base*=1.046+.088*sin(seconds*2.47+grainSeed);
        }
    }
    if(p.x< -83.&&abs(p.y-26.8)<4.37&&world.y<6.35)base=mix(vec3(.016,.023,.048),base,smoothstep(-99.,-83.,p.x));
          // 角色色块与笔触绑定到头部坐标，保持背面毛色连续。
    if((material>=21.&&material<=25.)||(material>=64.&&material<96.)||(material>=28.&&material<=31.)){
      vec3 coat=color.rgb;
      vec3 cream=vec3(1.,.96,.887),walnut=vec3(.35,.199,.161);
      if(material==22.){
        float ring=cos((local.z-.45*local.y)*26.75+.47*sin(local.x*14.)-2.69);
        coat=mix(coat*1.17,vec3(.226,.191,.218),smoothstep(-.19,.124,ring));
      }
      if(material==23.)coat=mix(coat,cream,smoothstep(.683,.716,local.y+.043*sin(local.x*19.)));
      if(material==24.)coat=mix(coat,walnut,.86*smoothstep(.66,.71,cos(18.*local.y+3.7*local.x)));
      if(material==25.)coat=mix(coat,walnut,.9*smoothstep(.72,.8,cos(39.*local.y+6.*local.x)));
      if(material>=64.){
        // 编号放在自定义数据的小数位，移动和转头不会影响眨眼。
        coat=neighbor_face(coat,local,round(fract(color.a)*256.),material-64.,seconds);
      }
      float rim=pow(1.-abs(dot(n,V)),3.);
      float soft=.96+.08*n.y+.036*n.x-.102*rim;
      if(material>=70. || material==22. || (material>=28. && material<32.)){
        float species=material>=70.?material-64.:round(fract(color.a)*64.);
        coat=comb_fur(coat,local,fiber,n,V,material,species,range_m,key_dir,grainSeed);
        soft=1.;
      }
      base=coat*soft*mix(vec3(1.,.978,.973),vec3(.77,.778,.87),night);
      base+=min(light,.95)*vec3(.128,.072,.014)*coat;
      base+=.027*rim;
    }
    if((material>=32.&&material<64.)||(material>=96.&&material<128.)){
      vec2 uv=vec2(local.x+.5,.5-local.y);
      float k=material-(material>=96.?64.:32.);
      uv=(vec2(mod(k,4.),floor(k/4.))+clamp(uv,.006,.994))/vec2(4.,16.);
      base=texture(shop,uv).rgb;

    }
    if(material>=128.){
        float k=material-128.;
        vec2 uv=vec2(local.x+.5,.5-local.y);
        uv=(vec2(mod(k,4.),floor(k/4.))+clamp(uv,.008,.992))/vec2(4.,8.);
        base=texture(market_ink,uv).rgb;
    }
    if(!shop_room && ((material!=1. && material<21.) || material==26.)){
        vec4 irradiance=probe(world+n*(house_grid?.19:.45));
        float sky=irradiance.a;
        float occlusion=1.-sky;
        vec3 cool=mix(vec3(.82,.91,1.),vec3(.67,.79,1.),night);
        // 开阔雪地返蓝，檐下与墙角收暗。室内透窗保留少量冷色。
        base*=1.-occlusion*mix(.25,.16,night);
        // 雪地反照把背光面从深蓝里托出，保留檐下和物件底部的接触暗部。
        base+=color.rgb*cool*(.046+.082*max(0.,-n.y))*sky;
        if(!house_grid && !shop_room)base+=color.rgb*cool*(.021+.048*night)*(1.-abs(n.y))*(.33+.67*sky);
        base+=irradiance.rgb*(.29+color.rgb*.7)*mix(.54,.81,night);
        if(house_grid){
            vec2 edge=min(p,vec2(20.,14.)-p);
            float edge_light=exp(-.71*max(.0,min(edge.x,edge.y)));
            float hearth=exp(-.32*distance(p,world.y<4.?vec2(6.,5.):vec2(12.,5.)));
            float bounce=.42+.58*max(0.,n.y);
            base+=color.rgb*(vec3(.24,.139,.071)*hearth+cool*.154*edge_light+vec3(.091,.066,.05)*bounce);
            base+=vec3(.028,.019,.014)*hearth;
            // 楼下的红地毯和木墙靠灯罩的漫反射补光，楼上保留淡色软装。
            float cover=world.y<4.?1.:.34;
            base+=max(vec3(0.),1.-base)*vec3(.137,.119,.093)*cover*(.68+.32*smoothstep(.08,.32,base.r))*(.86+.14*bounce);
        }
        float gloss=(material==5.||material==4.)?.62:(material==3.||material==12.)?.32:material==2.?.14:.0;
        if(gloss>.0 && distance(eye,world)<42.){
            vec3 r=reflect(-V,n);
            float fresnel=pow(clamp(1.-dot(n,V),0.,1.),3.);
            float fade=1.-smoothstep(22.,42.,distance(eye,world));
            vec3 sky_color=cool*sky*smoothstep(-.12,.75,r.y)*mix(.27,.12,night);
            vec3 lamps=reflected_light(world+n*.08,r);
            base+=gloss*fade*(sky_color*(.15+.85*fresnel)+lamps*(.38+1.24*fresnel));
        }
    }
    // 夜市的暖面只照向客人的一侧。保留走廊纵深和檐下背光。
    if(!house_grid && !shop_room && world.y<7.2 && material!=1. && material<32.){
        if(abs(p.x+58.7)<2.52 && abs(p.y+37.15)<1.34 && world.y>.5){
            float wrap=.36+.64*max(0.,dot(n,normalize(vec3(-.38,.27,-1.))));
            base+=color.rgb*vec3(.609,.474,.371)*wrap*(.47+.53*night);
            base+=vec3(.093,.047,.023)*pow(1.-abs(dot(n,V)),2.);
        }
        if(p.y< -42. && p.y> -55. && p.x> -30. && p.x<54.){
            float heat=exp(-.73*abs(p.y+46.63));
            if(p.x>3.3&&p.x<12.85)heat+=exp(-.88*abs(p.y+50.68));
            float stove=exp(-1.68*length((p-vec2(5.94,-47.16))))+exp(-1.68*length((p-vec2(10.45,-47.16))));
            float lamps=.68+.32*cos(p.x*2.28);
            float height=1.-smoothstep(1.33,3.58,world.y);
            base+=color.rgb*vec3(.364,.212,.084)*heat*height*(.65+.35*lamps);
            base+=vec3(.33,.115,.026)*stove*height*(.94+.06*sin(seconds*8.3));
            if(n.y>.9 && world.y<.06){
                float streak=pow(max(0.,cos(p.x*3.1+.11*sin(p.y*21.))),6.);
                base+=heat*vec3(.256,.105,.038)*(.43+streak)*(.6+night*.55);
            }
        }
        if((abs(p.x-41.)<1.9 && abs(p.y+17.5)<3.56)||(abs(p.x+21.)<1.9 && abs(p.y+19.)<3.56)){
            base+=vec3(.39,.278,.144)*color.rgb*exp(-.505*abs(world.y-1.55));
        }
        if(p.y< -57.&&p.y> -67.&&p.x>=18.){
            float dx=mod(p.x-24.,15.)-7.5;
            float pool_light=exp(-.076*dx*dx-.206*pow(abs(abs(p.y+62.)-1.74),2.));
            base+=vec3(.165,.136,.096)*pool_light*(.76+.24*n.y)*smoothstep(18.,23.,p.x)*(1.-smoothstep(3.,5.,abs(p.y+62.)));
        }
    }
    // 敞厅后厨的灯带照向案板，四盏桌灯在地面形成相互衔接的暖光。
    if(!shop_room && abs(p.x+1.)<4. && p.y< -46.8 && p.y> -54.49 && world.y<3.4 && material!=1. && material<32.){
        vec2 d=vec2(abs(p.x+1.)-1.44,abs(p.y+50.09)-.89);
        float table=exp(-.53*dot(d,d));
        vec2 k=(p-vec2(-1.2,-53.33))*vec2(.36,.68);
        float stove=exp(-dot(k,k));
        float lamp=.29+.45*table+.78*stove;
        base+=lamp*vec3(1.,.715,.417)*(.12+.71*color.rgb)*(.87+.13*n.y);
    }
    // 露天砂锅周围有一小片暖反光，保留原来敞厅和远处的灶火。
    if(!shop_room && !house_grid && abs(p.x+1.)<3.4 && abs(p.y+43.32)<2.6 && world.y<1.91 && material!=1.){
        vec2 table_area=(p-vec2(-1.,-43.32))*vec2(.61,1.01);
        float table_heat=exp(-.78*dot(table_area,table_area));
        float warm=.56+.44*night;
        base+=vec3(.937,.571,.246)*(.15+.47*color.rgb)*table_heat*warm*(.67+.33*n.y);
        base+=vec3(.755,.305,.082)*table_heat*.052*(1.+.15*sin(seconds*4.56));
    }
    // 试玩时的房间补光只跟随玩家所在楼层，街面和窗外的天空仍走正常昼夜。
    if((visitor_zone==4 || visitor_zone==5) && material!=1. && material<21. && material!=4.){
        float ceiling=(.71+.29*max(0.,n.y))*smoothstep(-75.,-72.,p.y)*(1.-smoothstep(-52.,-50.,p.y));
        vec3 lantern=mix(vec3(.13,.127,.109),vec3(.196,.174,.163),float(visitor_zone==5));
        base+=max(vec3(0.),1.-base)*lantern*ceiling*(.31+.69*smoothstep(.055,.318,base.b));
    }
    if(visitor_zone==3 && material!=1. && material<21.){
        float lit_path=1.-smoothstep(4.1,6.7,abs(p.y+4.));
        lit_path*=1.-smoothstep(5.,9.5,abs(p.x-13.));
        float steam=exp2(-.093*dot(p-vec2(16.6,-5.4),p-vec2(16.6,-5.4)));
        base+=max(vec3(0.),1.-base)*vec3(.27,.197,.142)*lit_path*(.79+.55*steam)*night;
    }
    if(shop_room){
        if(drum_id.x>0.)base=drum_glass(vec2(local.x,-local.z)*2.,V,n,night);
        else if(material==1.)base*=work_lights;
        else if(material==4. && window_pane>.5){
            base=winter_pane(world,n,V,night,seconds);
        }else if(material<32.|| (material>=64. && material<96.)){
            vec3 raw=(material<21.||material==26.)?base/max(.29,lit):base;
            base=room_light(raw,world,n,V,material,night);
            if(shade_glass>.5){
                float transmit=1.-smoothstep(-.36,.46,local.y);
                base=mix(base,vec3(1.,.796,.428),(.09+.46*transmit)*work_lights);
                base+=vec3(.27,.193,.138)*smoothstep(.16,.48,-local.y);
            }
        }
    }
    if(material==27.){
        float rim=clamp(n.y,0.,1.);
        float slope=dot(n,key_dir);
        float fine=winter_noise(world.xz*29.);
        vec3 snow_tone=mix(vec3(.84,.895,.997),vec3(.35,.465,.73),night);
        float scatter=.64+.21*rim+.174*slope+.056*(fine-.5)*near_surface;
        if(winter && meters.x>4. && meters.z>2. && world.y>3.48 && n.y>.52){
            // 屋面风扫出的浅沟顺着瓦缝，背风面留冷蓝，屋脊有一小块透光的雪。
            float patch=winter_noise(fiber.xz*vec2(.94,.62))-.5;
            float fold=cos(15.47*fiber.x+.31*sin(fiber.z*2.26)+patch*.7);
            float trace=smoothstep(-.27,.36,patch+abs(local.z)*.49-.072);
            float lip=pow(max(0.,fold),2.3)*trace;
            float dust=(winter_noise(fiber.xz*2.96)-.5)*.068;
            scatter=(scatter-.845)*1.47+.773+dust;
            snow_tone*=1.-vec3(.244,.191,.138)*lip+patch*vec3(.18,.137,.109);
        }
        base=mix(base,snow_tone*scatter,.72)+color.rgb*.036*rim;
    }
    if(winter && material!=1. && material<32.){
        float layer=round(fract(color.a)*64.);
        if(layer>=1. && layer<=14. && range_m<31. && (material<21.||material==26.||material==27.)){
            winter_detail(world,local,fiber,meters,grainSeed,layer,V,key_dir,night,range_m,n,base);
        }
        if(house_grid){
            bool up=world.y>3.99;
            float above=world.y-(up?4.05:.45);
            vec2 edge=min(p-vec2(up?2.:0.,up?1.:0.),vec2(20.,14.)-p);
            float corner=exp(-3.42*max(0.,min(edge.x,edge.y)));
            // 窗框投影与场景光同向。暖光随距离衰减，木护墙下缘、地板交界处留一道接触阴影。
            float daylight=1.-sun_ray.w;
            float shaft=window_light(world,sun_ray.xyz)*daylight*max(0.,dot(n,sun_ray.xyz));
            float lip=exp(-max(0.,above)*3.38);
            float hearth=exp(-distance(p,vec2(10.904,6.686))*.813)*(up?0.:home_lights.y);
            base*=1.-.208*corner*lip;
            base+=vec3(1.,.743,.414)*shaft*(vec3(.094)+color.rgb*.337);
            base+=hearth*vec3(.278,.126,.052)*(.55+.45*sun_ray.w);
            // 住宅的壁灯和台灯照向墙面，顶灯主要照亮地面，楼上沿床头反弹更柔和。
            float table=exp(-.42*length((p-(up?vec2(6.,2.31):vec2(7.6,8.15)))*vec2(.72,1.17)));
            base+=vec3(1.,.714,.429)*table*(.033+.094*sun_ray.w)*(.62+.38*n.y);
            float warm=smoothstep(.24,1.,sun_ray.w);
            base*=mix(vec3(1.),vec3(1.033,.983,.938),warm);
            if(!up){
                vec3 offset=vec3(2.464,2.583,1.08)-world;
                float floor_lamp=winter_bounce(offset,n,.624);
                float cone=smoothstep(.28,.9,offset.y)*exp(-dot(offset.xz,offset.xz)*.649);
                float tree=winter_bounce(vec3(10.38,clamp(world.y,1.09,3.),1.79)-world,n,.34)*home_lights.x;
                base+=vec3(1.,.661,.279)*(.49+.51*color.rgb)*(.46+.54*warm)*(.541*floor_lamp+.315*cone+.348*tree);
                if(material==12. && dot(offset,offset)<.397){
                    float pleat=cos(44.*atan(offset.x,offset.z));
                    float shade=.93+.041*pleat-.148*(1.-abs(dot(n,V)))-.133*abs(local.y);
                    base=mix(base,vec3(1.206,1.003,.668)*shade,.423+.495*warm);
                }
            }else{
                vec3 sconces=vec3(9.79,6.375,p.y<2.975?2.45:3.5)-world;
                if(p.x<10.)base+=vec3(.528,.296,.117)*winter_bounce(sconces,n,3.)*(.46+.54*warm);
            }
        }else if(!shop_room && range_m<35.){
            if(world.z < -13.)base+=northern_stall(world,n,color.rgb,night);
            if(material==4. && abs(meters.y-.7)<.041 && abs(meters.z-.05)<.004 && color.r>.926 && color.g>.75 && color.b<.61 && world.y<2.374 && world.z< -13.){
                // 北街半扇窗透出的暖光，留出压窗花纸和玻璃的反射。
                float view=1.-pow(1.-abs(dot(n,V)),2.);
                vec3 paper=winter_glow(color.rgb,local.xy,meters.xy,n,V,grainSeed,night);
                base=mix(base,paper,view*(.723+.171*night));
            }
            // 棚内两列摊位各照到自己一侧的石砖，行道中心保留冷色天光。
            float canopy=smoothstep(-37.,-34.,p.y)*(1.-smoothstep(16.,19.,p.y));
            if(canopy>.001 && abs(p.x+49.)<4.2 && world.y<3.2){
                vec2 delta=vec2(abs(p.x+49.)-2.46,mod(p.y+3.5,7.)-3.5);
                float spot=exp(-dot(delta*vec2(.732,.47),delta*vec2(.732,.47)));
                float broad=exp(-.49*delta.x*delta.x);
                float pool_light=canopy*(.073*broad+.163*spot)*(1.-smoothstep(1.11,3.24,world.y));
                base+=vec3(1.,.65,.342)*pool_light*(.26+.74*color.rgb)*(.72+.78*night);
            }
        }
    }
    // 后院的两盏灯照着凳面和新雪。借左右对称的灯位算一次衰减。
    if(winter && visitor_zone==3 && abs(p.x-8.58)<5.25 && abs(p.y+7.3)<4.35 && world.y<3.3 && material!=1.){
        vec2 yard=vec2(abs(p.x-8.58)-2.65,p.y+8.32);
        float lamp=max(0.,1.-.064*dot(yard,yard));
        float pool=lamp*lamp*max(0.,1.-.14*abs(world.y-2.34));
        float fall=clamp(1.-.13*abs(p.x-8.58)-.22*abs(p.y+7.2),0.,1.);
        base+=vec3(1.,.618,.296)*(.04+.28*night)*(.86*pool+.55*fall)*(.45+.55*color.rgb);
        if(material==27. && world.y<.21){
            vec2 mound=p-vec2(8.58,-6.08);
            base*=1.-.22*max(0.,1.-1.47*dot(mound,mound));
        }
    }
    // 静雪花园合影。两盏吊灯在 (45.48/47.52, 约 3, -33.2)，
    // 沿石径照出一段相交的暖光，投影由本次实际站位决定。
    bool garden=garden_portrait && visitor_zone==0 && !house_grid && !shop_room;
    bool path_lit=garden && n.y>.82 && abs(world.y)<.16 && abs(p.x-46.5)<5.4 && abs(p.y+34.8)<6.5 && material!=1.;
    if(path_lit && night>.001){
        vec2 local_path=p-vec2(46.5,-33.2);
        vec2 delta=vec2(abs(local_path.x)-1.02,local_path.y);
        float arch=exp(-dot(delta*vec2(.72,.53),delta*vec2(.72,.53)));
        vec2 path=vec2(local_path.x+.54,local_path.y+2.6)*vec2(.32,.43);
        float spill=max(0.,1.-.33*dot(path,path));
        float power=(.17*arch+.48*spill*spill)*night;
        power*=1.-.68*smoothstep(.44,.92,base.r);
        base+=vec3(1.,.584,.215)*power*(.32+.68*color.rgb)*n.y;
    }
    // 贴地的软阴影跟着队伍移动，限于脚下的平面，楼板与桌面不串色。
    if(n.y>.82 && distance(eye,world)<32. && material!=1.){
        float contact=.0;
        for(int i=0;i<5;i++){
            vec4 foot=contact_points[i];
            if(foot.w>.0 && (garden ? path_lit : abs(foot.y-world.y)<.097)){
                vec2 d=(p-foot.xz)/foot.w;
                float r2=dot(d,d);
                if(path_lit){
                    // 合影的 y 分量为离地高度。脚尖离地时，接触处变淡，朝灯外的投影散开。
                    float air=smoothstep(.0,.094,foot.y);
                    float spread=1.-.24*air;
                    vec2 away=normalize(foot.xz-vec2(46.5,-33.2));
                    float along=dot(d,away);
                    vec2 q=vec2(dot(d,vec2(-away.y,away.x))*2.85,(along-.29-.09*air)*1.68)*spread;
                    float shadow=(.14+.21*night)*(1.-.39*air)*exp(-dot(q,q));
                    contact=max(contact,shadow+.32*(1.-.86*air)*exp(-10.*r2*spread));
                }else contact=max(contact,.17*exp(-5.0*r2)+.16*exp(-16.*r2));
            }
        }
        base*=1.-contact;
    }
#ifdef FAMILY_TRACKS_SNOW
    snow_press(p,key_dir,length(fwidth(p)),n,base);
#endif
    float far_fade=1.-.74*smoothstep(35.,102.,eye.y);
    float fog=smoothstep(24.,160.,range_m)*far_fade;
    vec3 mist=mix(vec3(.379,.447,.604),vec3(.126,.174,.303),night);
    if(winter && !shop_room && !house_grid){
        float veil=1.-exp(-max(0.,range_m-8.)*.0102);
        fog=mix(veil*far_fade,fog,.24);
        mist=mix(vec3(.698,.771,.851),vec3(.208,.261,.435),night);
        mist+=vec3(.142,.009,.014)*(1.-abs(.5-night)*2.);
        if(material==1.)fog*=.72;
    }
    vec3 rgb=mix(base,mist,fog*(.9-.18*night));
    // 其他试玩入口不挂定向灯，表面直接输出颜色。
    vec3 src=pow(max(vec3(0.),rgb),vec3(2.2));
    if(material==1.)src*=mix(1.23,1.11,smoothstep(.75,1.,color.b));
    vec3 diffuse=vec3(0.);
    if(winter && material!=1. && material<32. && !(material==4. && world.y< -2.5)){
        float direct=max(.0,dot(n,sun_ray.xyz));
        float facing=smoothstep(.014,.35,direct);
        bool room=house_grid || shop_room || visitor_zone==4 || visitor_zone==5;
        float strength=room?mix(.79,.59,sun_ray.w):mix(1.,.46,sun_ray.w);
        float reach=room?1.-smoothstep(9.,14.,range_m):1.-smoothstep(19.,30.,range_m);
        float share=strength*reach*(1.-fog);
        if(material>=28.)share*=.26; // 绒面已有朝光和背光，直射只负责被楼檐或同伴遮住的部分。
        vec3 tone=room?vec3(.852,.881,.913):vec3(.714,.796,.918);
        vec3 sun=mix(vec3(1.14,1.079,1.009),vec3(1.006,1.048,1.16),sun_ray.w);
        diffuse=src*share*facing*(sun*sun-tone*tone)*(.64+.42*direct);
        src*=mix(vec3(1.),tone*tone,share*(.38+.62*facing));
    }
#ifdef WINTER_WEB
    ALBEDO=web_sun(src,diffuse);
#else
    // 原生兼容渲染在合光前把颜色当作 sRGB 解码，Mobile 直接使用线性值。
    // 先将一楼和二楼的线性分量分别编码，避免把已线性的暗部再次压低。
    if (OUTPUT_IS_SRGB && house_grid) {
        EMISSION = home_srgb(src);
        ALBEDO = home_srgb(diffuse);
    } else {
        EMISSION=src;
        ALBEDO=diffuse;
    }
#endif
}

#ifndef WINTER_WEB
void light(){
    DIFFUSE_LIGHT+=vec3(ATTENUATION);
}
#endif
