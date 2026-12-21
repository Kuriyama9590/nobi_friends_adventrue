"""Bibi 四视图放样。仓库根目录执行 uv run game/tests/bibi_turn.py，
随后用 Godot --headless --audio-driver Dummy --path game --script res://tests/bibi_bake.gd -- --turn。
局部原点为头关节，向上为 Y，正面为 +Z。展示层头部纵深倍率 0.84。
"""
# /// script
# requires-python = ">=3.12,<3.13"
# dependencies = ["numpy==2.5.5","scipy==1.18.1","libigl==2.6.3","scikit-image==0.26.0","fast-simplification==0.2.0"]
# ///
import struct
import re
from xml.etree import ElementTree
from pathlib import Path
import fast_simplification
import igl
import numpy as np
from scipy.interpolate import CubicSpline
from scipy.ndimage import gaussian_filter, map_coordinates
from skimage.measure import marching_cubes

OUT = Path(__file__).resolve().parents[1] / "builds/verify/nobi"
START = np.array([-103., -63., -85.])
STEP = 1.45


def smooth(a, b, v):
    t = np.clip((v-a)/(b-a), 0, 1)
    return t*t*(3-2*t)


def join(a, b, radius):
    weight = np.clip(.5 + .5*(a-b)/radius, 0, 1)
    return a + weight*(b-a-radius*(1-weight)), weight


def outlines():
    """从定稿的三次贝塞尔曲线取样。读取 SVG 本地头部坐标，不带画板变换。"""
    svg = Path(__file__).resolve().parents[2]/"docs/圣诞小屋/Bibi四视图.svg"
    paths = list(ElementTree.parse(svg).iter("{http://www.w3.org/2000/svg}path"))
    def curve(path):
        coords = np.array([float(s) for s in re.findall(r'-?\d+(?:\.\d+)?',path)]).reshape(-1,2)
        t = np.linspace(0,1,160)[:,None]
        basis = np.hstack([(1-t)**3,3*t*(1-t)**2,3*t*t*(1-t),t**3])
        return np.vstack([basis@coords[i:i+4] for i in range(0,len(coords)-3,3)])*[1,-1]
    front = next(p for p in paths if p.get("id")=="head")
    side = next(p for p in paths if p.get("d","").startswith("M-60 10 C-59 -47"))
    ears = [p.get("d").split("2 -91 ")[0]+"2 -91" for p in paths if p.get("d","").startswith("M-42 -35")]
    assert len(set(ears)) == 1 and len(ears) == 3
    return curve(front.get("d")), curve(side.get("d")), curve(ears[0])


def volume():
    x, y, z = np.ogrid[-103:105:STEP, -63:101:STEP, -85:134:STEP]
    x, y, z = [v.astype('f') for v in (x, y, z)]
    front, side, fold = outlines()
    # 以同一高度上正、侧视图的左右界定椭圆截面。冠部留给左右耳。
    def section(pts, levels):
        order = pts[:,1].argsort()
        return np.interp(levels, pts[order,1], pts[order,0])
    # 共用 Nobi 定稿的颊峰和下颌弧。侧面厚度取白耳侧，从下巴往上配准到眼线。
    nobi = Path(__file__).resolve().parents[1]/'nobi_study/nobi.gd'
    profile = nobi.read_text(encoding='utf8').split('const CHEEKS=[')[1].split(']')[0]
    cheeks = np.array([[float(n) for n in row.split(',')]
                       for row in re.findall(r'Vector3\(([^)]*)\)',profile)])
    width, heights, depth = cheeks.T.copy()
    side_z = -section(np.vstack([side[:160],side[-160:]]),heights*51/55)/.84
    depth += (side_z-depth)*smooth(-44,-18,heights)
    # 在眼线处上下两段相切，从头冠到后脑的转角随深度逐渐变缓。
    base = np.column_stack([heights,width,depth])
    heights, width, depth = np.vstack([base,[35,84,62],[50,62,47],[65,0,0]]).T
    w2, d2 = CubicSpline(heights, np.array([width,depth]).T**2)(y.clip(-55,65)).astype('f').transpose(3,0,1,2)
    face = (np.sqrt(x*x + z*z*np.clip(w2/np.maximum(d2,1),.75,2.4)+100)
            - np.sqrt(np.maximum(0,w2)+100))
    face = np.where(y>65,(y-65)*2+np.hypot(x,z)*.75,face)
    face = np.where(y < -55,(-55-y)*5+np.hypot(x,z)*.4,face)
    # 白耳、折耳的冠部都扎进同一颗头。两侧后脑圆收，正中留浅谷。
    def dome(cx, cy, rx, ry, rz, tilt):
        return (np.sqrt(((x-cx+tilt*(y-cy))/rx)**2+((y-cy)/ry)**2+((z+2)/rz)**2)-1)*rx
    left = dome(-38, 25, 51, front[:,1].max()-25, 57, -.09)
    right = dome(41, 25, 47, 63, 55, .05)
    crown = join(left, right, 7.)[0]
    skull = join(face,crown,1+13*smooth(0,40,y))[0]
    # 截面的最外沿与 Nobi 相切，消除两层圆弧并合处的额外隆起。
    # 杏耳那侧略收进耳瓣后方，避免从正面看见耳背外的第二条线。
    above = np.maximum(0,y-23)
    temple = 89-56*(1-np.sqrt(np.maximum(.02,1-(above/68)**2)))
    target = np.where(y<23,np.sqrt(np.maximum(0,w2)),temple)
    target = target - .45*smooth(0,16,y)*smooth(0,50,x)
    edge = np.abs(x)-target
    anchor = smooth(0,15,y)*(1-smooth(40,74,y))*smooth(46,80,np.abs(x))
    middle = int(np.argmin(abs(z)))
    skull += (edge-skull[:,:,middle:middle+1])*anchor*(1-smooth(8,41,np.abs(z)))
    # 仅在耳后放宽过渡区，在正背面保留两个颊角。
    rim = smooth(-37,-6,y)*(1-smooth(31,70,y))*(1-smooth(-38,-3,z))
    skull += rim*(gaussian_filter(skull,6.)-skull)
    # 沿侧视长弧扫过椭圆截面。中心 xyz、横向/竖向/纵深半径和顺太阳穴的斜率。
    tip = -fold[:,1].min()
    reach = -fold[:,0].min()/.84
    stations = np.array([
        [42,54, 9, 34,34,44,.12],
        [48,53,36, 34,33,38,.22],
        [55,46,58, 33,31,33,.34],
        [59,34,74, 30,29,29,.46],
        [61,28-tip,reach-30, 28,28,27,.48]
    ])
    lobe = np.full(np.broadcast_shapes(x.shape,y.shape,z.shape), 150., dtype='f')
    region = np.s_[x[:,0,0]>-10, :, :]
    xx = x[region] + 1.9*smooth(60,89,x[region])
    for cx,cy,cz,rx,ry,rz,k in CubicSpline(np.arange(5),stations)(np.linspace(0,4,47)).astype('f'):
        d = np.sqrt(((xx-cx)/rx)**2+((y-cy)/ry)**2+((z-cz+k*(xx-cx))/rz)**2)
        lobe[region] = np.minimum(lobe[region], (d-1)*ry)
    # 上半部融为一体，弯折以下的耳背和脸面分别保留。
    # 耳瓣内面随额头横截面转向。弯曲内侧收于额头，留给耳尖自由摆动。
    inner = z - (72 - .15*y - .004*y*y)*np.sqrt(np.maximum(.02,1-(x/91)**2))
    gap = 6.4 - 28*smooth(16,51,y)
    lobe = -join(-lobe,inner-gap, 11.)[0]
    radius = .01 + 18*smooth(27,54,y)
    field, ear = join(skull,lobe,radius)
    lo = gaussian_filter(field,1.15)
    hi = gaussian_filter(field,3.45)
    field = lo + (hi-lo)*smooth(16,56,y)
    return field, ear


def refine_profile(v, f, n, uv):
    """按已确认的白耳侧、垂耳侧提案共用曲线配准。只改变 Z，不动正背面的 XY。"""
    curves = np.array([
        [-2,92],[-35,92],[-55,57],[-56,23],
        [-56,0],[-62,-12],[-59,-28],
        [-55,-49],[-42,-54],[-5,-54],
        [39,-54],[60,-48],[63,-28],
        [65,-14],[58,-6],[57,14],
        [55,51],[32,92],[-2,92]],float)
    t = np.linspace(0,1,257)[:,None]
    blend = np.hstack([(1-t)**3,3*t*(1-t)**2,3*t*t*(1-t),t**3])
    side = np.vstack([blend@curves[i:i+4] for i in range(0,18,3)])
    # 直接用真实三角边求侧影，避免把两耳之间的落差算成脸的厚度。
    e = np.vstack([f[:,[0,1]],f[:,[1,2]],f[:,[2,0]]])
    e = e[(uv[e,0].max(1)<.015) & (v[e,0].max(1)<16)]
    a, b = v[e[:,0]], v[e[:,1]]
    levels = np.arange(-53.,90.)
    measured = []
    for h in levels:
        ok = (a[:,1] <= h) & (b[:,1] > h)
        z = a[ok,2] + (b[ok,2]-a[ok,2])*(h-a[ok,1])/(b[ok,1]-a[ok,1])
        measured.append([min(z),max(z)])
    target = np.column_stack([np.interp(levels,p[:,1],p[:,0]) for p in
                              (side[:771][::-1],side[771:])])/.84
    # 下颌以原正面最低点收尾；耳瓣和耳根的活动空间完全锁定。
    delta = target-np.array(measured)
    delta = gaussian_filter(delta,(1.5,0))
    offsets = CubicSpline(levels,delta)
    def shift(x,y,z):
        d = offsets(np.clip(y,levels[0],levels[-1]))
        chin = smooth(-56,-46,y)*(1-smooth(83,92,y))
        mid = smooth(4,59,np.abs(z))
        free = 1-smooth(10,43,x)*smooth(-26,1,y)*smooth(0,34,z)
        return np.where(z>0,d[:,1],d[:,0])*mid*chin*free*(1-smooth(.0,.015,uv[:,0]))
    gradients = []
    for axis in np.eye(3):
        gradients.append((shift(*(v+.01*axis).T)-shift(*(v-.01*axis).T))/.02)
    v[:,2] += shift(*v.T)
    n -= np.stack(gradients,1)*(n[:,2]/(1+gradients[2]))[:,None]
    n /= np.linalg.norm(n,axis=1,keepdims=True)


def bake():
    field, ear = volume()
    v, f, _, _ = marching_cubes(field, 0, allow_degenerate=False)
    v, f = fast_simplification.simplify(v.astype(float),f,target_count=28672)
    assert igl.is_edge_manifold(f) and not igl.boundary_loop(f).size
    assert len(v)-len(f)//2 == 2
    u = map_coordinates(ear, v.T, order=1)
    v = v*STEP+START
    uv = np.column_stack([u, smooth(.42,1,u)*(1-smooth(1,31,v[:,1]))])
    if np.einsum('ij,ij->',v[f[:,0]],np.cross(v[f[:,1]],v[f[:,2]])) < 0:
        f = f[:,::-1].copy()
    # 从同一连续距离场采法线，避免低面数三角形破坏圆弧的受光。
    n = np.stack([map_coordinates(t,((v-START)/STEP).T,order=1) for t in np.gradient(field)],1)
    n /= np.linalg.norm(n,axis=1,keepdims=True)
    refine_profile(v, f, n, uv)
    OUT.mkdir(parents=True, exist_ok=True)
    with (OUT/'turn.bin').open('wb') as out:
        out.write(struct.pack('<I',len(v)))
        for a in (v,n,uv):
            out.write(a.astype('<f4').tobytes())
        out.write(f[:,::-1].astype('<i4').tobytes())
    print('Bibi',len(v),len(f),v.min(0),v.max(0))


if __name__ == '__main__':
    bake()
