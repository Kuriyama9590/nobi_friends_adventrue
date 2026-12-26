shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

// 娃娃机侧窗沿用原来的两道斜光。只在玻璃上裁掉透明部分，街区不再为它反复着色。
uniform float night = 0.0;
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
    float stripe = fract(world.x * .37 - world.y * .23);
    if (stripe > .042 && (stripe < .094 || stripe > .108)) discard;
    vec3 blue = mix(vec3(.48, .619, .705), vec3(.375, .529, .661), night);
    float rim = 1. - abs(dot(NORMAL, VIEW));
    float glow = smoothstep(.88, 2.44, world.y);
    ALBEDO = pow(blue + vec3(.124, .101, .089) * glow + .052 * rim, vec3(2.2));
}
