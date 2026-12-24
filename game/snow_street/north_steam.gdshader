shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
// 每缕蒸汽从锅口上浮，横向只跟镜头右轴，远处和迎面走过时淡出。
uniform float seconds;
uniform bool roasting=true;
uniform bool fireplace=true;
varying float phase;
varying float visibility;
varying float seed;
varying float chimney;
void vertex(){
    seed=INSTANCE_CUSTOM.r;
    chimney=INSTANCE_CUSTOM.g;
    phase=fract(seconds*mix(.53+.12*sin(seed),.29,chimney)+seed);
    vec3 start=MODEL_MATRIX[3].xyz;
    float dist=distance(start,CAMERA_POSITION_WORLD);
    visibility=smoothstep(.52,1.2,dist)*(1.-smoothstep(6.+18.*chimney,14.+36.*chimney,dist));
    if(INSTANCE_CUSTOM.b>.9 && !roasting)visibility=0.;
    if(INSTANCE_CUSTOM.b>.35 && INSTANCE_CUSTOM.b<.72 && !fireplace)visibility=0.;
    vec3 right=INV_VIEW_MATRIX[0].xyz;
    float wander=.048*sin(phase*5.+seed*36.)+.065*phase;
    vec3 p=start+right*((.097+phase*.23)*VERTEX.x+wander);
    p.y+=phase*.556+VERTEX.y*(.169+.232*phase);
    if(chimney>.5){
        p=start+right*((.46+phase*1.26)*VERTEX.x+.14*sin(phase*6.+seconds*.83));
        p.x+=phase*phase*1.19;
        p.y+=phase*3.15+VERTEX.y*(.73+1.01*phase);
    }
    POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(p,1.);
}
void fragment(){
    vec2 q=UV*2.-1.;
    q.x+=.24*sin(q.y*3.+seconds*2.6+seed*11.);
    float w=max(0.,1.-dot(q,q));
    ALBEDO=mix(vec3(1.,.833,.621),vec3(.69,.74,.85),chimney);
    ALPHA=w*w*visibility*(.235+.16*chimney)*sin(phase*3.14159);
}
