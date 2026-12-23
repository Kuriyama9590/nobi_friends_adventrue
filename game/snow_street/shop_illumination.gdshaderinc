// 每个房间只上传一张本地光场。RGBA 分别是顶部可见度、窗光、灯具漫反射和表面可见度。
uniform sampler3D shop_grid : filter_linear, repeat_disable;
uniform bool baked_shop=false;
uniform vec4 merchant=vec4(9.5,0.,.5,0.);
uniform vec4 merchandise[3];
uniform float work_lights=1.;

float snow_hash(vec2 p){
    vec3 q=fract(vec3(p.xyx)*vec3(.1031,.11369,.13787));
    q+=dot(q,q.yzx+19.19);
    return fract((q.x+q.y)*q.z);
}

// 透过分格窗看到的远近雪松与灯窗。层间视差随眼位变化，霜附着在玻璃上。
vec3 winter_pane(vec3 at,vec3 n,vec3 V,float dusk,float clock){
    vec3 tangent=cross(n,vec3(0.,1.,0.));
    float seed=merchant.w*3.91;
    vec2 uv=vec2(dot(at,tangent)+seed,at.y);
    vec2 slant=clamp(vec2(dot(V,tangent),V.y)/max(.21,abs(dot(n,V))),-1.3,1.3);
    vec2 faraway=uv-slant*.82;
    float top=smoothstep(1.1,2.8,faraway.y);
    vec3 sky=mix(vec3(.92,.892,.798),vec3(.51,.735,.941),top);
    vec3 back=mix(sky,mix(vec3(.22,.327,.515),vec3(.066,.133,.298),top),dusk);
    float roof=1.53+.07*sin(faraway.x*4.1)+.08*sin(faraway.x*1.85);
    back=mix(back,mix(vec3(.675,.794,.88),vec3(.207,.273,.384),dusk),1.-smoothstep(roof-.03,roof+.03,faraway.y));
    vec2 near_uv=uv-slant*.287;
    float id=floor(near_uv.x/.83);
    float tree=snow_hash(vec2(id,.5));
    float x=abs(fract(near_uv.x/.83)-.5);
    float h=(near_uv.y-1.22)/(.65+tree*.7);
    float bough=x+.41*h-.421+.12*fract(h*3.9);
    float mask=(1.-smoothstep(-.026,.038,bough))*step(0.,h)*step(h,1.)*step(.26,tree);
    vec3 pine=mix(vec3(.32,.525,.529),vec3(.109,.225,.295),dusk);
    pine+=vec3(.32,.31,.337)*(1.-.47*dusk)*smoothstep(.49,.78,fract(h*3.9));
    back=mix(back,pine,.89*mask);
    vec2 lamp=vec2(fract(near_uv.x*1.92)-.5,(near_uv.y-1.411)*1.97);
    float bell=snow_hash(vec2(floor(near_uv.x*1.92),3.));
    back+=vec3(.64,.371,.146)*(.36+.64*dusk)*exp(-dot(lamp,lamp)*29.)*step(.63,bell);
    vec2 v=near_uv*vec2(6.,4.)+vec2(-.51,1.41)*clock;
    vec2 p=fract(v)-vec2(.28+.51*snow_hash(floor(v)),.57);
    float flake=1.-smoothstep(.018,.081+fwidth(v.x)*.24,length(p));
    back+=vec3(.387,.411,.454)*flake*step(.6,snow_hash(floor(v)+.7));
    float frost=1.-smoothstep(1.224,1.523,at.y+.11*snow_hash(floor(uv*67.)));
    return mix(back,vec3(.767,.821,.891),frost*(.62-.31*dusk))+.051*vec3(1.,.86,.64)*work_lights;
}

vec3 room_light(vec3 surface,vec3 pos,vec3 n,vec3 V,float tag,float dusk){
    vec3 sample_at=(pos+n*.102+vec3(.4,.1,.3)).xzy/vec3(12.8,8.,4.);
    vec4 probes=baked_shop?textureLod(shop_grid,clamp(sample_at,.002,.998),0.):vec4(.82,.15,.13,.97);
    vec2 p=pos.xz;
    float above=clamp(n.y,0.,1.);
    float edge=min(min(p.x,12.-p.x),min(p.y,7.4-p.y));
    float floor_mask=(1.-smoothstep(.078,.19,pos.y))*above;
    float rim=pow(max(0.,1.-abs(dot(n,V))),3.);
    float white=merchant.z;
    vec2 d=(p-vec2(merchant.x,1.57))*vec2(.475,.938);
    float counter=1./(1.+dot(d,d));
    float beam=counter*.92;
    float crease=0.;
    for(int j=0;j<3;j++){
        vec4 r=merchandise[j];
        if(r.z>0.){
            vec2 delta=abs(p-r.xy);
            vec2 off=max(vec2(0.),delta-r.zw);
            crease=max(crease,exp(-dot(off,off)*9.));
            float z=dot(delta/(r.zw+vec2(.4,.61)),delta/(r.zw+vec2(.4,.61)));
            beam=max(beam,.91/(1.+z*1.29));
        }
    }
    if(merchant.y>0.){
        vec2 seats=(p-vec2(merchant.y,4.62))*vec2(.73,1.04);
        beam=max(beam,1.04/(1.+dot(seats,seats)));
    }
    float lift=probes.r;
    float bounce=probes.b;
    float opening=work_lights;
    float shade=clamp(.62+.46*probes.a,.63,1.);
    shade*=1.-.24*crease*floor_mask;
    shade*=.90+.10*smoothstep(0.,.566,max(edge,pos.y*.37));
    vec3 task=mix(vec3(1.,.778,.56),vec3(.997,.935,.852),white);
    vec3 sky=mix(vec3(.812,.943,1.),vec3(.434,.598,1.),dusk);
    vec3 ambient=mix(vec3(.694,.682,.676),vec3(.706,.670,.634),dusk);
    ambient*=.81+.13*n.y+.16*lift;
    float from_side=.62+.38*max(max(-n.x*sign(p.x-6.),n.z),above);
    vec3 window=sky*probes.g*from_side*mix(.659,.418,dusk);
    vec3 L=normalize(vec3(clamp(merchant.x-p.x,-1.22,1.22),2.73-pos.y,1.84-p.y));
    float counter_light=(.51+.49*max(0.,dot(n,L)))*counter;
    float pool=.166+.174*lift+.316*beam*(.46+.54*lift)+.338*bounce+.185*counter_light;
    pool*=.87+.19*above+.049*n.z;
    vec3 bulb=task*pool*opening*(1.+.206*dusk);
    vec3 warm_floor=vec3(.189,.111,.07)*opening*(.62-.35*n.y);
    vec3 tone=surface*(ambient+bulb+window+warm_floor);
    tone+=vec3(.042,.032,.022)*(.52+.48*lift);
    tone+=vec3(.079,.049,.034)*(beam*opening+bounce*.68)*(.41+.59*above);
    tone+=sky*probes.g*(.073+.112*rim);
    tone+=task*pow(max(0.,dot(n,normalize(V+L))),18.)*opening*beam*(tag==2.?.084:.028);
    if(tag==5.||tag==4.){
        tone+=mix(sky,task,.64)*(.156*rim+.096*abs(n.y))*opening;
    }
    if(tag>=21.&&tag<=25.||tag>=64.&&tag<96.){
        // 柜员的面部笔触不能被柜台的地面阴影或釉面反光覆盖。
        return surface*mix(vec3(.886,.922,.961),vec3(1.048,.978,.892),work_lights)+.036*rim;
    }
    // 高光保留颜色。压住瓷面、黄铜表盘和白手套的过曝。
    // 奶白的墙砖与台面比木头反光强，保留明暗和釉色。
    float porcelain=smoothstep(.38,.79,min(surface.r,min(surface.g,surface.b)));
    tone=max(vec3(.008),tone*shade*(1.-.142*porcelain));
    float peak=max(tone.r,max(tone.g,tone.b));
    float rolloff=max(.0,peak-.72);
    return tone*((peak-rolloff+rolloff/(1.+3.75*rolloff))/max(.001,peak));
}
