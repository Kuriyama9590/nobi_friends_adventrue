shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// 实例自定义数据保存 sRGB 和原场景的材质编号。
uniform sampler2D portraits : filter_linear_mipmap, repeat_disable;
uniform sampler2D market_ink : filter_linear_mipmap, repeat_disable;
uniform sampler2D shop : filter_linear_mipmap, repeat_disable;
uniform sampler2D lights : filter_linear_mipmap, repeat_disable, hint_default_black;
#include "res://snow_street/radiance.gdshaderinc"
uniform bool shop_room=false;
uniform int visitor_zone=0;
#include "res://snow_street/shop_illumination.gdshaderinc"
#include "res://snow_street/drum_glass.gdshaderinc"
uniform float beat=0.0;
uniform vec4 headlamps[4];
uniform vec4 north_beams[6];
uniform vec4 contact_points[5];
uniform float tile_glow[46];
uniform float night = 0.0;
uniform float seconds = 0.0;
varying vec3 local;
varying vec3 fiber;
varying vec3 world;
varying vec3 normal_w;
varying flat vec4 color;
varying flat float grainSeed;
varying flat float window_pane;
varying flat float shade_glass;
void vertex(){
    color=INSTANCE_CUSTOM;
    local=VERTEX;
    vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
    // 荷叶灯罩和铜边的尺寸来自 snow_fittings.hanging23。
    shade_glass=shop_room && abs(size.x-.667)<.002 && abs(size.y-.331)<.002 && abs(size.z-.667)<.002?1.:0.;
    window_pane=abs(size.y-1.432)<.003 && abs(size.z-.058)<.001?1.:0.;
    if(abs(VERTEX.x)>1.5){
        float r=min(.135,min(size.x,min(size.y,size.z))*.31);
        VERTEX=(sign(VERTEX)*(.5*size-r)+NORMAL*r)/size;
        NORMAL=normalize(NORMAL*size);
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
void fragment(){
    vec3 eye=CAMERA_POSITION_WORLD;
    float material=round(color.a);
    vec3 n=normalize(normal_w);
    vec3 V=normalize(eye-world);
    if(dot(n,V)<0.)n=-n;
    float lit=.74+.27*dot(n,vec3(-.42,.83,.35));
    vec3 base=color.rgb*lit*(shop_room?vec3(1.):vec3(.68,.78,1.));

    vec2 p=world.xz;
    float near_surface=1.-smoothstep(3.2,13.,distance(eye,world));
    if(material==2.||material==10.){
        float across=fiber.y+.83*fiber.z;
        float bend=sin(fiber.x*8.+grainSeed)+.58*sin(fiber.x*16.+across*5.);
        float detail=1.-smoothstep(.007,.035,fwidth(across));
        float rings=sin(77.*across+2.1*bend+grainSeed);
        float grain=sin(228.*across+3.4*rings+1.32*sin(8.*fiber.x));
        float variance=.018*cos(31.*across+bend)+.013*sin(grainSeed);
        base*=.991+variance*.71+detail*near_surface*(.031*rings+.021*grain);
        if(material==10.)base+=vec3(.084,.068,.056)*pow(max(0.,dot(n,normalize(V+vec3(-.5,.85,.47)))),17.);
    }
    if(material==4.||material==5.){
        vec3 halfway=normalize(V+vec3(-.55,.82,.44));
        float glint=max(0.,dot(n,halfway));
        float grazing=pow(max(0.,1.-abs(dot(n,V))),3.);
        if(material==5.){
            vec3 metal=mix(vec3(.91,.88,.824),color.rgb,.51);
            float stroke=sin(257.*fiber.y+3.*sin(44.*fiber.x))*.04*near_surface;
            base*=.84+.154*n.y+stroke;
            base+=metal*(.324*pow(glint,41.)+.122*pow(glint,8.)+.18*grazing);
        }else{
            base+=vec3(1.,.976,.945)*(.197*pow(glint,61.)+.045*pow(glint,18.)+.077*grazing);
        }
    }
    if(material==3. && world.y>.21){
        float wool=sin(311.*fiber.y+27.*fiber.z)*cos(226.*fiber.x+199.*fiber.z);
        float detail=1.-smoothstep(.003,.016,fwidth(fiber.x+fiber.z));
        base*=.98+.038*wool*near_surface*detail+.041*cos(13.*local.x);
        base+=vec3(.036,.03,.025)*pow(max(0.,1.-abs(dot(n,V))),2.);
    }
    if(material==18.)base*=.74+.35*local.z;
    if(material==6.){
      float b=fract(p.y*1.8);
      float a=fract(p.x*.93+.5*mod(floor(p.y*1.8),2.));
      vec2 line=vec2(min(a,1.-a),min(b,1.-b));
      base*=.87+.13*smoothstep(.004,.024,min(line.x,line.y)+fwidth(world.x)*.07);
    }
    if(material==26.){
      // 细小常绿叶沿三维表面分布，远景衰减，避免垂直墙面拉丝。
      vec3 q=world*vec3(6.,8.,6.);
      float leaf=sin(3.3*q.y+sin(q.x*3.)+cos(q.z*3.5));
      float fleck=sin(q.x*9.3+sin(q.z*5.9)+q.y*4.1)*sin(q.z*8.2+cos(q.y*9.8)-q.x*5.1);
      float nearMix=1.-smoothstep(6.,28.,distance(eye,world));
      base*=1.+nearMix*(.078*leaf+.14*fleck);
      base+=vec3(.029,.046,.022)*nearMix*smoothstep(.59,.93,leaf)*fleck;
    }
    if(material==12.){
      float noise=fract(sin(dot(floor(p*49.),vec2(12.98,48.16)))*423.76);
      base*=.96+.09*noise;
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
    if(material==4.&&world.y< -2.5){
      vec2 rc=riverCurveW(p.y);
      if(abs(p.x-rc.x)<rc.y+1.4){
        float waterY=-2.81;
        float flowT=seconds*.85;
        // 顺河切向与横向坐标，波纹沿蜿蜒河身流动
        float cxA=riverCurveW(p.y+1.).x,cxB=riverCurveW(p.y-1.).x;
        vec2 fdir=normalize(vec2(cxA-cxB,2.));
        vec2 ndir=vec2(fdir.y,-fdir.x);
        float along=dot(p,fdir);
        float across=dot(p,ndir)-dot(vec2(rc.x,p.y),ndir);
        float wave=.5*sin(along*2.1-flowT*2.2+across*1.7)+.3*sin(along*3.9-flowT*3.1-across*2.6)+.2*cos(along*7.3-flowT*4.5+across*4.2);
        float ripple=.5*sin(across*9.5+along*3.1+wave*1.8-flowT*2.6)+.5*sin(across*17.-along*5.3+flowT*3.4);
        float fres=pow(1.-clamp(V.y,0.,1.),3.);
        vec3 R=normalize(vec3(-V.x+ripple*.09,max(V.y,.05),-V.z+wave*.09));
        vec3 deep=mix(vec3(.075,.19,.29),vec3(.022,.06,.13),night);
        vec3 shallow=mix(vec3(.12,.29,.38),vec3(.04,.11,.2),night);
        float edgeDist=rc.y-abs(p.x-rc.x);
        float edgeT=clamp(edgeDist/2.4,0.,1.);
        vec3 wb=mix(shallow,deep,edgeT);
        vec3 skyRef=mix(vec3(.34,.45,.6),vec3(.11,.19,.34),night);
        wb=mix(wb,skyRef,clamp(.16+.56*fres,0.,.85));
        wb+=vec3(.05,.08,.11)*max(0.,wave+ripple*.4)*(.4+.6*fres);
        // 雪岸水缘薄冰亮线
        float iceRim=(1.-smoothstep(.04,.32,edgeDist))*(.65+.35*sin(along*5.+seconds));
        wb+=vec3(.2,.28,.36)*iceRim;
        // 岸灯倒影：镜像光点与反射光线求最近距离，波纹打散成金色碎光
        vec3 reflAcc=vec3(0.);
        for(int k=0;k<16;k++){
            float zk=-114.+float(k)*16.;
            for(int s=0;s<2;s++){
                float side=s==0?-1.:1.;
                vec3 lp=bankLampPosW(zk,side,k);
                if(lp.y< -100.)continue;
                if(abs(lp.z-p.y)>42.)continue;
                vec3 Lm=vec3(lp.x,2.*waterY-lp.y,lp.z);
                vec3 seg=Lm-world;
                float t=max(0.,dot(seg,R));
                float d=length(seg-R*t);
                float core=exp(-d*d*16.)*1.15+exp(-d*d*2.4)*.3;
                reflAcc+=vec3(1.,.68,.28)*core*exp(-t*.026);
            }
        }
        // 红桥四角灯与拱肋灯倒影
        for(int bi=0;bi<4;bi++){
            float bx=bi<2?74.24:92.76;
            float bz=(bi==0||bi==2)?21.15:32.45;
            vec3 Lm=vec3(bx,2.*waterY-2.301,bz);
            vec3 seg=Lm-world;
            float t=max(0.,dot(seg,R));
            float d=length(seg-R*t);
            reflAcc+=vec3(1.,.74,.34)*(exp(-d*d*12.)*1.2+exp(-d*d*1.8)*.35)*exp(-t*.03);
        }
        float bu=(p.y-26.8)/8.;
        float bridgeBand=exp(-bu*bu);
        float archRipple=.6+.4*cos(p.x*2.6+wave*2.2+flowT*.6);
        wb+=vec3(.2,.05,.03)*bridgeBand*archRipple*(.4+.6*fres);
        wb+=vec3(.32,.2,.08)*bridgeBand*pow(max(0.,cos(p.x*3.14159+wave)),8.)*.45;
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
            float du=abs(mod(dz+.875,1.75)-.875);
            float win=(1.-smoothstep(.43,.53,du))*(1.-smoothstep(.5,.61,abs(hy-1.62)));
            win*=.8+.2*smoothstep(.014,.04,du);
            float loft=(1.-smoothstep(.34,.44,abs(dz)))*(1.-smoothstep(.26,.35,abs(hy-3.95)));
            float wall=(1.-smoothstep(2.7,3.05,abs(dz)))*(1.-smoothstep(3.2,4.2,abs(hy-2.1)));
            winAcc+=(vec3(1.,.62,.23)*win+vec3(1.,.7,.32)*loft*.75+vec3(.55,.34,.16)*wall*.12)*exp(-t*.03);
        }
        base=wb+(reflAcc+winAcc)*(.5+.5*fres);
        // 远景雾色渐隐，河流通向远山峡口而看不到末端硬切
        float haze=max(1.-smoothstep(-134.,-102.,p.y),smoothstep(112.,146.,p.y));
        vec3 hazeCol=mix(vec3(.4,.49,.63),vec3(.14,.22,.36),night);
        base=mix(base,hazeCol,haze*.94);
        light=0.;
      }
    }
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
      if(material==11.){
        float glint=fract(p.x*.37-world.y*.23);
        if(glint>.042 && (glint<.094 || glint>.108))discard;
        base=mix(vec3(.34,.46,.53),vec3(.18,.32,.4),night);
      }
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
        if(color.r>.95 && color.g<.47 && abs(local.y)<.501 && abs(p.y-26.8)>2.85){
            float rib=.948+.052*cos(69.*local.y);
            float centre=1.-smoothstep(.01,.53,abs(local.y));
            base=base*mix(.73,1.17,centre)*rib+vec3(.047,.107,.018)*centre;
        }
        if(world.z< -48. && world.y>1.33 && abs(abs(p.x+49.)-11.16)<2.42 && world.z> -50.81){
            base*=1.046+.088*sin(seconds*2.47+grainSeed);
        }
    }
    if(p.x< -83.&&abs(p.y-26.8)<4.37&&world.y<6.35)base=mix(vec3(.016,.023,.048),base,smoothstep(-99.,-83.,p.x));
          // 角色色块与笔触绑定到头部坐标，保持背面毛色连续。
    if((material>=21.&&material<=25.)||(material>=64.&&material<96.)){
      vec3 coat=color.rgb;
      vec3 cream=vec3(1.,.96,.887),walnut=vec3(.35,.199,.161);
      if(material==23.)coat=mix(coat,cream,smoothstep(.683,.716,local.y+.043*sin(local.x*19.)));
      if(material==24.)coat=mix(coat,walnut,.86*smoothstep(.66,.71,cos(18.*local.y+3.7*local.x)));
      if(material==25.)coat=mix(coat,walnut,.9*smoothstep(.72,.8,cos(39.*local.y+6.*local.x)));
      if(material>=64.){
        // 编号放在自定义数据的小数位，移动和转头不会影响眨眼。
        float id=round(fract(color.a)*64.);
        float kind=material-64.;
        float tile=kind+(mod(seconds+id*1.39,3.77+.14*kind)<.145?6.:0.);
        vec3 q=local;
        float front=smoothstep(.03,.25,q.z),x=abs(q.x);
        if(kind==1.||kind==5.){
          float chin=-.14+.37*x*x+.065*cos(x*7.);
          coat=mix(coat,cream,1.-smoothstep(chin-.023,chin+.013,q.y));
        }
        if(kind==2.){
          float band=.16+max(0.,q.y)*.74;
          float spot=smoothstep(.55,.58,length(vec2(q.x*.69,q.y+q.z*.49-.23)));
          coat=mix(coat,q.x>0.?vec3(.97,.625,.304):vec3(.322,.269,.291),
            (1.-spot)*smoothstep(.08,.11,q.y+.34*x)*smoothstep(.02,.05,x+band-.53));
        }
        if(kind==5.){
          float stripe=min(x,abs(x-.23));
          coat=mix(coat,walnut,.88*smoothstep(.031,.055,.1-stripe)*smoothstep(.11,.26,q.y+.19-abs(q.z+.34)*.42));
        }
        vec2 cell=vec2(mod(tile,3.),floor(tile/3.));
        vec4 ink=texture(portraits,(cell+clamp(vec2(q.x,-q.y)*.5+.5,.005,.995))/vec2(3.,4.));
        coat=mix(coat,ink.rgb,front*ink.a);
      }
      float rim=pow(1.-abs(dot(n,V)),3.);
      float soft=.96+.08*n.y+.036*n.x-.102*rim;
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
        float slope=dot(n,normalize(vec3(-.55,.68,.48)));
        float fine=fract(sin(dot(floor(world.xz*114.),vec2(51.13,33.77)))*3113.);
        vec3 snow_tone=mix(vec3(.84,.895,.997),vec3(.35,.465,.73),night);
        float scatter=.64+.21*rim+.174*slope+.027*(fine-.5);
        base=mix(base,snow_tone*scatter,.72)+color.rgb*.036*rim;
    }
    // 贴地的软阴影跟着队伍移动，限于脚下的平面，楼板与桌面不串色。
    if(n.y>.82 && distance(eye,world)<32. && material!=1.){
        float contact=.0;
        for(int i=0;i<5;i++){
            vec4 foot=contact_points[i];
            if(foot.w>.0 && abs(foot.y-world.y)<.097){
                vec2 d=(p-foot.xz)/foot.w;
                float r2=dot(d,d);
                contact=max(contact,.24*exp(-3.8*r2)+.22*exp(-14.*r2));
            }
        }
        base*=1.-contact;
    }
    float fog=smoothstep(24.,160.,distance(eye,world))*(1.-.74*smoothstep(35.,102.,eye.y));

    vec3 rgb=mix(base,mix(vec3(.379,.447,.604),vec3(.126,.174,.303),night),fog*(.9-.18*night));
    ALBEDO=pow(max(vec3(0.),rgb),vec3(2.2));
    if(material==1.) ALBEDO*=mix(1.34,1.16,smoothstep(.75,1.,color.b));
}
