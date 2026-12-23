shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform vec3 anchor;
uniform vec3 outward;
uniform int tile;
uniform bool storefront = false;
uniform bool entrance = false;
uniform float after_dark;
varying vec3 point;
void vertex(){
    point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 ray=normalize(point-eye);
    vec3 side=cross(outward,vec3(0.,1.,0.));
    float facing=max(.0,dot(ray,outward));
    // 按远景平面重投影，滑动相机时近处窗棂和远景分开运动。
    vec3 offset=point-anchor;
    if (entrance) {
        // 后退到最大开门半径外侧，通过门框平面裁切，保持与两边窗外相同的透视。
        vec3 gate=point-ray*((point.z-4.76)/max(ray.z,0.0001));
        if(ray.z<=0.0 || abs(gate.x-3.92)>.76 || abs(gate.y-1.185)>1.139) discard;
        offset=gate-anchor;
    }
    vec2 local=vec2(dot(offset,side),offset.y);
    vec2 dir=vec2(dot(ray,side),ray.y);
    float depth=tile>=8?14.:8.5;
    vec2 projected=dir/max(facing,.56)+local/depth;
    vec2 uv=.5+projected*vec2(.21882,-.35010);
    int layer=tile;
    vec2 cell=vec2(float(layer%5),float(layer/5));
    vec2 tile_uv=(cell+clamp(uv,.004,.996))/vec2(5.,4.);
    if (storefront) {
        tile_uv=clamp(uv,.004,.996)*vec2(1.,.5);
    }
    vec3 view=mix(texture(atlas,tile_uv).rgb,texture(atlas,tile_uv+vec2(0.,.5)).rgb,after_dark);
    float grazing=pow(max(.0,1.-facing),3.);
    float streak=smoothstep(.83,.995,cos(local.x*3.+local.y*.97+dir.x*.68));
    vec3 glass=mix(view,vec3(.147,.203,.306),.058+.26*grazing);
    glass+=vec3(.97,.59,.31)*(.018+.061*streak)*(.7+grazing);
    ALBEDO=glass;
}
