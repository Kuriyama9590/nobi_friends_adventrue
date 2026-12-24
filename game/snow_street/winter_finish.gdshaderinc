// 以米为单位取样，纹理跟着构件走。光斑按窗洞尺寸投到室内，移镜时保持在原处。
float winter_strip(float u,float h,float pen){
    return 1.-smoothstep(h-pen,h+pen,abs(u));
}

float window_light(vec3 at,vec3 sun){
    bool up=at.y>3.99;
    float dz=at.z-(up?1.122:.056);
    if(dz<0. || dz>5.6 || sun.z>-.24)return 0.;
    // 北墙：下层六米的通透推拉门，上层卧室、游戏室和浴室的木格窗。
    vec2 xy=at.xy+sun.xy*(dz/-sun.z);
    float pen=.027+.036*dz;
    if(!up){
        vec2 p=xy-vec2(6.,1.79);
        float area=winter_strip(p.y,1.32,pen)*winter_strip(p.x,2.736,pen);
        float side=smoothstep(1.85,2.3,abs(p.x));
        float rail=winter_strip(abs(p.x)-2.049,.056,pen);
        float fret=winter_strip(mod(p.y+.1675,.335)-.1675,.044,pen);
        return area*(1.-.69*rail)*(1.-.47*side*fret);
    }
    float center=xy.x<9.5?6.:xy.x<15.5?13.:18.;
    float span=center>16.?1.73:3.24;
    vec2 p=xy-vec2(center,5.996);
    float area=winter_strip(p.x,span*.5,pen)*winter_strip(p.y,.76,pen);
    vec2 grid=vec2(span,.76*2.)*.25;
    vec2 bar=mod(p+.5*grid,grid)-.5*grid;
    return area*(1.-.75*winter_strip(bar.x,.045,pen))*(1.-.6*winter_strip(bar.y,.034,pen));
}

// 木节位置与每块板的长轴独立。细纤维和板边在远处逐步交给大色块。
float winter_wood(vec3 q,float seed,vec3 edge_m){
    float across=q.y+.79*q.z;
    float along=q.x;
    float ud=fract(seed*.147);
    float vd=fract(seed*.263);
    float w=max(fwidth(across),.00035);
    float detail=1.-smoothstep(.006,.032,w);
    vec2 d=vec2(.43*(mod(along+ud*2.4,2.4)-1.2),across+(vd-.5)*.41);
    float knot=smoothstep(.49,.76,fract(seed*.478))*exp(-dot(d,d)*94.);
    float grain=across+.013*(winter_noise(vec2(along*1.7+ud*13.,across*6.+vd))-.5)
        +.0023*sin(along*4.36+seed)+.066*d.y*knot*6.;
    float early=sin(grain*69.+sin(along*2.65+seed)*.277+seed);
    float late=sin(168.*grain+1.13*early+seed);
    float fleck=winter_noise(vec2(along*3.+seed*.245,grain*116.))-.5;
    float swirls=cos(length(d)*245.);
    float rings=knot*(.053*swirls-.23*exp(-dot(d,d)*288.));
    // 第二小的距离才是板边，排除当前面本身。不改变圆柱和布面的轮廓。
    float bevel=max(min(edge_m.x,edge_m.y),min(edge_m.z,max(edge_m.x,edge_m.y)));
    float rim=(1.-smoothstep(.0,.012,max(0.,bevel)))*step(.0,bevel);
    return (early*.043+.054*fleck)*(1.-smoothstep(.019,.061,w))
         +detail*(.026*late+.045*fleck+rings-.139*rim)+.022*(vd-.5);
}

vec3 winter_paving(vec2 p){
    vec2 coords=p*vec2(.93,1.8);
    vec2 fw=max(fwidth(coords),vec2(.001));
    coords.x+=.5*mod(floor(coords.y),2.);
    vec2 tile=fract(coords);
    vec2 b=min(tile,1.-tile);
    float mortar=min(smoothstep(.001,.009+fw.x,b.x),smoothstep(.003,.017+fw.y,b.y));
    float groove=(1.-mortar)*(1.-smoothstep(.018,.12,max(fw.x,fw.y)));
    float rim=(1.-smoothstep(.008,.025+fw.x,tile.x))+(1.-smoothstep(.013,.045+fw.y,tile.y));
    float tint=winter_hash(floor(coords))-.5;
    float pores=winter_noise(p*38.)-.5;
    float mica=(winter_noise(p*6.7)-.5)*.079;
    float texture_value=mica+.105*pores*(1.-smoothstep(.013,.038,fw.y))+.088*tint;
    return vec3(.99+texture_value-.215*groove+.062*rim*mortar)+vec3(.029,.009,-.026)*tint;
}

// 雪夜从屋外看进去。按玻璃的真实尺寸沿窗边留暗角，窗帘在玻璃后，不跟着相机滑动。
vec3 winter_glow(vec3 glass,vec2 uv,vec2 span,vec3 n,vec3 view_dir,float seed,float dusk){
    float turn=abs(dot(n,view_dir));
    float axis=abs(n.x)>.64?view_dir.z:view_dir.x;
    vec2 behind=uv-vec2(axis,view_dir.y)*.112/max(.46,turn)/span;
    float slope=.5+.5*sin(seed*.57);
    float fold=sin((behind.x*span.x)*32.+seed);
    float hem=smoothstep(.223,.341,abs(behind.x)+.096*behind.y-.057*fold);
    float thin=1.-smoothstep(.0,.082,min(.5-abs(uv.x),.5-abs(uv.y)));
    vec2 offset=behind-vec2((slope-.5)*.36,.076);
    float light=exp(-dot(offset*vec2(2.6,2.08),offset*vec2(2.6,2.08)));
    float drape=hem*(.76+.24*fold);
    float pieces=1.-smoothstep(-.38,-.27,behind.y+.056*sin(behind.x*25.+seed));
    vec3 inside=glass*vec3(1.,.929,.889)*(.69+.18*slope+.345*light);
    inside*=1.-.262*drape-.156*thin-.212*pieces;
    vec3 reflected=mix(vec3(.458,.585,.742),vec3(.149,.252,.417),dusk);
    float sky=smoothstep(-.3,.1,uv.y-.223*axis+.084*fold);
    vec3 pane=mix(inside,reflected,(.184+.214*sky+.42*pow(1.-turn,3.))*(1.-dusk*.77));
    return pane+vec3(.082,.079,.077)*thin+.085*light;
}

// 街坊店的两扇西窗对应 snow_shops 的 West，窗心在 3.70 ± 1.788 米处。
float shop_bars(vec3 pos){
    float x=pos.x-.23;
    if(x<.0 || x>4.28)return 0.;
    vec2 uv=pos.zy+vec2(.369,.774)*x;
    float bar=abs(uv.x-3.7)-1.788;
    float pen=.024+x*.031;
    float open_window=winter_strip(bar,1.268,pen)*winter_strip(uv.y-1.98,.701,pen);
    float upright=winter_strip(mod(bar+.32832,.65664)-.32832,.041,pen);
    float beam=winter_strip(uv.y-2.24,.043,pen);
    return open_window*(1.-.76*upright)*(1.-.67*beam);
}

// 光源在镇子里的真实位置。软半径用于纸灯笼、台灯与树上小灯的暖色反照。
float winter_bounce(vec3 delta,vec3 n,float falloff){
    float d2=dot(delta,delta);
    float facing=clamp(dot(delta,n)*inversesqrt(.049+d2),0.,1.);
    float drop=1.+falloff*d2;
    return (.294+.706*facing)/(drop*drop);
}

vec3 northern_stall(vec3 w,vec3 n,vec3 paint,float dusk){
    if(w.y>3.84 || w.y<-.02)return vec3(0.);
    // 局部 u 朝店面的右边，v 从窗格指向外墙。与 snow_north.js shop09 的六栋店对齐。
    float u=0.,v=0.,width=0.;
    vec3 face=n;
    if(abs(w.z+46.5)<3.43){
        float x=w.x;
        float at=x< -12. ? -25. : (x<10.? -1. : (x<34.?21.5:47.));
        u=x-at;
        v=w.z+46.5;
        width=at<1.?8.:(at<35.?7.:10.);
    }else if(abs(w.x+21.)<3.43 && abs(w.z+19.)<4.1){
        u=-w.z-19.;
        v=w.x+21.;
        width=7.;
        face=vec3(-n.z,n.y,n.x);
    }else if(abs(w.x-41.)<3.43 && abs(w.z+17.5)<4.1){
        u=w.z+17.5;
        v=41.-w.x;
        width=7.;
        face=vec3(n.z,n.y,-n.x);
    }else return vec3(0.);
    float edge=abs(u)-width*.5;
    if(edge>.42 || v< -1.18)return vec3(0.);
    vec3 nearest=vec3(width*.429*sign(u)-u,(u<0.?2.67:2.154)-w.y,.379-v);
    float lantern=winter_bounce(nearest,face,.956);
    float under=winter_bounce(vec3(clamp(u,-width*.5+.27,width*.5-.27)-u,2.868-w.y,-.339-v),face,.544);
    float foot=exp(-.738*abs(v-.308)-.58*abs(w.y));
    vec3 glow=vec3(1.,.534,.198)*(lantern*.556+foot*.115)+vec3(1.,.693,.363)*under*.373;
    float shield=(1.-smoothstep(.028,.422,edge))*smoothstep(-1.185,-.872,v);
    return glow*(.34+.68*paint)*shield*(.754+.494*dusk);
}
