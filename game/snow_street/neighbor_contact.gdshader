shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;
uniform vec2 steps = vec2(0.0);
uniform vec2 lift = vec2(0.0);

float pad(vec2 d) {
    d *= vec2(5.06, 4.45);
    return exp(-dot(d,d));
}
void fragment() {
    vec2 p = (UV-.5)*vec2(2.,1.55);
    vec2 center = p*vec2(2.13,2.97);
    float diffuse = exp(-dot(center,center))*.339;
    float left = pad(p-vec2(-.367,.091+steps.x))*(1.-lift.x*.86);
    float right = pad(p-vec2(.367,.091+steps.y))*(1.-lift.y*.86);
    ALBEDO = vec3(.056,.027,.054);
    ALPHA = diffuse+.48*(left+right);
}
