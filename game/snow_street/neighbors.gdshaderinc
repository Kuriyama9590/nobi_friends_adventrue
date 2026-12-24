// 将同一街坊的脸纹、眼睛、鼻尖与毛色绑在头部，眨眼错峰。沿用原图集的六种口鼻。
uniform float rattle_talk=0.;

float brush(vec2 uv, vec2 center, vec2 radius) {
    float d=length((uv-center)/radius);
    return 1.-smoothstep(.88,1.05,d);
}

// 六位新街坊的脸谱。局部坐标用原脸型的半径，眼神、前额花斑和笑口不会游离到耳朵或后脑。
float nib(vec2 p,vec2 a,vec2 b,float radius) {
    vec2 v=b-a;
    float d=length(p-a-v*clamp(dot(p-a,v)/dot(v,v),0.,1.));
    return 1.-smoothstep(radius-.005,radius+.005,d);
}

vec3 winter_friend(vec3 coat,vec3 q,float id,float kind,float elapsed) {
    vec3 ivory=vec3(1.,.941,.844);
    vec3 coffee=vec3(.278,.142,.13);
    vec2 p=vec2(abs(q.x),q.y);
    float seed=mod(floor(id*1.726),5.);
    float front=smoothstep(.025,.35,q.z);
    float spacing=.326;
    float scale_eye=1.;
    float wink=mod(elapsed+id*1.23,3.83+.272*seed);
    float blush=.38;
    vec3 face=coat;
    if(kind==6.) { // 刺猬，奶油色两瓣额头
        float crown=.295+.183*sin(4.65*p.x+.04*seed)-.51*p.x*p.x;
        float beard=mix(1.,smoothstep(.63,.71,p.x+.14*p.y),.97);
        float heart=1.-max(smoothstep(crown-.024,crown+.002,p.y),beard);
        face=mix(face,ivory,heart);
        spacing=.291;
        scale_eye=.91;
        blush=.67;
    }else if(kind==7.) { // 绵羊，面颊与前额的绒毛分区
        face=mix(face,ivory,.51*brush(p,vec2(0.,-.143),vec2(.284,.178)));
        spacing=.289;
        scale_eye=.904;
        blush=.56;
    }else if(kind==8.) { // 浣熊，沿着脸颊向后收的深眼圈
        float lower=-.16+.061*cos(7.4*p.x)+.27*p.x*p.x;
        face=mix(coat,ivory,1.-smoothstep(lower-.03,lower,p.y));
        vec2 band=p-vec2(.331,.012);
        band.y-=band.x*.31;
        face=mix(face,ivory,.93*brush(band,vec2(.018,.079),vec2(.368,.25)));
        face=mix(face,vec3(.251,.196,.202),brush(band,vec2(.018,-.005),vec2(.326,.191+.01*seed)));
        float bridge=1.-smoothstep(.038,.055,p.x-.33*max(0.,p.y-.048));
        face=mix(face,coat,.98*bridge*smoothstep(-.092,.04,p.y));
        scale_eye=1.12;
        spacing=.348;
        coffee=vec3(.082,.053,.079);
    }else if(kind==9.) { // 企鹅，白脸接白肚皮，喙由侧面也可见
        float temple=.265+.131*sin(6.4*p.x)-.79*p.x*p.x;
        face=mix(face,vec3(.979,.971,.925),1.-smoothstep(temple-.022,temple+.007,p.y));
        spacing=.314;
        coffee=vec3(.12,.128,.173);
        blush=.625;
    }else if(kind==10.) { // 水獭，浅色鼓鼓的嘴边和胡茬
        float jaw=-.26+.23*p.x*p.x+.035*cos(11.*p.x);
        face=mix(face,ivory,.83*(1.-smoothstep(jaw-.013,jaw+.01,p.y)));
        face=mix(face,ivory,brush(p,vec2(.113,-.136),vec2(.193,.146)));
        float fleck=max(brush(p,vec2(.149,-.129),vec2(.014)),max(brush(p,vec2(.201,-.163),vec2(.015)),brush(p,vec2(.132,-.2),vec2(.013))));
        face=mix(face,coffee,.62*fleck);
        float w=max(nib(p,vec2(.23,-.139),vec2(.454,-.11),.009),nib(p,vec2(.239,-.187),vec2(.42,-.217),.008));
        face=mix(face,coffee,w*.83);
        spacing=.372;
        scale_eye=.893;
    }else { // 梅花鹿的白斑留在面颊靠耳根处
        float speck=max(brush(p,vec2(.498,.151),vec2(.036,.029)),brush(p,vec2(.585,.205),vec2(.047,.034)));
        speck=max(speck,brush(p,vec2(.569,.087),vec2(.03)));
        face=mix(face,ivory,speck);
        face=mix(face,ivory,brush(p,vec2(0.,-.141),vec2(.231,.165)));
        spacing=.335;
        scale_eye=1.114;
        blush=.28;
    }
    if(front<.005)return coat;
    float cheek=brush(p,vec2(.508,-.156),vec2(.101,.049));
    face=mix(face,vec3(.996,.561,.482),blush*cheek);
    vec2 e=vec2(spacing+(seed-2.)*.008,.01+.008*(seed-2.));
    if(wink<.133 || mod(id,13.)==7.) {
        vec2 k=p-e;
        k.y+=5.6*k.x*k.x-.017;
        face=mix(face,coffee,nib(k,vec2(-.069,0.),vec2(.069,0.),.021));
    }else{
        vec2 ro=vec2(.073,.089)*scale_eye;
        if(kind==8.)face=mix(face,vec3(.801,.618,.457),.74*brush(p,e,ro*1.132));
        float iris=brush(p,e,ro);
        float tint=clamp(.40-.57*(p.y-e.y)/ro.y,.0,1.);
        vec3 eye_color=mix(coffee*.54,coffee*1.34+vec3(.092,.03,.021),tint);
        face=mix(face,eye_color,iris);
        face=mix(face,coffee*.49,brush(p,e+vec2(.0,.014),ro*.71));
        vec2 look=vec2(sign(q.x)*.018,.028)*scale_eye;
        face=mix(face,vec3(1.,.987,.898),brush(p,e+look,vec2(.022)*scale_eye));
        face=mix(face,vec3(.934,.731,.551),.74*brush(p,e-look,vec2(.011)));
        if(kind==11.)face=mix(face,coffee,nib(p,e+vec2(.056,.047),e+vec2(.108,.081),.013));
        if(kind==7. || kind==10.)face=mix(face,coffee,.8*nib(p,e+vec2(-.023,.161),e+vec2(.04,.153),.015));
    }
    if(kind!=9.) {
        vec2 nose=vec2(0.,-.081);
        vec2 rad=kind==7.?vec2(.052,.034):vec2(.083,.053);
        if(kind==11.||kind==6.)rad=vec2(.091,.058);
        face=mix(face,coffee*(.79+.35*clamp(.5+8.*(q.y+.083),0.,1.)),brush(p,nose,rad));
        face=mix(face,vec3(.95,.834,.702),.73*brush(q.xy,vec2(-.022,-.06),vec2(.016,.009)));
        vec2 smile=p-vec2(.043,-.183);
        smile.y-=8.4*smile.x*smile.x;
        float lip=nib(smile,vec2(-.042,0.),vec2(.047,0.),.014);
        if(kind==7.||kind==10.)lip=max(lip,nib(p,nose+vec2(0.,-.02),vec2(0.,-.171),.012));
        else lip=nib(vec2(p.x,p.y-4.48*p.x*p.x),vec2(.0,-.197),vec2(.091,-.197),.015);
        if(seed==2.||seed==4.) {
            float laugh=brush(p,vec2(0.,-.202),vec2(.084,.056))*(1.-smoothstep(-.19,-.178,p.y));
            face=mix(face,coffee,laugh);
            face=mix(face,vec3(.972,.539,.494),brush(p,vec2(0.,-.255),vec2(.052,.027))*laugh);
        }else face=mix(face,coffee,lip);
    }
    return mix(coat,face,front);
}

vec3 neighbor_face(vec3 fur,vec3 q,float id,float kind,float elapsed) {
    if(kind>=6.)return winter_friend(fur,q,id,kind,elapsed);
    vec3 cream=vec3(1.,.965,.903);
    vec3 cocoa=vec3(.284,.15,.14);
    float front=smoothstep(.03,.25,q.z);
    float x=abs(q.x);
    float hat=mod(id*7.+floor(id*.14)*5.,11.);
    float eye=mod(id*3.+floor(id*.16)*2.,7.);
    float turn=mod(id,2.)*2.-1.;
    if(kind==1.||kind==5.) {
        float chin=-.18+.37*x*x+.065*cos(x*7.)+.009*hat;
        fur=mix(fur,cream,1.-smoothstep(chin-.023,chin+.013,q.y));
    }
    if(kind==2.) {
        float angle=q.x*turn+.09*(eye-3.);
        float band=.16+max(0.,q.y)*(.47+.05*hat);
        float spot=smoothstep(.54,.58,length(vec2(angle*.69,q.y+q.z*.49-.23)));
        vec3 russet=hat<3.?vec3(.97,.625,.304):mix(vec3(.645,.32,.19),vec3(.63,.557,.48),eye/6.);
        fur=mix(fur,angle>0.?russet:mix(cocoa,vec3(.375,.366,.401),.1*hat),
            (1.-spot)*smoothstep(.08,.11,q.y+.34*x)*smoothstep(.02,.05,abs(angle)+band-.53));
        if(eye==2.||eye==5.) {
            float slash=abs(abs(angle)-.206)+.044*cos(q.y*13.);
            fur*=1.-.23*(1.-smoothstep(.022,.054,slash))*smoothstep(.19,.34,q.y);
        }
    }
    if(kind==5.) {
        float stripe=min(x,abs(x-.18-.008*hat));
        fur=mix(fur,cocoa,.78*smoothstep(.031,.055,.1-stripe)*smoothstep(.11,.26,q.y+.19-abs(q.z+.34)*.42));
    }
    if(front<=.001)return fur;
    vec2 p=vec2(q.x*turn,q.y);
    if(kind==4.||kind==0.||kind==1.) {
        if(hat==2.||hat==4.||hat==6.||hat==9.) {
            float patch=brush(p,vec2(-.385,.132),vec2(.226+.008*eye,.306));
            fur=mix(fur,hat==4.||hat==2.?cream:fur*vec3(.68,.56,.53),patch*.72*front);
        }else if(hat==3.||hat==7.||hat==10.) {
            float blaze=brush(p,vec2(.0,.218),vec2(.092+.012*eye,.386));
            fur=mix(fur,cream,.75*blaze*front);
        }
    }
    float period=3.63+.127*kind+.038*eye;
    bool blink=mod(elapsed+id*1.39,period)<.148;
    float tile=kind+(blink?6.:0.);
    vec2 cell=vec2(mod(tile,3.),floor(tile/3.));
    vec2 face=q.xy;
    face.x*=.953+eye*.016;
    face.y+=.008*(eye-3.);
    // 吆喝时嘴角沿着原有弧线开合，只动嘴这一小块。
    if(id==52. && kind==0.) {
        float mouth=smoothstep(.125,.19,-face.y)*(1.-smoothstep(.105,.159,x));
        face.y+=(face.y+.19)*mouth*(.19-rattle_talk*.52);
    }
    vec4 ink=texture(portraits,(cell+clamp(vec2(face.x,-face.y)*.5+.5,.005,.995))/vec2(3.,4.));
    if(kind==3.) {
        ink.rgb=mix(ink.rgb,mix(vec3(.33,.192,.14),vec3(.213,.20,.263),hat*.1),.84*brush(vec2(abs(face.x),face.y),vec2(.327,.0),vec2(.235,.24))*smoothstep(.12,.20,ink.r)*(1.-smoothstep(.4,.61,ink.r)));
    }
    vec2 eye_uv=vec2(abs(face.x),face.y);
    if((kind==0.||kind==1.) && eye>2. && id!=52. && !blink) {
        float center=kind==0.?.34:.36;
        if(abs(eye_uv.x-center)<.148 && abs(face.y)<.121) {
            ink.a=brush(eye_uv,vec2(center,0.),vec2(.064+(eye-2.)*.004,.078+.003*hat));
            ink.rgb=mix(cocoa,cream,brush(face,vec2(sign(q.x)*center-.022,.035),vec2(.022)));
        }
    }
    if(kind==2. && ink.g>ink.r+.05 && ink.g>.4)
        ink.rgb=mix(vec3(.345,.741,.846),vec3(.908,.659,.351),eye/6.);
    fur=mix(fur,ink.rgb,front*ink.a);
    if(mod(hat,3.)==1.||id==52.) {
        float dot1=brush(eye_uv,vec2(.448,-.111),vec2(.016));
        float dot2=brush(eye_uv,vec2(.517,-.134),vec2(.019));
        float dot3=brush(eye_uv,vec2(.47,-.174),vec2(.014));
        fur=mix(fur,cocoa,front*.48*max(dot1,max(dot2,dot3)));
    }
    return fur;
}

// 短绒取样沿毛向弯曲。每个分区用原模型空间坐标，避免脸颊转动时纹理滑动。
vec3 comb_fur(vec3 coat,vec3 q,vec3 fiber,vec3 n,vec3 view_dir,float material,float species,
        float range_m,vec3 key,float seed) {
    bool face=material>=70.;
    float front=smoothstep(.33,.63,q.z);
    float detail=1.-smoothstep(2.9,9.,range_m);
    vec2 uv;
    float shadow=.0;
    if(face) {
        vec3 p=normalize(vec3(q.x/.83,(q.y-.07)/.65,q.z/.78));
        float y=clamp(p.y,-.999,.999);
        float azim=atan(p.x,p.z+.000003);
        // 根部向远离鼻尖的方向扇形展开。用整周期绕头，在后脑相接。
        uv=vec2(azim*.95492965+.117*sin(azim*2.)*y,asin(y)*.9423+.18*cos(azim*2.));
        shadow=(1.-smoothstep(-.5,-.28,q.y))*.112;
        if(species==7.)shadow+=.18*smoothstep(.217,.538,q.y);
        if(species==6.)shadow+=.122*smoothstep(.32,.622,q.y);
        if(species==8.)shadow+=.073*smoothstep(.39,.654,q.y);
    }else {
        uv=vec2(fiber.y+fiber.z*.786,fiber.x)*vec2(5.2,2.9)+fract(seed*.22);
        if(material==31.)uv=vec2(q.x+.56*q.z,q.y+.071*q.x)*2.22;
        if(material==30.)uv=vec2(q.x+q.z*.84,q.y)*4.1;
    }
    float theta=face?(.57*q.x*front):.0;
    mat2 comb=mat2(vec2(cos(theta),sin(theta)),vec2(-sin(theta),cos(theta)));
    uv=comb*uv;
    vec4 weave=texture(winter_surfaces,vec3(uv,14.))-.5;
    float tufts=(weave.r*.37+weave.g*.22);
    if(species==9.)tufts=weave.a*.246+weave.r*.24+weave.g*.088;
    if(species==10.)tufts*=.69;
    if(material==31.)tufts=(weave.b*.343+weave.r*.157);
    if(material==30.) {
        coat=mix(coat,vec3(.867,.649,.393),.77*smoothstep(.106,.156,q.y+weave.g*.017));
        shadow+=.21*(1.-smoothstep(.0,.085,q.y));
    }
    if(material==29.) {
        float weft=cos(375.*fiber.x+sin(164.*fiber.y)+.47*weave.g);
        float knit=sin(237.*(fiber.y+fiber.z)-.67*weft);
        tufts=.288*weave.b+.146*weave.r+.072*knit*weft*(1.-smoothstep(.005,.015,fwidth(fiber.x)));
    }
    // 将五官里的高光和笔触留下，太阳下只给绒面的暗部留反射光。
    float face_mask=face?front*(1.-smoothstep(.23,.372,abs(q.y)))*(1.-smoothstep(.36,.606,abs(q.x))):.0;
    float pen=1.-.79*face_mask;
    float slope=clamp(dot(n,key),-1.,1.);
    float mixlight=smoothstep(-.76,.78,slope);
    float fringe=pow(max(0.,1.-abs(dot(n,view_dir))),2.27);
    float bounce=smoothstep(.12,.89,dot(n,normalize(vec3(1.,.19,.42))));
    float fuzz=pow(max(0.,1.-abs(dot(n,view_dir))),3.75)*smoothstep(-.23,.86,slope);
    vec3 ambient=mix(vec3(.812,.778,.831),vec3(1.094,1.065,1.018),mixlight);
    ambient+=vec3(.094,.066,.047)*bounce;
    ambient+=vec3(.038,.012,.003)*max(0.,-n.y);
    vec3 color=coat*ambient*(1.-shadow+.84*tufts*pen*detail);
    color+=vec3(.213,.169,.109)*fuzz;
    color+=vec3(.041,.034,.022)*fringe;
    float outline=smoothstep(.385,.976,fringe);
    color=mix(color,vec3(.164,.102,.102),.40*outline);
    return color;
}
