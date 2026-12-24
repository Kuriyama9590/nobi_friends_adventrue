"""烘焙雪镇共用的可平铺表面。需要 Python 3.11+ 和 NumPy，运行时只读 Texture2DArray。

RG 是局部切平面坡度，B 是相对原有色板的明暗，A 是粗糙度。每层的物理尺寸与
winter_surface.gdshaderinc 对应。零点和末端在同一个环面上取差分，缩小也不留黑边。
"""
from __future__ import annotations

import math
from pathlib import Path

import numpy as np

SIDE = 512
OUT = Path(__file__).resolve().parents[1] / "game/builds/verify/winter-surfaces"
Y, X = np.mgrid[0:SIDE, 0:SIDE].astype(np.float32) / SIDE
TAU = 2 * math.pi
RNG = np.random.default_rng(5241224)
NAMES = ("lime", "timber", "bark", "boxwood", "granite", "masonry",
         "glaze", "snow", "wool", "asphalt", "needles", "straw", "slate", "iron", "fleece")


def ease(v):
    t = np.clip(v, 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def wave(w, h=None, u=X, v=Y):
    """各向异性周期噪声；经纬接缝使用同一组随机顶点。"""
    h = h or w
    grid = RNG.uniform(-1, 1, (h, w)).astype(np.float32)
    x, y = u * w, v * h
    i, j = np.floor(x).astype(np.int32), np.floor(y).astype(np.int32)
    a, b = ease(x - i), ease(y - j)
    top = grid[j % h, i % w] * (1 - a) + grid[j % h, (i + 1) % w] * a
    bottom = grid[(j + 1) % h, i % w] * (1 - a) + grid[(j + 1) % h, (i + 1) % w] * a
    return (top + b * (bottom - top)).astype(np.float32)


def fbm(w, h=None, steps=4, u=X, v=Y):
    return sum(wave(w << i, (h or w) << i, u, v) * .59 ** i for i in range(steps))


def flecks(amount):
    return RNG.random(X.shape).astype(np.float32) * amount - .5 * amount


def layer(name, height, tone, rough):
    # 高度以纹素为单位。坡度幅度限制住，让细砂、木刺和瓦缝不会出现全黑倒面。
    dx = (np.roll(height, 1, 1) - np.roll(height, -1, 1)) * .5
    dy = (np.roll(height, 1, 0) - np.roll(height, -1, 0)) * .5
    slope = np.sqrt(1.0 + dx * dx + dy * dy)
    channels = np.stack([.5 + .5 * dx / slope, .5 + .5 * dy / slope,
                         .5 + tone, np.broadcast_to(rough, X.shape)], axis=-1)
    value = np.clip(channels * 255. + .5, 0, 255).astype(np.uint8)
    assert value.shape == (SIDE, SIDE, 4)
    for axis in (0, 1):
        d = np.abs(np.diff(value.astype(np.int16), axis=axis)).mean()
        join = np.abs(np.take(value, -1, axis).astype(float) - np.take(value, 0, axis)).mean()
        if join > 4.0 * d + 3.0:
            raise ValueError(f"{name} 可能有非周期接缝 {axis} {join:.2f}/{d:.2f}")
    value.tofile(OUT / f"{NAMES.index(name) + 1:02}.rgba")
    print(name, "tone", round(float(np.std(tone)), 3), "rough", round(float(np.mean(rough)), 3))


def timber():
    # 椭圆年轮在木节附近变向，早材与晚材交替，细纤维沿木板长轴分布。
    slow = fbm(2, 9)
    bend = .016 * slow + .0018 * fbm(5, 28)
    knot = np.zeros_like(X)
    rings = np.zeros_like(X)
    for a, b, size in [(.18, .28, .075), (.75, .62, .057), (.41, .89, .037)]:
        x = ((X - a + .5) % 1. - .5) * .56
        y = (Y - b + .5) % 1. - .5
        r = np.hypot(x, y) / size
        bend += y * np.exp(-r*r) * .92
        knot += np.exp(-r*r*22.)
        rings += np.cos(r * 31. + slow) * np.exp(-r*r*2.7)
    v = Y + bend
    fiber = fbm(8, 142, 2, X, v)
    rings += np.cos(v * 39 * TAU + fbm(3, 7, 3) * 2.7) * .45
    late = ease((rings - .119) * 3.6)
    pores = ease((wave(31, 198, X, v) - .43) * 2.4)
    layer("timber", .13 * fiber - .22 * late - .12 * pores - .21 * knot,
          .044 * slow + .031 * fiber - .057 * late - .045 * pores - .21 * knot + .012 * rings,
          .44 + .125 * fiber + .101 * pores + .094 * knot)


def bark():
    x = X + .013 * fbm(5, 3) + .002 * fbm(12, 16)
    trails = fbm(42, 6, 3, x, Y)
    channel = np.abs(fbm(22, 4, 3, x, Y))
    crack = (1. - ease((channel - .015) * 6.6)) * ease(.54 + fbm(7, 7))
    splinter = np.abs(wave(118, 16, x, Y))
    scab = ease((wave(20, 21, x, Y) + trails * .26 - .52) * 4.)
    height = trails * .67 - crack * 1.71 + splinter * .26 + scab * .45
    layer("bark", height, .124*trails - .194*crack + .03*splinter + .064*scab, .82 + .11*trails)


def sprays(needle):
    # 一叶一叶长在小枝上。叶片中肋、末梢、翻面的浅色和压在下层的叶影各自计算。
    bed = fbm(5)
    color = -.105 + .079 * bed
    height = .28 * bed
    rough = .66 + .07 * bed
    side = 43 if needle else 32
    y, x = np.mgrid[-side:side + 1, -side:side + 1].astype(float)
    for _ in range(465 if needle else 1050):
        i, j = RNG.integers(SIDE, size=2)
        variation = RNG.uniform(-.037, .055) + bed[j, i] * .038
        a = RNG.uniform(-math.pi, math.pi)
        u = math.cos(a)*x + math.sin(a)*y
        v = math.cos(a)*y - math.sin(a)*x
        ix = (i + x.astype(int)) % SIDE
        iy = (j + y.astype(int)) % SIDE
        loc = (iy, ix)
        length = RNG.uniform(.74, 1.12)
        if needle:
            w = (u / length + 23.) / 44.
            tip = 1. - ease((w - .86) * 7.)
            line = np.abs((u*.159 - np.abs(v)*.139 + .5) % 1. - .5)
            a = ease((.234 - line)*6.) * ease(w*5.) * tip * ease((1.-np.abs(v)/15.-w*.4)*9.)
            a = np.maximum(a, ease((1.45-abs(v))*1.3)*ease(w*6.)*tip)
            middle = line * -.195 + .027 * np.sign(v)
        else:
            w = u / (20. * length)
            cross = v / (8.2 * length)
            leaf = (1.-w*w) * .93 - np.abs(cross)
            a = ease(leaf * 4.8)
            vein = ease(1. - abs(cross) * 8.)
            middle = .079 * np.sign(v) * (1.-np.abs(cross)) + .036 * w + .076 * vein
        color[loc] += (variation + middle - color[loc]) * a
        height[loc] += (1. + 2.1 * middle - height[loc] * .57) * a
        rough[loc] += (.57 - variation - rough[loc]) * a
    layer("needles" if needle else "boxwood", height, color, rough)

def mineral():
    grain = fbm(66, 66, 3)
    aggregate = fbm(8, 8, 4)
    mica = ease((wave(146) - .46) * 3.6)
    pit = ease((-.6 - grain) * 2.7)
    cast = fbm(3, 3, 6)
    layer("lime", grain*.115 + .34 * aggregate - .14 * pit, .043 * cast + .037*grain - .06*pit,
          .79 + .067*grain)
    layer("granite", .52*aggregate + .27*grain + .24*mica - .33*pit,
          .083*aggregate + .068*grain - .058*pit + .104*mica, .69 + .117*aggregate - .36*mica)
    # 砌石的灰缝、磕碰与湿斑用同一个高度场。四行交错砌合。
    y = 6 * Y + .026*aggregate + .006*grain
    x = X*3 + .5*(np.floor(y) % 2) + .021*cast + .008*grain
    tint = RNG.uniform(-1, 1, (6, 3))[np.floor(y).astype(int) % 6, np.floor(x).astype(int) % 3]
    dx = (1. - abs(x % 1 - .5) * 2) * .5
    dy = (1. - abs(y % 1 - .5) * 2) * .25
    dist = np.minimum(dx, dy) - .009 * pit - .006 * aggregate
    edge = ease((dist - .006) * 41.)
    level = ease(dist*73.)
    layer("masonry", 2.69*edge + .608*cast + .35*grain - .19*pit,
          -.214*(1.-level) + .078*tint + .048*aggregate + .058*grain + .036*(level-edge),
          .82 - level*.125 + .055*grain)
    layer("glaze", .163*cast + .029*grain - .068*pit,
          .034*cast + .018*grain - .023*pit + .016*mica, .231 + .056*aggregate + .041*grain + .085*pit)
    layer("snow", .84*cast + .11*grain, .029*cast + .029*grain + .037*mica,
          .704 - .177*mica - .133*cast)
    layer("asphalt", .193*cast + .304*grain - .264*pit + flecks(.4),
          .058*cast + .092*grain + .092*mica - .048*pit + flecks(.128), .78 + .064*cast - .21*mica)
    ridges = fbm(8, 45)
    split = ease((np.abs(ridges) - .35) * 15.) * ease(.43 + cast)
    layer("slate", .58*aggregate + .18*grain + .31*split, .052*aggregate + .044*grain + .034*split,
          .52 + .139*cast - .19*mica)
    sand = wave(6, 235) + .128*grain
    tarnish = ease((cast + grain*.125 -.69)*3.)
    layer("iron", .076*sand + .079*grain + .165*tarnish,
          .024*sand + .034*cast + .015*grain - .123*tarnish, .334 + .354*tarnish + .08*sand)


def textiles():
    irregular = fbm(21)
    stitch = np.sin(38*TAU*X + irregular*.51)
    warp = np.sin(32*TAU*Y + irregular*.32 + abs(stitch)*2.5)
    nap = wave(129) + wave(51, 140)
    loop = (.6 + .4*abs(stitch)) * warp
    layer("wool", .214*loop + .193*nap, .041*loop + .036*nap + .035*stitch, .87 + .05*nap)
    fibers = wave(18, 150)
    thread = np.sin(85*TAU*Y + .361*irregular)
    reed = np.sin(TAU * (22*X + np.floor(Y*85)*.5))
    layer("straw", .16*thread + .169*reed + .08*fibers, .048*thread + .031*reed + .026*fibers,
          .724 + .101*thread)


def fleece():
    # 方向跟着脸颊和肢体走。四个独立通道分别是短绒、绒簇、卷毛和绒羽。
    y = Y + .017*fbm(5, 3)
    x = X + .013*fbm(7, 3) + .004*wave(17, 11, X, y)
    hair = .242*wave(196, 24, x, y) + .117*wave(204, 56, x, y) + .032*wave(172)
    clump = .227*wave(48, 13, x, y) + .109*wave(85, 17, x, y) + .058*wave(19, 7, x, y)
    curl = fbm(12, 12, 3)
    fleece = .115*curl + .137*np.sin(21.*TAU*X + 7.*curl + 2.*np.cos(22*TAU*Y)) + .11*wave(87)
    # 羽片沿半行错开，距羽梗越远分叉越柔；身体起伏时不会出现硬鳞片。
    v = Y*12 + wave(4)*.63
    u = X*19 + .52*np.floor(v) + .43*fbm(6)
    strand = (u % 1. - .5)
    down = np.abs(strand)
    feather = .139*np.cos((v % 1 + .33*down)*TAU) + .083*np.cos(58.*(v - .66*down))
    feather += .158*ease(1.-down*11.) - .052*down + hair*.23
    data = np.stack([hair, clump, fleece, feather], axis=-1)
    np.clip((.5 + data)*255., 0., 255.).astype(np.uint8).tofile(
        OUT / f"{NAMES.index('fleece') + 1:02}.rgba")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    timber()
    bark()
    mineral()
    sprays(False)
    sprays(True)
    textiles()
    fleece()


if __name__ == "__main__":
    main()
