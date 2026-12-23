shader_type spatial;
render_mode unshaded, cull_back;
uniform vec3 tint : source_color=vec3(1.);
uniform int finish=0;
uniform bool panel=false;
uniform vec3 feet=vec3(0.);
varying vec3 point;

void vertex(){
    point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec3 n=normalize(NORMAL);
    float key=smoothstep(-.7,.98,dot(n,normalize(vec3(-.46,.63,.58))));
    vec3 rgb=tint*mix(vec3(.51,.55,.61),vec3(1.12,1.06,1.),key);
    float broad_light=max(dot(n,normalize(vec3(-.27,.69,.65))),.0);
    float gloss=pow(broad_light,26.);
    float rim=pow(1.-clamp(dot(n,VIEW),0.,1.),3.);
    vec2 coord=point.xz;
    if(finish==1){
        // 踏步实木纹理沿板材横向延展。
        float u=coord.y*120.+1.7*sin(coord.x*7.+coord.y*17.)+.35*sin(coord.x*21.);
        rgb*=.96+.047*cos(u)+.039*sin(u*2.72);
    }else if(finish==2){
        // 细沟、防滑压花和脚下柔影。
        vec2 st=coord-vec2(-52.,-69.21);
        float grate=abs(fract(st.y/.219+.5)-.5);
        float press=1.-smoothstep(.008,.033,grate);
        vec2 weave=coord*vec2(53.,47.);
        float pattern=sin(weave.x+weave.y)*cos(weave.x-weave.y);
        rgb*=1.-.39*press+.055*pattern;
        vec2 d=(coord-feet.xz)/max(.22,feet.y);
        rgb*=1.-.52*exp(-6.4*dot(d,d));
    }else if(finish==3){
        rgb+=vec3(.54,.31,.145)*gloss+vec3(.114,.081,.044)*rim;
    }else{
        rgb+=vec3(.06,.053,.041)*gloss+vec3(.044,.036,.02)*rim;
    }
    if(panel){
        vec2 frame=min(UV,1.-UV);
        vec2 w=frame/max(fwidth(UV),vec2(.0001));
        float edge=1.-smoothstep(.0,1.36,min(w.x,w.y));
        rgb+=vec3(.069,.052,.036)*edge*key;
    }
    ALBEDO=rgb;
}
