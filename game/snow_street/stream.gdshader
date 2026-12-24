shader_type spatial;
render_mode unshaded;
uniform float night=0.;
varying vec3 wpos;

void vertex(){
    wpos=MODEL_MATRIX[3].xyz;
}

void fragment(){
    vec3 n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
    vec3 v=PROJECTION_MATRIX[3][3]>.5
        ? normalize((INV_VIEW_MATRIX*vec4(0.,0.,1.,0.)).xyz)
        : normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
    // 水滴与飞沫的蓝色通道远高于浮橘和叶片，按实例颜色自然分流。
    if(COLOR.b>.3){
        float foam=smoothstep(.5,.8,COLOR.r);
        vec3 ldir=normalize(vec3(-.42,.82,.36));
        float wrap=clamp(dot(n,ldir)*.5+.5,0.,1.);
        float rim=pow(1.-clamp(dot(n,v),0.,1.),2.2);
        vec3 hv=normalize(ldir+v);
        float nh=max(dot(n,hv),0.);
        float spec=pow(nh,90.)*.55+pow(nh,20.)*.12;
        vec3 lant=normalize(vec3(17.8,2.2,-7.74)-wpos);
        float lspec=pow(max(dot(n,normalize(lant+v)),0.),48.);
        vec3 body=mix(COLOR.rgb*vec3(.42,.76,.8),vec3(.42,.66,.68),foam*.55);
        vec3 sky_tint=mix(vec3(1.),vec3(.5,.63,.92),night);
        vec3 c=body*(.56+.46*wrap)*sky_tint;
        c+=mix(vec3(.26,.42,.6),vec3(.1,.18,.36),night)*rim*.6;
        c+=mix(vec3(1.,.96,.86),vec3(1.,.66,.3),night)*(spec+lspec*mix(.3,1.05,night)*.75);
        ALBEDO=c;
    }else{
        // 浮橘与叶片保留饱和本色，夜里借月光冷补与灯笼暖边，不发灰不发白。
        float fruit=smoothstep(0.,.2,COLOR.r-COLOR.g);
        vec3 ldir=normalize(vec3(-.4,.84,.35));
        float wrap=clamp(dot(n,ldir)*.5+.5,0.,1.);
        float rim=pow(1.-clamp(dot(n,v),0.,1.),2.5);
        float spec=pow(max(dot(n,normalize(ldir+v)),0.),36.);
        vec3 ambient=mix(vec3(1.),vec3(.58,.66,.88),night);
        vec3 c=COLOR.rgb*ambient*(.62+.44*wrap);
        c+=mix(vec3(.18,.26,.36),vec3(.22,.26,.4),night)*rim*.25;
        c+=mix(vec3(1.,.9,.75),vec3(1.,.62,.28),night)*spec*(.07+.13*fruit);
        c+=vec3(1.,.56,.22)*rim*night*(.05+.08*fruit);
        ALBEDO=c;
    }
}
