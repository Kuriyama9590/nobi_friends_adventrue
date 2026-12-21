shader_type sky;
uniform sampler2D panorama : filter_linear, repeat_enable;
uniform float night = 0.0;
void sky(){
    vec3 dir=EYEDIR;
    float a=atan(dir.x,-dir.z);
    vec2 coord=vec2(.125+a*.159154943,clamp(.5-asin(clamp(dir.y,-1.,1.))*.63662,.002,.998));
    vec3 c=textureLod(panorama,coord,0.).rgb;
    c=mix(c,c*vec3(.26,.34,.6)+vec3(.018,.034,.089),night*(1.-smoothstep(.79,.99,c.b)));
    COLOR=pow(mix(c,vec3(.067,.095,.215),smoothstep(.6,.82,dir.y)),vec3(2.2));
}