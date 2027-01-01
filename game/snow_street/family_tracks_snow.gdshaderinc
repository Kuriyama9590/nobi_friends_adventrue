// N13 院门到雪堆。只在真实落点周围采样，原雪纹、明暗、接触阴影和雾沿用 town。
uniform ivec4 snow_mask;
uniform sampler2D snow_cells : filter_nearest, repeat_disable;
uniform vec4 snow_steps[64];
uniform vec4 snow_rect;
varying flat float snow_receiver;
void snow_press(vec2 pos, vec3 key, float footprint_px, inout vec3 n, inout vec3 base){
    if(snow_receiver<.5 || normal_w.y<.998 || any(lessThan(pos,snow_rect.xy)) || any(greaterThan(pos,snow_rect.zw))) return;
    ivec2 cell=ivec2(floor((pos-vec2(5.,15.))*5.));
    vec4 ids=floor(texelFetch(snow_cells,cell,0)*255.+.5);
    if(ids.x<.5) return;
    float nearest=2.;
    float second=2.;
    vec2 next_q=vec2(0.);
    vec2 next_axis=vec2(1.,0.);
    vec2 q=vec2(0.);
    vec2 forward=vec2(1.,0.);
    for(int j=0;j<4;j++){
        if(ids[j]<.5) break;
        vec4 s=snow_steps[int(ids[j])-1];
        vec2 delta=pos-s.xy;
        vec2 local_p=vec2(dot(delta,s.zw),dot(delta,vec2(-s.w,s.z)));
        local_p/=vec2(.161,.112);
        local_p.y*=1.0-.145*local_p.x;
        float d=length(local_p);
        if(d<nearest){
            second=nearest;next_q=q;next_axis=forward;
            nearest=d;q=local_p;forward=s.zw;
        }else if(d<second){
            second=d;next_q=local_p;next_axis=s.zw;
        }
    }
    if(nearest>=1.56)return;
    float fine=1.-smoothstep(.006,.022,footprint_px);
    float lump=winter_noise(pos*26.);
    float grain=(winter_noise(pos*93.)-.5)*fine;
    float wind=winter_noise(pos*12.);
    float d=nearest+.22*(lump-.5)+.15*(wind-.5)+.116*grain;
    vec2 across=vec2(-forward.y,forward.x);
    vec2 radial=(forward*q.x*.68+across*q.y)/max(.19,length(q*vec2(.68,1.)));
    // 拐弯处两团浮雪相接，连续过渡两侧坡向，避免按最近落点硬切出斜线。
    if(second-nearest<.32){
        float blend=.5*(1.-smoothstep(0.,.32,second-nearest));
        vec2 next_radial=(next_axis*next_q.x*.68+vec2(-next_axis.y,next_axis.x)*next_q.y)
                /max(.19,length(next_q*vec2(.68,1.)));
        radial=mix(radial,next_radial,blend);
        q.x=mix(q.x,next_q.x,blend);
    }
    float sun_side=dot(radial,key.xz);
    float aa=min(.14,footprint_px*4.);
    float inside=1.-smoothstep(.60-aa,1.03+aa,d);
    float wall=smoothstep(.27,.77,d)*(1.-smoothstep(.76,1.09+aa,d));
    float powder=smoothstep(.30,.76,lump*.67+wind*.33+.46*grain+.175*q.x);
    float ridge=smoothstep(.86-aa,1.055,d)*(1.-smoothstep(1.06,1.32+aa,d))*powder;
    ridge*=1.-smoothstep(1.38,1.56,nearest);
    float lip=ridge*max(0.,sun_side+.24)*(1.+.6*grain);
    vec2 tilt=radial*(.33*ridge-.385*wall);
    vec3 pushed=normalize(n+vec3(tilt.x,0.,tilt.y));
    float side=dot(pushed-n,key);
    float occlusion=inside*(.084+.046*wind+.030*q.x+.03*grain)+wall*.049;
    base*=vec3(1.)-vec3(1.16,1.,.73)*occlusion+vec3(.37*side+.155*lip+.073*ridge);
    n=pushed;
}
