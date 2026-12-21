shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// 实例自定义数据保存 sRGB 和原场景的材质编号。
uniform sampler2D portraits : filter_linear_mipmap, repeat_disable;
uniform sampler2D shop : filter_linear_mipmap, repeat_disable;
uniform sampler2D lights : filter_linear_mipmap, repeat_disable, hint_default_black;
#include "res://snow_street/radiance.gdshaderinc"
uniform float beat=0.0;
uniform vec4 headlamps[4];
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
void vertex(){
    color=INSTANCE_CUSTOM;
    local=VERTEX;
    vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
    if(abs(VERTEX.x)>1.5){
        float r=min(.135,min(size.x,min(size.y,size.z))*.31);
        VERTEX=(sign(VERTEX)*(.5*size-r)+NORMAL*r)/size;
        NORMAL=normalize(NORMAL*size);
    }
    // 双鼓后的音柱以固定底边伸缩。鼓点的瞬时亮度来自本次按键和应答。
    vec3 anchor=MODEL_MATRIX[3].xyz;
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
void fragment(){
    vec3 eye=CAMERA_POSITION_WORLD;
    float material=round(color.a);
    vec3 n=normalize(normal_w);
    vec3 V=normalize(eye-world);
    if(dot(n,V)<0.)n=-n;
    float lit=.74+.27*dot(n,vec3(-.42,.83,.35));
    vec3 base=color.rgb*lit*vec3(.68,.78,1.);

    vec2 p=world.xz;
    if(material==2.||material==10.){
      float grain=sin(102.*fiber.y+sin(fiber.x*9.)+grainSeed+sin(18.*fiber.z));
      base*=.98+.073*grain;
    }
    if(material==4.||material==5.)base+=vec3(.45,.43,.4)*pow(max(0.,dot(n,normalize(V+vec3(-.55,.82,.44)))),30.);
    if(material==3. && world.y>.21){
      float close=1.-smoothstep(3.,12.,distance(eye,world));
      base*=.97+.047*sin(211.*fiber.y)*cos(210.*fiber.x)*close+.065*cos(13.*local.x);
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
    vec3 pool=texture(lights,p/192.+.5).rgb;
    float lane=pool.r*(1.-smoothstep(1.,4.7,world.y));
    float market=exp(-.036*(p.x+49.)*(p.x+49.))*smoothstep(-42.,-35.,p.y)*(1.-smoothstep(17.,22.,p.y));
    float home=exp(-length((p-vec2(11.,14.))*vec2(.16,.38)))+.67*exp(-length(p-vec2(14.,20.))*.41);
    float store=exp(-length((p-vec2(-51.,35.))*vec2(.156,.48)));
    float shopLight=(.4+.6*smoothstep(33.,35.,p.y))*(1.-smoothstep(41.,44.,p.y))*(1.-smoothstep(5.9,7.4,abs(p.x+51.)));
    float square=1.-smoothstep(10.,17.,abs(p.x+49.));
    float hall=square*(1.-smoothstep(-51.,-43.,p.y))*smoothstep(-74.,-72.,p.y);
    float light=hall*.68+lane*.96+market*.69+home+store*.7+.72*shopLight;
    base*=mix(vec3(1.),vec3(.48,.55,.72),night);
    if(p.x>76.&&p.x<91.&&world.y< -2.7&&material==4.){
      float flow=seconds*.62;
      float wave=.53*sin(p.y*8.3+cos(3.*p.x+flow)+flow*1.7)+.54*sin(p.y*13.-p.x+flow);
      wave+=.38*cos(p.x*5.+p.y*3.+sin(p.y*11.+flow))+.36*sin(p.y*35.-p.x*2.7+flow);
      float reed=sin(p.x*3.1+sin(p.y*.69)+wave*1.28);
      float lamp=pow(max(0.,cos(3.14159*(p.x-75.)+.57*wave)),10.)*exp(-.17*abs(p.y+3.));
      lamp+=.92*pow(max(0.,cos(1.0472*(p.x-74.5)+.49*wave)),8.)*exp(-.18*abs(abs(p.y-26.8)-6.));
      base=mix(vec3(.105,.235,.326),vec3(.055,.116,.211),night)+vec3(.018,.026,.038)*(wave+.37*reed);
      base+=vec3(.96,.72,.36)*lamp*.44;
      base*=.58+.42*smoothstep(4.,8.,abs(p.y-26.8));
      light=0.;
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
            if(abs(p.y-26.8)<4.22){
                float road=1.-smoothstep(1.71,2.21,abs(p.y-26.8));
                float grain=fract(sin(dot(floor(p*82.),vec2(45.353,1.456)))*17375.37);
                base*=1.+road*(.082*grain-.057+.022*sin(p.y*24.));
                for(int k=0;k<4;k++){
                    vec4 car=headlamps[k];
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
    if((material>=32.&&material<64.)||material>=96.){
      vec2 uv=vec2(local.x+.5,.5-local.y);
      float k=material-(material>=96.?64.:32.);
      uv=(vec2(mod(k,4.),floor(k/4.))+clamp(uv,.006,.994))/vec2(4.,16.);
      base=texture(shop,uv).rgb;

    }
    if((material!=1. && material<21.) || material==26.){
        vec4 irradiance=probe(world+n*(house_grid?.19:.45));
        float sky=irradiance.a;
        float occlusion=1.-sky;
        vec3 cool=mix(vec3(.82,.91,1.),vec3(.62,.77,1.),night);
        // 开阔雪地返蓝，檐下与墙角收暗。室内透窗保留少量冷色。
        base*=1.-occlusion*mix(.25,.16,night);
        base+=color.rgb*cool*(.045+.075*max(0.,-n.y))*sky;
        base+=irradiance.rgb*(.29+color.rgb*.7)*mix(.54,.81,night);
        if(house_grid){
            vec2 edge=min(p,vec2(20.,14.)-p);
            float edge_light=exp(-.71*max(.0,min(edge.x,edge.y)));
            float hearth=exp(-.32*distance(p,world.y<4.?vec2(6.,5.):vec2(12.,5.)));
            base+=color.rgb*(vec3(.25,.129,.046)*hearth+cool*.13*edge_light);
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
    if(material==1.) ALBEDO*=1.38;
}
