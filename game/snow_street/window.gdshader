shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform sampler2D upper_pair : source_color, filter_linear, repeat_disable;
uniform vec4 upper_crop = vec4(0.);
uniform sampler2D street_people : source_color, filter_linear, repeat_disable;
uniform vec4 street_crop = vec4(0.);
uniform vec3 anchor;
uniform vec3 outward;
uniform int tile;
uniform sampler2D portraits : source_color, filter_linear, repeat_disable;
uniform bool show_friends = false;
uniform bool storefront = false;
uniform bool entrance = false;
uniform float after_dark;
varying vec3 point;
varying vec2 quad_xy;
varying vec2 quad_half;

float win_hash(vec2 p){
    vec3 p3=fract(p.xyx*.1031);
    p3+=dot(p3,p3.yzx+33.33);
    return fract((p3.x+p3.y)*p3.z);
}
float win_noise(vec2 p){
    vec2 i=floor(p);
    vec2 f=fract(p);
    vec2 u=f*f*(3.-2.*f);
    return mix(mix(win_hash(i),win_hash(i+vec2(1.,0.)),u.x),mix(win_hash(i+vec2(0.,1.)),win_hash(i+vec2(1.,1.)),u.x),u.y);
}
float win_fbm3(vec2 p){
    float s=0.,a=.5,norm=0.;
    mat2 r=mat2(vec2(.8,.6),vec2(-.6,.8));
    for(int i=0;i<3;i++){
        s+=a*win_noise(p);
        norm+=a;
        p=r*p*2.03+vec2(5.2,1.3);
        a*=.5;
    }
    return s/max(norm,.001);
}

void vertex(){
    point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    quad_xy=VERTEX.xy;
    // QuadMesh 四个角的绝对坐标同为半宽半高，插值后仍是常量尺寸。
    quad_half=abs(VERTEX.xy);
}
void fragment(){
    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 ray=normalize(point-eye);
    vec3 side=cross(outward,vec3(0.,1.,0.));
    float facing=max(.0,dot(ray,outward));
    // 按远景平面重投影，滑动相机时近处窗棂和远景分开运动。
    vec3 offset=point-anchor;
    vec2 edge_pair=max(quad_half-abs(quad_xy),vec2(0.));
    float h_uv=clamp(.5+quad_xy.y/(2.*max(quad_half.y,.01)),0.,1.);
    if (entrance) {
        // 后退到最大开门半径外侧，通过门框平面裁切，保持与两边窗外相同的透视。
        vec3 gate=point-ray*((point.z-4.76)/max(ray.z,0.0001));
        if(ray.z<=0.0 || abs(gate.x-3.92)>.76 || abs(gate.y-1.185)>1.139) discard;
        offset=gate-anchor;
        edge_pair=max(vec2(.76,1.139)-abs(vec2(gate.x-3.92,gate.y-1.185)),vec2(0.));
        h_uv=clamp((gate.y-.046)/2.278,0.,1.);
    }
    vec2 local=vec2(dot(offset,side),offset.y);
    vec2 dir=vec2(dot(ray,side),ray.y);
    float depth=tile>=8?14.:8.5;
    vec2 projected=dir/max(facing,.56)+local/depth;
    vec2 uv=.5+projected*vec2(.21882,-.35010);
    // 日夜各十个机位。新图集的第 11 格在第三行中间，不能固定把 UV 下移半张。
    vec2 crop=clamp(uv,.004,.996);
    vec2 dawn=crop*vec2(1.,.5);
    vec2 night_uv=dawn+vec2(0.,.5);
    if(!storefront){
        int cols=textureSize(atlas,0).x==4096?4:5;
        vec2 grid=vec2(float(cols),float(20/cols));
        dawn=(vec2(float(tile%cols),float(tile/cols))+crop)/grid;
        int b=tile+10;
        night_uv=(vec2(float(b%cols),float(b/cols))+crop)/grid;
    }
    vec3 view;
    if(upper_crop.z>0.){
        // 超宽屏边缘可能超出特写裁幅，窄带内过渡回原机位，避免拉伸和昼夜串色。
        vec2 p=(uv-upper_crop.xy)/upper_crop.zw;
        vec2 edge=min(p,1.-p);
        float weight=smoothstep(.002,.018,min(edge.x,edge.y));
        vec2 day_uv=clamp(p,.001,.999)*vec2(1.,.5);
        view=mix(texture(upper_pair,day_uv).rgb,texture(upper_pair,day_uv+vec2(0.,.5)).rgb,after_dark);
        if(weight<1.)view=mix(mix(texture(atlas,dawn).rgb,texture(atlas,night_uv).rgb,after_dark),view,weight);
        if(street_crop.z>0.){
            vec2 at=(uv-street_crop.xy)/street_crop.zw;
            if(all(greaterThan(at,vec2(0.))) && all(lessThan(at,vec2(1.)))){
                vec4 guest=texture(street_people,at);
                view=mix(view,guest.rgb,guest.a);
            }
        }
    }else{
        view=mix(texture(atlas,dawn).rgb,texture(atlas,night_uv).rgb,after_dark);
    }

    float ndv=clamp(facing,0.,1.);
    float grazing=pow(1.-ndv,3.);
    float edge_m=min(edge_pair.x,edge_pair.y);
    float rim=exp(-edge_m*18.);

    // 先让窗外本身通透、微提饱和，再只给暖色灯火一点琥珀质感，不罩灰蓝底。
    float vl=dot(view,vec3(.2126,.7152,.0722));
    vec3 glass=mix(vec3(vl),view,1.06);
    float warm_hi=max(0.,view.r-view.b*1.15)*smoothstep(.12,.5,view.r);
    glass+=vec3(.60,.30,.08)*(warm_hi*(.08+.16*after_dark));

    // 玻璃菲涅耳与边缘天光反射：正视角只有薄反射，斜视角增强，但不盖住夜景灯火。
    vec3 day_r=mix(vec3(.10,.17,.32),vec3(.26,.35,.50),h_uv);
    vec3 night_r=mix(vec3(.022,.04,.09),vec3(.05,.075,.15),h_uv);
    vec3 sky_r=mix(day_r,night_r,after_dark);
    float refl=clamp(.032+.16*pow(1.-ndv,4.)+.028*rim,0.,.25);
    glass=mix(glass,sky_r,refl);

    // 一片玻璃至多一道宽缓的斜向柔光，去掉旧版横跨画面的重复条纹。
    float sheen=smoothstep(.45,.99,sin(local.x*.85+local.y*.32+dir.x*.6));
    float sheen_w=(.25+.75*grazing+.5*rim)*(.022+.014*(1.-after_dark));
    vec3 sheen_col=mix(vec3(.42,.56,.78),vec3(.28,.34,.52),after_dark);
    glass+=sheen_col*(sheen*sheen_w);

    // 入夜后室内暖灯在玻璃下缘与框边的微弱反光；中心仍保持窗外雪夜冷蓝清晰。
    float warm_zone=(.15+.85*pow(1.-h_uv,2.))*(.25+.75*rim);
    glass+=vec3(.55,.27,.09)*(after_dark*warm_zone*.075);
    float bevel=exp(-edge_m*95.);
    glass+=mix(vec3(.16,.24,.34),vec3(.22,.16,.10),after_dark)*(bevel*.14*(.4+.6*ndv));

    // 少量窗边凝霜冰晶：只在外圈与角部成簇出现，留出让视线通透的干净玻璃段。
    if (edge_m < .13) {
        vec2 fpos=local;
        float corner=(1.-smoothstep(0.,.22,edge_pair.x))*(1.-smoothstep(0.,.22,edge_pair.y));
        float reach=.014+.08*corner+.035*win_noise(fpos*9.);
        float border_mask=1.-smoothstep(reach*.28,max(reach,.004),edge_m);
        float patch=smoothstep(.42,.78,win_noise(fpos*5.2+vec2(3.7,8.1)));
        float density=max(patch*.85,corner*.95);
        float n1=win_fbm3(fpos*15.);
        float r1=1.-abs(win_noise(fpos*23.)*2.-1.);
        float crystal=smoothstep(.36,.80,pow(r1,5.)*.72+n1*.46);
        float fa=border_mask*density*(crystal*.9+exp(-edge_m*48.)*.08*density)*.50*(.9+.2*grazing);
        fa=clamp(fa,0.,.26);
        float warm_frost=clamp(after_dark*(.30+.35*(1.-h_uv)+.25*rim),0.,1.);
        vec3 f_col=mix(vec3(.64,.82,.98),vec3(.95,.74,.46),warm_frost*.6);
        glass=mix(glass,f_col,fa*.58)+f_col*(fa*.26*(.5+.5*grazing));
    }
    if (show_friends) {
        vec4 memory=texture( portraits, vec2(1.-UV.x,UV.y) );
        vec3 figure=memory.rgb*vec3(.91,.96,1.);
        glass=mix(glass*.96,figure,clamp(memory.a*.53,0.,.56));
    }
    ALBEDO=glass;
}
