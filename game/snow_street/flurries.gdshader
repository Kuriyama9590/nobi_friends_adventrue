shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 center;
uniform float seconds;
uniform float night;
uniform sampler2D lamps : filter_linear, repeat_disable;
varying float fade;
varying vec3 tint;
void vertex(){
    float i=float(INSTANCE_ID);
    float side=fract(i*.61803);
    float depth=fract(i*.37191);
    float y=mod(i*3.614-seconds*(.42+side*.52),14.);
    float gust=.75*sin(seconds*.55+i)+.21*cos(seconds*1.37+i*.44);
    vec2 pos=center.xz+mod(vec2(i*3.419+seconds*.206+gust,i*9.88+sin(i+seconds*.67)*.51)-center.xz,46.)-23.;
    float track=pos.x>21.?abs(pos.y+62.):abs(length(pos-vec2(21.,-122.))-60.);
    bool covered=track<4.94&&pos.y> -122.&&y<8.6;
    if(y<2.95){
        covered=covered||(pos.y< -46.53&&pos.y> -48.75&&
            ((pos.x> -20.56&&pos.x< -15.44)||(pos.x> -10.43&&pos.x< -5.34)||(pos.x>25.27&&pos.x<35.84)));
        covered=covered||(pos.y< -50.65&&pos.y> -52.92&&abs(pos.x-8.2)<4.4&&abs(mod(pos.x-6.6,3.2)-1.6)<1.22);
    }
    bool sheltered=covered||(abs(pos.x+49.)<13. && pos.y> -35. && pos.y<17. && y<7.7)
        || (length(pos-vec2(6.,59.53))<2.33 && y<3.25)
        || (pos.x< -79. && abs(pos.y-26.8)<4.4 && y<8.6)
        || (abs(pos.x+49.)<15. && pos.y< -50.95 && pos.y> -73. && y<10.55)
        || (abs(pos.x+49.)<4.94 && pos.y< -48.04 && pos.y> -51. && y<3.94);
    vec3 p=vec3(pos.x,y,pos.y);
    float d=distance(p,center);
    fade=smoothstep(.62,2.7,d)*(1.-smoothstep(17.,22.95,d))*smoothstep(.02,.48,y);
    float r=(.026+.054*depth)*(1.+.08*sin(i+seconds*2.1));
    vec4 camera=VIEW_MATRIX*vec4(p,1.);
    camera.xy+=VERTEX.xy*vec2(.94,1.18)*(sheltered?0.:r);
    POSITION=PROJECTION_MATRIX*camera;
    vec3 lamp=textureLod(lamps,pos/192.+.5,0.).rgb;
    float light=min(1.,lamp.r+lamp.b)*(1.-smoothstep(2.2,5.7,y));
    tint=mix(vec3(.89,.936,1.)*(1.-.34*night),vec3(1.43,1.11,.76),light);
}
void fragment(){
    float dist=length(UV-.5);
    ALBEDO=tint;
    ALPHA=fade*(1.-smoothstep(.04,.5,dist))*.86;
}
