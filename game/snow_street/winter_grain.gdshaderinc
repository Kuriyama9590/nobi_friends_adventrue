// 水面和屏幕反射用同一法线。低频水流决定远处轮廓，细纹随像素覆盖范围退掉。
float winter_hash(vec2 p){
    vec3 q=fract(p.xyx*vec3(.1031,.11369,.13787));
    q+=dot(q,q.yzx+19.19);
    return fract((q.x+q.y)*q.z);
}
float winter_noise(vec2 p){
    vec2 k=floor(p),f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(winter_hash(k),winter_hash(k+vec2(1.,0.)),f.x),
               mix(winter_hash(k+vec2(0.,1.)),winter_hash(k+vec2(1.)),f.x),f.y);
}

vec3 river_normal(vec2 p,float t){
    vec2 uv=p-vec2(83.,t*.29);
    float wind=winter_noise(uv*vec2(.65,1.8)+t*.16)-.5;
    float swell=winter_noise(uv*vec2(1.42,4.)-vec2(t*.21,wind))-.5;
    float fine=1.-smoothstep(.019,.093,length(fwidth(p)));
    float break_up=fine*(winter_noise(uv*vec2(4.5,12.3)+vec2(wind,t*.52))-.5);
    float ridge=sin(uv.y*4.62+sin(uv.x*2.33+wind)+swell*1.1-t*.31);
    return normalize(vec3(.028*ridge+.056*wind+.046*break_up,1.,
        .048*swell+.012*sin(uv.x*5.4-uv.y*3.37+t*.42)+.059*break_up));
}
