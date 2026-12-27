shader_type spatial;
render_mode cull_disabled, fog_disabled, ambient_light_disabled, specular_disabled;

#include "res://snow_street/radiance.gdshaderinc"
#include "res://snow_street/winter_grain.gdshaderinc"

uniform float night = 0.;
uniform vec4 sun_ray = vec4(0.);
uniform vec4 contact_points[5];
uniform sampler2D planting_contact : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D lights : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2DArray winter_surfaces : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world;
varying vec3 normal_w;
varying vec2 bank;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
    vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
    normal_w = normalize(mat3(MODEL_MATRIX) * (NORMAL / (scale * scale)));
    // 每个横断面由河道原曲线计算水线和步道轴，沿 Z 连续插值。
    bank = UV;
}

float lane_distance(vec2 p, vec2 a, vec2 b, float half_width) {
    vec2 span = b - a;
    return length(p - a - span * clamp(dot(p - a, span) / dot(span, span), 0., 1.)) - half_width;
}

float stone_path(vec2 p, float spine) {
    float path = lane_distance(p, vec2(52., -41.), vec2(70.8, -41.), 1.5);
    path = min(path, lane_distance(p, vec2(52., -26.75), vec2(73., -26.75), 1.2));
    path = min(path, lane_distance(p, vec2(52., 12.), vec2(71., 12.), 1.5));
    path = min(path, lane_distance(p, vec2(54., 20.), vec2(71., 16.), 1.2));
    path = min(path, lane_distance(p, vec2(54., 20.), vec2(54., 21.), 1.2));
    path = min(path, lane_distance(p, vec2(52., 1.25), vec2(58., 1.25), 1.2));
    path = min(path, lane_distance(p, vec2(58., 1.25), vec2(58., -1.), 1.2));
    float river_path = length(vec2(p.x - spine, max(0., max(-54. - p.y, p.y - 7.)))) - 1.2;
    return min(path, river_path);
}

vec3 terrain_color(vec2 p, float distance_m) {
    float edge = bank.x - p.x;
    float sand_line = mix(bank.x - .4, 75., smoothstep(4., 7., p.y));
    float broad = winter_noise(p * .31 + vec2(7.4, 2.1));
    float patch = winter_noise(p * .88 + vec2(2.2, 13.3));
    float grain = winter_noise(p * 4.2);
    float detail = 1. - smoothstep(7., 28., distance_m);
    float soft = max(.001, length(fwidth(p)));
    float fleck = (winter_noise(p * 36.) - .5) * (1. - smoothstep(.005, .04, soft));
    float scatter = (broad - .5) * .42 + (patch - .5) * .16 + (grain - .5) * .065;
    float path = stone_path(p, bank.y);
    float low = smoothstep(-12., -5., p.y) * (1. - smoothstep(17., 20., p.y));
    float meadow = smoothstep(53., 55., p.x) * low;
    float snow = 1. - meadow * smoothstep(.18, .47, broad * .72 + patch * .28 + scatter * .32);
    // 草坪本体留出连片暖绿，雪块只落在坡肩与小径外侧。
    float lawn = smoothstep(69., 71., p.x) * (1. - smoothstep(75., 76., p.x))
                 * smoothstep(6., 7., p.y) * (1. - smoothstep(17., 18., p.y));
    snow *= 1. - lawn;
    float snow_grain = texture(winter_surfaces, vec3(p * .47, 7.)).b;
    float turf_grain = texture(winter_surfaces, vec3(p * .64, 10.)).b;
    vec3 snow_color = mix(vec3(.709, .772, .89), vec3(.85, .898, .958), broad);
    snow_color *= 1. + (.16 * (snow_grain - .5) + .06 * fleck) * detail;
    vec3 grass = mix(vec3(.59, .649, .42), vec3(.76, .71, .43), .5 + scatter);
    grass *= 1. + (.22 * (turf_grain - .5) + .08 * fleck + .07 * (grain - .5)) * detail;
    vec2 blade = p * vec2(21., 8.) + vec2(2.4 * patch, 1.6 * grain);
    float bristle = winter_noise(blade) * .65 + winter_noise(blade.yx + 17.) * .35;
    grass += vec3(.108, .084, .022) * (bristle - .5) * (1. - smoothstep(.012, .08, soft));
    vec3 coat = mix(grass, snow_color, snow);

    // 湿砂随水线收窄。细纹沿岸弯曲并随距离衰减。
    float bay = smoothstep(4.6, 7.2, p.y) * (1. - smoothstep(17., 19.7, p.y));
    float runout = p.x - sand_line + scatter * .67;
    float sandy = bay * smoothstep(-.36, .32, runout);
    float damp = 1. - smoothstep(.07, .88, edge + .12 * (patch - .5) + .05 * (grain - .5));
    vec3 sand = mix(vec3(.887, .761, .556), vec3(.672, .587, .478), damp);
    sand *= 1. + .08 * scatter + detail * (.045 * fleck + .064 * (grain - .5));
    coat = mix(coat, sand, sandy);
    float stone = (1. - bay) * (1. - smoothstep(.12, .5, edge));
    coat = mix(coat, vec3(.48, .547, .64) * (1. + scatter * .18), stone);

    // 细粒压实路面，沿坡脚收进草地。用软边代替重复铺砖格。
    float feather = max(.065, soft * .72);
    float shoulder = path + .11 * scatter + .025 * (grain - .5);
    float paving = 1. - smoothstep(-feather, feather * 1.6, shoulder);
    float approach = smoothstep(9., 11., p.y) * (1. - smoothstep(17.4, 19.2, p.y));
    paving *= 1. - approach * smoothstep(69.7, 72.1, p.x + .6 * scatter);
    float pebble = texture(winter_surfaces, vec3(p * .73, 5.)).b;
    vec3 gravel = vec3(.774, .71, .617) * (1. + .12 * scatter + .09 * (pebble - .5) * detail);
    gravel += vec3(.049, .041, .028) * (grain - .5 + fleck) * detail;
    float lip = 1. - smoothstep(.012, .067 + feather, abs(shoulder + .074));
    gravel *= 1. - .055 * lip;
    // 两条下坡路沿各自轴线错缝铺砖，接近草坪时渐隐。
    vec2 axis = p.y > 14. ? normalize(vec2(17., -4.)) : vec2(1., 0.);
    vec2 tile = vec2(dot(p, axis), dot(p, vec2(-axis.y, axis.x))) / vec2(.82, .54);
    tile.x += .5 * mod(floor(tile.y), 2.);
    vec2 cell = fract(tile);
    vec2 dist = min(cell, 1. - cell) * vec2(.82, .54);
    float seam = 1. - smoothstep(.004, .012 + .7 * soft, min(dist.x, dist.y));
    float slab = winter_hash(floor(tile)) - .5;
    float relief = (1. - smoothstep(.015, .093, soft)) * approach;
    gravel *= 1. + relief * (.046 * slab - .081 * seam);
    float stair_axis = abs(p.y + 41.);
    float stair = 1. - smoothstep(1.46, 1.5 + feather, stair_axis);
    float run = min(p.x - 61.5, 64.3 - p.x);
    run = max(run, min(p.x - 66.25, 69.05 - p.x));
    float flight = stair * smoothstep(-feather, feather, run);
    float tread = fract((p.x - (p.x < 65.25 ? 61.5 : 66.25)) / .35);
    float riser = smoothstep(.22, .36, tread) * (1. - smoothstep(.59, .76, tread));
    float rim = 1. - smoothstep(.02, .1, abs(tread - .18));
    float contrast = 1. - smoothstep(.032, .16, soft);
    vec3 stone_step = vec3(.764, .72, .66) * (1. + .17 * (pebble - .5) * detail);
    stone_step *= 1. + contrast * (.093 * rim - .185 * riser);
    gravel = mix(gravel, stone_step, flight);
    return mix(coat, gravel, paving);
}

void fragment() {
    vec3 n = normalize(normal_w);
    vec3 V = normalize(CAMERA_POSITION_WORLD - world);
    if (dot(n, V) < 0.) n = -n;
    float range_m = distance(world, CAMERA_POSITION_WORLD);
    vec3 coat = terrain_color(world.xz, range_m);
    float lit = .74 + .27 * dot(n, vec3(-.42, .83, .35));
    vec3 base = coat * lit * vec3(.68, .78, 1.) * mix(vec3(1.), vec3(.48, .55, .72), night);
    vec3 pool = texture(lights, world.xz / 192. + .5).rgb;
    base += vec3(.41, .225, .067) * .96 * pool.r * max(.21, lit) * (.36 + coat.r * .6);
    vec4 irradiance = probe(world + n * .45);
    base *= 1. - (1. - irradiance.a) * mix(.25, .16, night);
    base += coat * mix(vec3(.82, .91, 1.), vec3(.67, .79, 1.), night) * .046 * irradiance.a;
    base += irradiance.rgb * (.29 + coat * .7) * mix(.54, .81, night);
    // 与 Blender 林带一起烘焙的静态遮光，落在原地形上，跟随坡面与积雪。
    vec2 bank_uv = (world.xz - vec2(53., -55.)) / vec2(30., 76.);
    float roots = texture(planting_contact, bank_uv).r;
    base *= 1. - vec3(1., .905, .768) * roots * mix(1., .72, night);
    if (range_m < 32. && n.y > .82) {
        float contact = 0.;
        for (int i = 0; i < 5; i++) {
            vec4 foot = contact_points[i];
            if (foot.w > 0. && abs(foot.y - world.y) < .097) {
                vec2 d = (world.xz - foot.xz) / foot.w;
                float r2 = dot(d, d);
                contact = max(contact, .17 * exp(-5. * r2) + .16 * exp(-16. * r2));
            }
        }
        base *= 1. - contact;
    }
    float far_fade = 1. - .74 * smoothstep(35., 102., CAMERA_POSITION_WORLD.y);
    float fog = mix(1. - exp(-max(0., range_m - 8.) * .0102), smoothstep(24., 160., range_m), .24) * far_fade;
    vec3 mist = mix(vec3(.698, .771, .851), vec3(.208, .261, .435), night);
    mist += vec3(.142, .009, .014) * (1. - abs(.5 - night) * 2.);
    vec3 src = pow(max(vec3(0.), mix(base, mist, fog * (.9 - .18 * night))), vec3(2.2));
    vec3 diffuse = vec3(0.);
    if (dot(sun_ray.xyz, sun_ray.xyz) > .4) {
        float direct = max(0., dot(n, sun_ray.xyz));
        float facing = smoothstep(.014, .35, direct);
        float share = mix(1., .46, sun_ray.w) * (1. - smoothstep(19., 30., range_m)) * (1. - fog);
        vec3 tone = vec3(.714, .796, .918);
        vec3 sun = mix(vec3(1.14, 1.079, 1.009), vec3(1.006, 1.048, 1.16), sun_ray.w);
        diffuse = src * share * facing * (sun * sun - tone * tone) * (.64 + .42 * direct);
        src *= mix(vec3(1.), tone * tone, share * (.38 + .62 * facing));
    }
    EMISSION = src;
    ALBEDO = diffuse;
}

void light() {
    DIFFUSE_LIGHT += vec3(ATTENUATION);
}
