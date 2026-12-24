// 室内 +Z 是店面。用门外同一机位的三张 87 度竖视角照片还原视线。
// 一家店只绑定一张图集，依次是沿街左边、对街、沿街右边，第二排入夜。
uniform sampler2D street_strip : filter_linear, repeat_disable;

vec3 lane_tile(vec2 slope,float column,float dusk){
    // .5 / tan(43.5°)，宽高比 1.6。留两个像素给双线性采样。
    vec2 uv=clamp(vec2(.5)+vec2(.32931,-.52689)*slope,vec2(.0025,.004),vec2(.9975,.996));
    uv=(uv+vec2(column,0.))*vec2(1./3.,.5);
    return mix(texture(street_strip,uv).rgb,texture(street_strip,uv+vec2(0.,.5)).rgb,dusk);
}

vec3 shop_lane(vec3 p,vec3 ray,float dusk){
    // 射线落到街对面的虚拟墙上。移动时，窗框和街景分开移动。
    vec3 offset=p-vec3(1.32,1.44,7.4);
    vec3 r=normalize(ray+vec3(offset.x*.058,offset.y*.103,offset.z*.024));
    float side=abs(r.x);
    bool left=r.x>0.;
    float seam=side-r.z;
    vec3 front=vec3(0.),lateral=vec3(0.);
    if(seam<.132){
        front=lane_tile(vec2(-r.x,r.y)/max(.355,r.z),1.,dusk);
    }
    if(seam>-.132){
        vec2 slope=vec2((left?1.:-1.)*r.z,r.y)/max(.35,side);
        // 靠后的一扇面向贴邻屋檐，缓和几乎与玻璃平行的视线。
        slope.x/=1.+.46*max(0.,abs(slope.x)-1.);
        lateral=lane_tile(slope,left?0.:2.,dusk);
    }
    vec3 view=mix(front,lateral,smoothstep(-.132,.132,seam));
    float below=smoothstep(.76,1.55,-r.y/max(.30,max(r.z,side)));
    float above=smoothstep(.74,1.85,r.y/max(.30,max(r.z,side)));
    view=mix(view,mix(vec3(.89,.91,.97),vec3(.32,.36,.51),dusk),.68*below);
    return mix(view,mix(vec3(.79,.85,.94),vec3(.125,.192,.34),dusk),.56*above);
}
