// 一次采样取得平铺的切线坡度、底色细节和粗糙度。层号见 pack_snow_street.gd。
// 避免近看混凝土像羊毛，或相同木节在相邻木板的同一位置出现。
uniform sampler2DArray winter_surfaces : filter_linear_mipmap_anisotropic, repeat_enable;

float near_border(vec3 d) {
    return max(min(d.x,d.y),min(d.z,max(d.x,d.y)));
}

void winter_detail(vec3 pos,vec3 xyz,vec3 lengthwise,vec3 size_m,float seed,float k,
        vec3 V,vec3 key,float dusk,float range_m,inout vec3 n,inout vec3 base) {
    vec3 axis=abs(n);
    bool horizontal=axis.y>.68;
    vec2 sheet=horizontal?pos.xz:vec2(axis.x>axis.z?pos.z:-pos.x,pos.y);
    vec2 off=fract(vec2(.04171,.3157)*seed);
    float reach=1.-smoothstep(11.,31.,range_m);
    vec2 uv=sheet*.69;
    float scale=.71;
    float bump=.51;
    if(k==2.||k==14.){
        uv=vec2(lengthwise.x,lengthwise.y+.79*lengthwise.z)*vec2(.46,1.17)+off;
        scale=k==2.?1.05:.62;
        bump=k==2.?.53:.33;
    }else if(k==3.){
        uv=vec2(sheet.x*1.26,pos.y*.596)+off;
        scale=.94;
        bump=.87;
    }else if(k==4.||k==11.){
        uv=sheet*(k==4.?.78:.48)+off;
        bump=.84;
        scale=1.17;
    }else if(k==5.||k==6.){
        uv=sheet*(k==6.?vec2(.608,.648):vec2(.674,.731));
        if(k==5.)uv+=off;
        bump=k==6.?.77:.56;
        scale=k==6.?1.18:.918;
    }else if(k==7.){
        uv=sheet*1.077+off;
        scale=.79;
        bump=.53;
    }else if(k==8.){
        uv=sheet*.46;
        bump=.37;
        scale=.514;
    }else if(k==9.){
        uv=sheet*3.69+off;
        scale=.98;
        bump=.49;
    }else if(k==10.){
        uv=sheet*.88;
        bump=.5;
        scale=1.1;
    }else if(k==12.){
        uv=sheet*1.35+off;
        scale=.93;
    }else if(k==13.){
        uv=sheet*.85+off;
        scale=.89;
    }
    vec4 chip=texture(winter_surfaces,vec3(uv,k-1.));
    vec2 slope=chip.rg*2.-1.;
    float tone=chip.b-.5;
    float rough=chip.a;
    vec3 geom=n;
    // 依屏幕微分恢复 UV 对应的两条切线。斜着砌的河岸、横放的栅栏木都用自己的轴。
    vec3 dpdx=dFdx(pos),dpdy=dFdy(pos);
    vec2 a=dFdx(uv),b=dFdy(uv);
    vec3 u=dpdx*b.y-dpdy*a.y;
    vec3 v=dpdy*a.x-dpdx*b.x;
    float parity=sign(a.x*b.y-a.y*b.x);
    vec3 d=(u*inversesqrt(max(1e-14,dot(u,u)))*slope.x+
            v*inversesqrt(max(1e-14,dot(v,v)))*slope.y)*parity;
    n=normalize(geom+(d-geom*dot(d,geom))*bump*reach);
    float flank=clamp(dot(n-geom,key),-.44,.46);
    float lightness=(tone*scale+flank*.394)*reach;
    float border=near_border((.5-abs(xyz))*size_m);
    float grad=clamp(fwidth(border),.0008,.026);
    float shade=0.;
    if(k==2.){
        lightness+=.024*(off.y-.5);
        shade=.128*(1.-smoothstep(.001,.009+grad,border))*step(-.0001,border);
        if(horizontal && size_m.y<.119 && min(size_m.x,size_m.z)>.144){
            // 地板边缘的漆先看得见磨痕。沿长边一线亮，拼板间保留阴影。
            float rubbed=1.-smoothstep(.006,.039+grad,border);
            rough+=.172*rubbed;
            lightness+=.028*rubbed;
        }
    }else if(k==4.||k==11.){
        // 雪下的黄杨、冷杉都保留深色内层，叶尖偏黄绿。
        float top=clamp(.47+.53*geom.y+.66*tone,0.,1.);
        base*=mix(vec3(.68,.75,.82),vec3(1.32,1.25,1.11),top);
        base+=vec3(.026,.037,.002)*smoothstep(.051,.18,tone)*top;
    }else if(k==5.||k==6.||k==1.){
        // 靠地石基的融雪水、墙脚与灰泥返潮。高处仍保持浅色。
        float foot=1.-smoothstep(-.05,.39+tone*.36,pos.y);
        float wet=foot*(1.-smoothstep(.15,.65,geom.y))*(1.-smoothstep(.0,.91,rough));
        shade+=wet*.73;
        if(k==6.){
            float moss=(1.-smoothstep(.06,.66,pos.y))*(.19+.44*smoothstep(.032,.141,tone));
            base=mix(base,base*vec3(.708,.846,.589),moss);
            shade+=.103*(1.-smoothstep(.0,.128+grad,border));
        }
    }else if(k==7. && horizontal){
        // 实际铺砖的接缝和倒角。边缘的釉薄，缝里不反窗光。
        vec2 edge=(.5-abs(xyz.xz))*size_m.xz;
        float e=min(edge.x,edge.y);
        float fw=clamp(fwidth(e),.0005,.023);
        float gleam=smoothstep(.001,.008+fw,e)*(1.-smoothstep(.01,.022+fw,e));
        shade=.212*(1.-smoothstep(.001,.009+fw,e));
        lightness+=.053*gleam+.028*(off.y-.5);
        rough+=.548*(1.-smoothstep(.002,.014+fw,e));
        vec2 tilt=sign(xyz.xz)*(1.-smoothstep(vec2(.0),vec2(.017+fw),edge));
        n=normalize(n+vec3(tilt.x,0.,tilt.y)*.18);
        vec3 r=reflect(-V,n);
        // 瓷面反射的虚像用光线与实际窗带平面相交估算，视角改变时自然滑过砖面。
        float zplane=pos.y>3.8?1.06:.024;
        float t=(zplane-pos.z)/min(-.014,r.z);
        vec2 window=pos.xy+r.xy*t;
        vec2 delta=abs(window-vec2(pos.y>3.8?18.:6.,pos.y>3.8?5.996:1.75));
        vec2 bounds=pos.y>3.8?vec2(.847,.75):vec2(4.13,1.22);
        float patch=(1.-smoothstep(-.24,.37,max(delta.x-bounds.x,delta.y-bounds.y)))*step(.0,t)*smoothstep(.02,.35,-r.z);
        base+=vec3(.137,.17,.201)*patch*(1.-rough)*(.86-.46*dusk);
    }
    base*=max(.34,1.+lightness-shade*reach);
    // 亮面靠视角而动，粗陶和落雪只保留散射，不给整张图套同一种反光。
    float wetness=max(.0,.78-rough);
    vec3 h=normalize(key+V);
    float fres=1.-clamp(dot(n,V),.0,1.);
    float sparkle=pow(max(.0,dot(n,h)),mix(8.,92.,1.-rough));
    base+=vec3(1.,.955,.9)*(.285*sparkle+.128*fres*fres)*wetness*reach;
}
