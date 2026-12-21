shader_type spatial;
render_mode unshaded;
uniform float night;
void fragment(){
    vec3 light=normalize(vec3(-.45,.82,.32));
    float diffuse=.56+.48*max(0.,dot(NORMAL,light));
    float shine=.29*pow(max(0.,dot(NORMAL,normalize(light+VIEW))),28.);
    ALBEDO=(COLOR.rgb*diffuse+shine)*mix(1.,.67,night);
}
