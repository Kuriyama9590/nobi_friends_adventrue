"""离线烘焙 Bibi 连续头耳网格。运行目录为仓库根目录。
用 Godot --headless --audio-driver Dummy --path game --script res://tests/bibi_bake.gd
导出截面，运行本脚本，再以相同的 Godot 命令追加 -- --pack 打包。
"""
# /// script
# requires-python = ">=3.12,<3.13"
# dependencies = ["numpy==2.5.5","scipy==1.18.1","libigl==2.6.3","scikit-image==0.26.0","fast-simplification==0.2.0"]
# ///
from pathlib import Path
import struct

import fast_simplification
import igl
import numpy as np
from scipy.ndimage import map_coordinates
from skimage.measure import marching_cubes

OUT = Path(__file__).resolve().parents[1] / 'builds/verify/nobi'
STEP = 1.6
START = np.array([-101.3, -62.3, -79.3])
END = np.array([111., 102., 129.])


def smooth(lo, hi, x):
    t = np.clip((x-lo)/(hi-lo), 0, 1)
    return t*t*(3-2*t)


def field(name, points):
    # 合并放样极点、顶脊的重复坐标，Godot 顺时针正面在 libigl 中反转。
    raw = np.fromfile(OUT / (name+'.bin'), '<f4').reshape(-1, 3).astype(float)
    v, inv = np.unique(raw.round(3), axis=0, return_inverse=True)
    f = inv.reshape(-1, 3)[:, ::-1].copy()
    f = f[(np.diff(np.sort(f), axis=1) > 0).all(axis=1)]
    assert igl.is_edge_manifold(f) and not igl.boundary_loop(f).size
    mask = ((points > v.min(0)-34) & (points < v.max(0)+34)).all(axis=1)
    dist = np.full(len(points), 40.)
    dist[mask] = igl.signed_distance(points[mask], v, f, igl.SIGNED_DISTANCE_TYPE_PSEUDONORMAL)[0]
    return dist


def bake():
    grid = np.mgrid[tuple(slice(a, b, STEP) for a, b in zip(START, END))]
    xyz = grid.reshape(3, -1).T.copy()
    head = field('head', xyz)
    ear = field('ear', xyz)
    # 耳梢与脸之间保留空气，向上逐渐增大并集的圆角半径。
    blend = .01 + 15*smooth(27, 56, xyz[:, 1])*smooth(8, 36, xyz[:, 0])*(1-.62*smooth(64, 84, xyz[:, 1]))
    w = np.clip(.5+.5*(head-ear)/blend, 0, 1)
    signed = head*(1-w)+ear*w-blend*w*(1-w)
    shape = grid.shape[1:]
    v, f, _, _ = marching_cubes(signed.reshape(shape), 0, allow_degenerate=False)
    v, f = fast_simplification.simplify(v.astype(float), f, target_count=24576)
    assert igl.is_edge_manifold(f) and not igl.boundary_loop(f).size
    assert len(v)-len(f)//2 == 2
    # U 为耳瓣的毛色权重，V 为随耳尖摆动的权重。连接处连续衰减。
    u = map_coordinates(w.reshape(shape), v.T, order=1)
    v = v*STEP+START
    weight = smooth(.42, 1., u)*(1-smooth(19, 54, v[:, 1]))
    uv = np.column_stack([u,weight])
    if np.einsum('ij,ij->',v[f[:,0]],np.cross(v[f[:,1]],v[f[:,2]])) < 0:
        f = f[:,::-1].copy()
    # 对耳弯的法线沿网格邻边做低通平滑，避免环截面变向时形成横向暗纹。
    normals = igl.per_vertex_normals(v, f)
    adj = igl.adjacency_matrix(f)
    degree = np.asarray(adj.sum(axis=1)).reshape(-1, 1)
    influence = (u*smooth(-1, 9, v[:, 1])*(1-smooth(40, 58, v[:, 1])))[:, None]
    for _ in range(15):
        normals += .68*influence*((adj @ normals)/degree-normals)
        normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    with (OUT/'joined.bin').open('wb') as out:
        out.write(struct.pack('<I', len(v)))
        for a in (v, normals, uv):
            out.write(a.astype('<f4').tobytes())
        out.write(f[:,::-1].astype('<i4').tobytes())
    print('Bibi', len(v), 'vertices', len(f), 'triangles')


if __name__ == '__main__':
    bake()
