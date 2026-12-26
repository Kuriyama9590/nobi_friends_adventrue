# -*- coding: utf-8 -*-
"""Build low-poly outfit_021 candidates from offline holiday_outfits.gd extraction.

Run (headless, single thread, muted):
  blender --background --factory-startup -noaudio -t 1 --python tools/build_holiday_outfits_blender.py -- \
    [--only=nobi,bobo] [--out-dir=<kimi_holiday26/candidates>] [--report-path=<kimi_holiday26/build_report.json>]

Only writes inside game/builds/verify/kimi_holiday26. Never touches game/art.
"""
import sys
sys.dont_write_bytecode = True

import argparse
import hashlib
import json
import math
import struct
import zlib
from pathlib import Path

import numpy as np
import bpy
from mathutils import Matrix, Vector
from mathutils.geometry import delaunay_2d_cdt

REPO = Path(__file__).resolve().parents[1]
KDIR = (REPO / "game" / "builds" / "verify" / "kimi_holiday26").resolve()
ORDER = ["nobi", "bobo", "bibi", "banban", "yesbi"]
HERO_DISPLAY = {
    "nobi": "Nobi", "bobo": "Bobo", "bibi": "Bibi",
    "banban": "Banban", "yesbi": "Yesbi",
}
TAU = 2.0 * math.pi
P_HARD_CAP_PLACEHOLDER = None
HARD_TRI_CAP = 1800
PART_TRI_CAP = 1800


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--only-ids", default="")
    ap.add_argument("--extract-dir", default=str(KDIR / "extracted"))
    ap.add_argument("--out-dir", default=str(KDIR / "candidates"))
    ap.add_argument("--report-path", default=str(KDIR / "build_report.json"))
    ap.add_argument("--budget-tris", type=int, default=1750)
    ns = ap.parse_args(argv)

    def inside_kdir(p: Path) -> Path:
        rp = p.resolve()
        rp.relative_to(KDIR)
        return rp

    ns.extract_dir = inside_kdir(Path(ns.extract_dir))
    ns.out_dir = inside_kdir(Path(ns.out_dir))
    ns.report_path = inside_kdir(Path(ns.report_path))
    selected = list(ORDER)
    if ns.only.strip():
        wanted = []
        for tok in ns.only.split(","):
            t = tok.strip().lower()
            if t.startswith("outfit_021_"):
                t = t[len("outfit_021_"):]
            if t and t not in wanted:
                wanted.append(t)
        selected = [k for k in ORDER if k in wanted]
        bad = [t for t in wanted if t not in ORDER]
        if bad:
            raise ValueError(f"unknown hero in --only: {bad}")
    if ns.only_ids.strip():
        wanted = []
        for tok in ns.only_ids.split(","):
            t = tok.strip().lower()
            if not t.startswith("outfit_021_") or t[len("outfit_021_"):] not in ORDER:
                raise ValueError(f"invalid --only-ids entry {tok}")
            k = t[len("outfit_021_"):]
            if k not in wanted:
                wanted.append(k)
        selected = [k for k in ORDER if k in wanted]
    if not selected:
        raise ValueError("empty hero selection")
    ns.heroes = selected
    return ns


def srgb_channel_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def linear_channel_to_srgb(c: float) -> int:
    c = min(1.0, max(0.0, c))
    s = 12.92 * c if c <= 0.0031308 else 1.055 * (c ** (1.0 / 2.4)) - 0.055
    return int(round(min(1.0, max(0.0, s)) * 255.0))


def hex_to_linear_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    vals = [int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return np.array([srgb_channel_to_linear(v) for v in vals], dtype=np.float64)


def to_bl(v: np.ndarray, u: float = 1.0) -> np.ndarray:
    # px (+X right, +Y up, +Z front) -> Blender (+X right, -Y front, +Z up); det > 0
    return np.column_stack((v[:, 0] * u, -v[:, 2] * u, v[:, 1] * u))


def from_bl(v: np.ndarray, u: float = 1.0) -> np.ndarray:
    return np.column_stack((v[:, 0] / u, v[:, 2] / u, -v[:, 1] / u))


def normalize_rows(a: np.ndarray, fallback=(0.0, 1.0, 0.0)) -> np.ndarray:
    out = np.array(a, dtype=np.float64, copy=True)
    ln = np.linalg.norm(out, axis=1)
    fb = np.array(fallback, dtype=np.float64)
    fb = fb / np.linalg.norm(fb)
    for i in range(len(out)):
        if ln[i] > 1e-12 and np.isfinite(ln[i]):
            out[i] /= ln[i]
        else:
            out[i] = fb
    return out


def write_png_rgb(path: Path, rgb: np.ndarray) -> None:
    # rgb uint8 shape (H, W, 3)
    h, w, _ = rgb.shape
    raw = b"".join(b"\x00" + rgb[y].tobytes() for y in range(h))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6))
    png += chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def make_weave_png(weave: int, color: str, accent: str, tex_dir: Path) -> Path:
    out = tex_dir / f"weave_{weave}_{color}_{accent}.png"
    if out.is_file():
        return out
    dye = hex_to_linear_rgb(color)
    trim = hex_to_linear_rgb(accent)
    gold = np.array([0.95, 0.60, 0.17], dtype=np.float64)
    if weave == 2:
        W, H = 11 * 32, 128
    elif weave == 3:
        W, H = 16 * 16, 8
    else:
        W, H = 46 * 8, 8
    xs = (np.arange(W, dtype=np.float64) + 0.5) / W
    ys = (np.arange(H, dtype=np.float64) + 0.5) / H
    xx, yy = np.meshgrid(xs, ys)
    if weave == 2:
        fx = np.mod(xx * 11.0, 1.0)
        fy = np.mod(yy * 2.0, 1.0)
        plaid = ((fx >= 0.32) & (fx <= 0.63)).astype(np.float64) + (fy >= 0.48).astype(np.float64)
        line = np.maximum((fy >= 0.94).astype(np.float64), (fx >= 0.92).astype(np.float64))
        t1 = np.clip(0.23 * plaid, 0.0, 1.0)[..., None]
        c = dye[None, None, :] * (1.0 - t1) + trim[None, None, :] * t1
        t2 = (0.55 * line)[..., None]
        c = c * (1.0 - t2) + gold[None, None, :] * t2
    elif weave == 3:
        st = np.abs(np.mod(xx * 16.0 + 0.5, 1.0) - 0.5)
        t = np.clip((st - 0.25) / 0.09, 0.0, 1.0)
        t = (t * t * (3.0 - 2.0 * t) * 0.16)[..., None]
        c = dye[None, None, :] * (1.0 - t) + trim[None, None, :] * t
    else:
        st = np.abs(np.mod(xx * 46.0 + 0.5, 1.0) - 0.5)
        t = np.clip((st - 0.2) / 0.28, 0.0, 1.0)
        fac = (1.0 - 0.19 * (t * t * (3.0 - 2.0 * t)))[..., None]
        c = dye[None, None, :] * fac
    rgb = np.empty((H, W, 3), dtype=np.uint8)
    for ch in range(3):
        rgb[..., ch] = np.array([linear_channel_to_srgb(float(v)) for v in c[..., ch].ravel()], dtype=np.uint8).reshape(H, W)
    write_png_rgb(out, rgb)
    return out


def read_glb_container(path: Path):
    data = Path(path).read_bytes()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF" or version != 2 or length != len(data):
        raise ValueError(f"bad GLB header {path}")
    off = 12
    gltf = None
    bin_bytes = b""
    while off < len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        off += 8
        chunk = data[off:off + clen]
        off += clen
        if ctype == 0x4E4F534A:
            gltf = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            bin_bytes = chunk
    return gltf, bin_bytes


def rig_animation_lengths(rig_path: Path) -> dict:
    gltf, _ = read_glb_container(rig_path)
    accs = gltf.get("accessors", [])
    out = {}
    for an in gltf.get("animations", []):
        mx = 0.0
        for smp in an.get("samplers", []):
            inp = accs[smp["input"]]
            m = inp.get("max")
            if m:
                mx = max(mx, float(m[0]))
        out[str(an.get("name", ""))] = round(mx, 6)
    return dict(sorted(out.items()))


def pkey(p) -> tuple:
    return (round(float(p[0]), 4), round(float(p[1]), 4), round(float(p[2]), 4))


class Island:
    def __init__(self, v, f, n, uv_c, nrm_c, pos_c, tris_orig):
        self.v = v
        self.f = f
        self.n = n
        self.uv_c = uv_c
        self.nrm_c = nrm_c
        self.pos_c = pos_c
        self.tris_orig = np.asarray(tris_orig, dtype=np.int64)
        self.nf = len(self.f)
        self.centroid = self.v.mean(0) if len(self.v) else np.zeros(3)
        self.aabb_min = self.v.min(0) if len(self.v) else np.zeros(3)
        self.aabb_max = self.v.max(0) if len(self.v) else np.zeros(3)
        self.max_dim = float((self.aabb_max - self.aabb_min).max()) if len(self.v) else 0.0


class PieceData:
    def __init__(self, info: dict, raw: bytes, u: float = 0.00502369668246446):
        self.info = info
        self.u = float(u)
        self.slot = int(info["slot"])
        self.gi = int(info["group_index"])
        self.color = info["color"]
        self.accent = info["accent"]
        self.weave = int(info["weave"])
        nv = int(info["verts"])
        nt = int(info["tris"])
        V = np.frombuffer(raw, dtype="<f4", count=nv * 3, offset=int(info["v_off"])).reshape(-1, 3).astype(np.float64)
        N = np.frombuffer(raw, dtype="<f4", count=nv * 3, offset=int(info["n_off"])).reshape(-1, 3).astype(np.float64)
        UV = np.frombuffer(raw, dtype="<f4", count=nv * 2, offset=int(info["uv_off"])).reshape(-1, 2).astype(np.float64)
        I = np.frombuffer(raw, dtype="<i4", count=nt * 3, offset=int(info["i_off"])).reshape(-1, 3).astype(np.int64)
        P0 = V[I]
        N0 = N[I]
        cr = np.cross(P0[:, 1] - P0[:, 0], P0[:, 2] - P0[:, 0])
        nd = N0.sum(axis=1)
        flip = np.einsum("ij,ij->i", cr, nd) < 0.0
        c_rows = np.arange(nt * 3, dtype=np.int64).reshape(nt, 3)
        c_rows[flip] = c_rows[flip][:, [0, 2, 1]]
        self.pos_t = V[c_rows]
        self.nrm_t = N[c_rows]
        self.uv_t = UV[c_rows]
        flat_p = self.pos_t.reshape(-1, 3)
        uniq_v, inv = np.unique(flat_p, axis=0, return_inverse=True)
        inv = inv.reshape(-1)
        F_w = inv.reshape(nt, 3)
        N_w = np.zeros((len(uniq_v), 3), dtype=np.float64)
        np.add.at(N_w, inv, self.nrm_t.reshape(-1, 3))
        N_w = normalize_rows(N_w)
        self.uniq_v = uniq_v
        self.F_w = F_w
        self.N_w = N_w
        # connected components over welded triangles
        parent = list(range(len(uniq_v)))

        def find(a):
            while parent[a] != a:
                parent[a] = parent[parent[a]]
                a = parent[a]
            return a

        for a, b, c in F_w:
            ra, rb, rc = find(int(a)), find(int(b)), find(int(c))
            parent[rb] = ra
            parent[rc] = ra
        groups = {}
        for t in range(nt):
            groups.setdefault(find(int(F_w[t, 0])), []).append(t)
        self.islands = []
        for tl in groups.values():
            t_arr = np.asarray(sorted(tl), dtype=np.int64)
            fg = F_w[t_arr]
            v_ids, inv_l = np.unique(fg.reshape(-1), return_inverse=True)
            v = uniq_v[v_ids]
            f = inv_l.reshape(-1, 3).astype(np.int64)
            n = N_w[v_ids]
            self.islands.append(Island(v, f, n, self.uv_t[t_arr], self.nrm_t[t_arr], self.pos_t[t_arr], t_arr))
        self.islands.sort(key=lambda isl: -isl.nf)


def detect_sweep_cols(isl: Island):
    uv = isl.uv_c.reshape(-1, 2)
    u = uv[:, 0]
    for cols in (6, 8):
        if np.max(np.abs(u * cols - np.round(u * cols))) < 0.02 and len(np.unique(np.round(u, 4))) <= cols + 2:
            return cols
    return None


def extract_sweep(isl: Island, cols: int, closed: bool = False):
    # Exact cross-section rings from _sweep UV lattice: u = j/cols, v = i/row_steps.
    if cols is None:
        cols = detect_sweep_cols(isl)
        if cols is None:
            return None
    uv = isl.uv_c.reshape(-1, 2)
    pos = isl.pos_c.reshape(-1, 3)
    nrm = isl.nrm_c.reshape(-1, 3)
    u = uv[:, 0]
    ku = np.round(u * cols).astype(int)
    if len(ku) == 0 or np.max(np.abs(u * cols - ku)) > 0.03:
        return None
    vr = np.round(uv[:, 1], 5)
    vs = np.unique(vr)
    row_steps = len(vs) - 1
    if row_steps < 1:
        return None
    side_tris = row_steps * 2 * cols
    if isl.nf - side_tris == 0:
        closed = True
    elif isl.nf - side_tris == 10 * cols:
        closed = False
    else:
        return None
    mi = np.searchsorted(vs, vr)
    j_idx = np.mod(ku, cols)
    if closed:
        n_rings = row_steps
        mi = np.mod(mi, row_steps)
    else:
        n_rings = row_steps + 1
    flat_id = mi * cols + j_idx
    cnt = np.zeros((n_rings * cols,), dtype=np.float64)
    psum = np.zeros((n_rings * cols, 3), dtype=np.float64)
    nsum = np.zeros((n_rings * cols, 3), dtype=np.float64)
    np.add.at(cnt, flat_id, 1.0)
    np.add.at(psum, flat_id, pos)
    np.add.at(nsum, flat_id, nrm)
    grid_p = np.zeros((n_rings, cols, 3), dtype=np.float64)
    for r in range(n_rings):
        row_c = cnt[r * cols:(r + 1) * cols]
        for j in range(cols):
            if row_c[j] > 0:
                grid_p[r, j] = psum[r * cols + j] / row_c[j]
        present_j = np.where(row_c > 0)[0]
        if len(present_j) == 0:
            return None
        for j in range(cols):
            if row_c[j] <= 0:
                # nearest present column in same ring as fallback
                best_j = min(present_j, key=lambda jj: min(abs(j - jj), cols - abs(j - jj)))
                grid_p[r, j] = psum[r * cols + best_j] / row_c[best_j]
    centers = grid_p.mean(axis=1)
    cross_pts = [grid_p[r].copy() for r in range(n_rings)]
    radii = np.array([float(np.mean(np.linalg.norm(grid_p[r] - centers[r][None, :], axis=1)))
                     for r in range(n_rings)], dtype=np.float64)
    # Cross-section frame from phi=0 (+wdir) and phi=TAU/cols (+nn sin component).
    d0 = grid_p[:, 0, :] - centers
    hw = np.linalg.norm(d0, axis=1)
    wdir = normalize_rows(d0, fallback=(1.0, 0.0, 0.0))
    s1 = math.sin(TAU / float(cols))
    hts = []
    nns = []
    for r in range(n_rings):
        rem = (grid_p[r, 1, :] - centers[r]) if cols >= 2 else (d0[r] * 0.0)
        rem = rem - wdir[r] * float(np.dot(rem, wdir[r]))
        ln = float(np.linalg.norm(rem))
        if ln > 1e-8 and s1 > 1e-6:
            nns.append(rem / ln)
            hts.append(ln / s1)
        else:
            nns.append(np.array([0.0, 1.0, 0.0]))
            hts.append(hw[r])
    return {
        "centers": centers,
        "cross_pts": cross_pts,
        "radii": np.array(radii, dtype=np.float64),
        "cols": cols,
        "closed": bool(closed),
        "wdirs": wdir,
        "nns": np.array(nns, dtype=np.float64),
        "hws": np.maximum(1e-4, hw),
        "hts": np.maximum(1e-4, np.array(hts, dtype=np.float64)),
        "row_steps": row_steps,
    }


def orient_chunk_faces(ch: dict) -> dict:
    v, f = ch["v"], ch["f"]
    uvs, nrm = ch["uvs"], ch["nrm"]
    for i in range(len(f)):
        a, b, c = v[f[i, 0]], v[f[i, 1]], v[f[i, 2]]
        gn = np.cross(b - a, c - a)
        nt = nrm[i].mean(axis=0)
        if np.dot(gn, nt) < 0.0:
            f[i] = [f[i, 0], f[i, 2], f[i, 1]]
            uvs[i] = uvs[i][[0, 2, 1]]
            nrm[i] = nrm[i][[0, 2, 1]]
    return ch


def make_chunk(v, faces, uvs, nrms, mat_key, label="") -> dict:
    ch = {
        "v": np.asarray(v, dtype=np.float64),
        "f": np.asarray(faces, dtype=np.int64).reshape(-1, 3),
        "uvs": np.asarray(uvs, dtype=np.float64).reshape(-1, 3, 2),
        "nrm": np.asarray(nrms, dtype=np.float64).reshape(-1, 3, 3),
        "mat_key": mat_key,
        "label": label,
    }
    if len(ch["f"]):
        orient_chunk_faces(ch)
    return ch


def path_tangents(C: np.ndarray, closed: bool) -> np.ndarray:
    M = len(C)
    T = np.zeros_like(C)
    if closed and M > 2:
        for k in range(M):
            T[k] = C[(k + 1) % M] - C[(k - 1) % M]
    else:
        for k in range(M):
            a = max(0, k - 1)
            b = min(M - 1, k + 1)
            T[k] = C[b] - C[a]
    return normalize_rows(T, fallback=(0.0, 0.0, 1.0))


def make_ribbon_chunk(C, n_out, hw, mat_key, closed=True, lift=0.0, width_scale=1.0,
                      min_hw=0.3, wdir_override=None, label="ribbon") -> dict:
    C = np.asarray(C, dtype=np.float64)
    M = len(C)
    n_out = normalize_rows(n_out)
    lift_arr = np.broadcast_to(np.asarray(lift, dtype=np.float64), (M,))
    hw_arr = np.maximum(min_hw, np.asarray(hw, dtype=np.float64) * width_scale)
    Cc = C + n_out * lift_arr[:, None]
    T = path_tangents(Cc, closed)
    n_o = n_out - T * np.einsum("ij,ij->i", n_out, T)[:, None]
    n_o = normalize_rows(n_o, fallback=(0.0, 1.0, 0.0))
    if wdir_override is not None:
        W = np.asarray(wdir_override, dtype=np.float64)
        W = W - n_o * np.einsum("ij,ij->i", W, n_o)[:, None]
        W = normalize_rows(W, fallback=(0.0, 1.0, 0.0))
    else:
        W = normalize_rows(np.cross(T, n_o), fallback=(0.0, 1.0, 0.0))
    L = Cc - hw_arr[:, None] * W
    R = Cc + hw_arr[:, None] * W
    v = np.empty((2 * M, 3), dtype=np.float64)
    v[0::2] = L
    v[1::2] = R
    n_quads = M if closed else M - 1
    faces, uvs, nrms = [], [], []
    for k in range(n_quads):
        j = (k + 1) % M
        u0 = k / float(n_quads)
        u1 = (k + 1) / float(n_quads)
        faces.append([2 * k, 2 * k + 1, 2 * j + 1])
        uvs.append([[u0, 0.0], [u0, 1.0], [u1, 1.0]])
        nrms.append([n_o[k], n_o[k], n_o[j]])
        faces.append([2 * k, 2 * j + 1, 2 * j])
        uvs.append([[u0, 0.0], [u1, 1.0], [u1, 0.0]])
        nrms.append([n_o[k], n_o[j], n_o[j]])
    return make_chunk(v, faces, uvs, nrms, mat_key, label)


def ring_frame(centers_loop: np.ndarray, axis_hint=(0.0, 1.0, 0.0)):
    c = centers_loop.mean(0)
    cov = np.cov((centers_loop - c).T)
    _, evec = np.linalg.eigh(cov)
    w = evec[:, 0]
    hint = np.asarray(axis_hint, dtype=np.float64)
    if np.dot(w, hint) < 0:
        w = -w
    w = w / np.linalg.norm(w)
    e1 = np.array([1.0, 0.0, 0.0]) - w * w[0]
    if np.linalg.norm(e1) < 1e-4:
        e1 = np.array([0.0, 1.0, 0.0]) - w * w[1]
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(w, e1)
    # choose e2 pointing generally toward +Z so atan2(u, v) matches s.pt angle a
    if e2[2] < 0:
        e2 = -e2
        e1 = -e1
    c0 = np.array([c[0], c[1], c[2]])
    return w, e1, e2, c0


def interp_closed_loop(arr: np.ndarray, frac_idx: np.ndarray) -> np.ndarray:
    # arr shape (P, ...) periodic of period P
    P = len(arr)
    idx = np.mod(frac_idx, P)
    i0 = np.floor(idx).astype(int) % P
    i1 = (i0 + 1) % P
    fr = (idx - np.floor(idx)).reshape((-1,) + (1,) * (arr.ndim - 1))
    return (1.0 - fr) * arr[i0] + fr * arr[i1]


def interp_open_arr(arr: np.ndarray, idx: np.ndarray) -> np.ndarray:
    idx = np.clip(idx, 0.0, len(arr) - 1.0)
    i0 = np.floor(idx).astype(int)
    i1 = np.minimum(i0 + 1, len(arr) - 1)
    fr = (idx - i0).reshape((-1,) + (1,) * (arr.ndim - 1))
    return (1.0 - fr) * arr[i0] + fr * arr[i1]


def body_sweep_ribbon(swp: dict, mat_key: str, mode="uniform", n_seg=36, step_angle=None, phase0=0.0,
                      lift_frac=0.65, width_scale=1.1, min_hw=0.35, label="body_sweep") -> dict:
    centers = swp["centers"]
    radii = swp["radii"]
    closed = bool(np.linalg.norm(centers[0] - centers[-1]) < 0.15 and len(centers) > 10)
    a_unw = np.unwrap(np.arctan2(centers[:, 0], centers[:, 2]))
    if a_unw[-1] < a_unw[0]:
        centers = centers[::-1].copy()
        radii = radii[::-1].copy()
        a_unw = np.unwrap(np.arctan2(centers[:, 0], centers[:, 2]))
    da = float(np.median(np.diff(a_unw)))
    if abs(da) < 1e-6:
        da = TAU / 144.0
    a0 = a_unw[0]
    a1 = a_unw[-1]
    if closed:
        span = TAU
        a_last = a0 + span
    else:
        a_last = a1
    if mode == "grid":
        step = step_angle if step_angle else (TAU / n_seg)
        if closed:
            k0 = int(round((a0 - phase0) / step))
            a_t = np.array([phase0 + (k0 + i) * step for i in range(n_seg)], dtype=np.float64)
        else:
            k_min = int(math.ceil((a0 - 0.015 - phase0) / step))
            k_max = int(math.floor((a_last + 0.015 - phase0) / step))
            a_t = np.array([phase0 + k * step for k in range(k_min, k_max + 1)], dtype=np.float64)
            if len(a_t) < 2:
                a_t = np.linspace(a0, a_last, 3)
    else:
        if closed:
            a_t = a0 + np.arange(n_seg, dtype=np.float64) * (TAU / n_seg)
        else:
            a_t = np.linspace(a0, a_last, n_seg + 1)
    j_idx = (a_t - a0) / da
    C = interp_open_arr(centers, j_idx)
    hw = interp_open_arr(radii[:, None], j_idx)[:, 0]
    # outward radial direction from body axis in horizontal-ish plane, orthogonalized to tangent
    n_out = np.column_stack((C[:, 0], np.zeros(len(C)), C[:, 2]))
    n_out = normalize_rows(n_out, fallback=(0.0, 0.0, 1.0))
    T = path_tangents(C, closed)
    n_out = normalize_rows(n_out - T * np.einsum("ij,ij->i", n_out, T)[:, None], fallback=(0.0, 0.0, 1.0))
    lift = np.maximum(0.12, lift_frac * hw)
    return make_ribbon_chunk(C, n_out, hw, mat_key, closed=closed, lift=lift,
                             width_scale=width_scale, min_hw=min_hw, label=label)


def tail_rim_chunk(swp: dict, mat_key: str, N=32, lift_px=1.25, label="tail_rim") -> dict:
    centers = swp["centers"]
    radii = swp["radii"]
    M = len(centers)
    idx = np.arange(N, dtype=np.float64) * (M / float(N))
    C = interp_closed_loop(centers, idx)
    hw = interp_closed_loop(radii[:, None], idx)[:, 0]
    c0 = C.mean(0)
    cov = np.cov((C - c0).T)
    _, evec = np.linalg.eigh(cov)
    w = evec[:, 0]
    if w[2] > 0:  # back tail hole outward normal points toward -Z
        w = -w
    w /= np.linalg.norm(w)
    rel = C - c0
    rad = rel - w[None, :] * (rel @ w)[:, None]
    W = normalize_rows(rad, fallback=(1.0, 0.0, 0.0))
    n_out = np.tile(w[None, :], (N, 1))
    return make_ribbon_chunk(C, n_out, hw, mat_key, closed=True, lift=lift_px,
                             width_scale=1.05, min_hw=1.1, wdir_override=W, label=label)


def cord_loop_ribbon(swp: dict, mat_key: str, N=None, lift_frac=0.62, width_scale=1.12,
                     min_hw=0.5, axis_hint=(0.0, 1.0, 0.0), label="cord_loop") -> dict:
    centers = swp["centers"]
    ctrl = centers[0::3]
    radii = swp["radii"][0::3]
    if len(ctrl) >= 4 and np.linalg.norm(ctrl[0] - ctrl[-1]) < 0.2:
        ctrl = ctrl[:-1].copy()
        radii = radii[:-1].copy()
    if N is None:
        N = len(ctrl)
    frac = np.arange(N, dtype=np.float64) * (len(ctrl) / float(N))
    C = interp_closed_loop(ctrl, frac)
    hw = interp_closed_loop(radii[:, None], frac)[:, 0]
    c0 = ctrl.mean(0)
    cov = np.cov((ctrl - c0).T)
    _, evec = np.linalg.eigh(cov)
    w = evec[:, 0]
    if np.dot(w, np.asarray(axis_hint, dtype=np.float64)) < 0:
        w = -w
    w /= np.linalg.norm(w)
    rel = C - c0
    n_out = rel - w[None, :] * (rel @ w)[:, None]
    n_out = normalize_rows(n_out, fallback=(0.0, 0.0, 1.0))
    T = path_tangents(C, True)
    n_out = normalize_rows(n_out - T * np.einsum("ij,ij->i", n_out, T)[:, None], fallback=(0.0, 0.0, 1.0))
    lift = lift_frac * hw
    return make_ribbon_chunk(C, n_out, hw, mat_key, closed=True, lift=lift,
                             width_scale=width_scale, min_hw=min_hw, label=label)


def catmull_rom_open(pts: np.ndarray, samples_per_seg: int) -> np.ndarray:
    count = len(pts)
    path = []
    for i in range(count - 1):
        p1 = pts[i]
        p2 = pts[i + 1]
        p0 = pts[i - 1] if i > 0 else (pts[0] + (pts[0] - pts[1]))
        p3 = pts[i + 2] if i + 2 < count else (pts[count - 1] + (pts[count - 1] - pts[count - 2]))
        for s in range(samples_per_seg):
            t = float(s) / samples_per_seg
            t2, t3 = t * t, t * t * t
            v = 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                       + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
            path.append(v)
    path.append(pts[-1])
    return np.array(path, dtype=np.float64)


def antler_tube_chunk(swp: dict, mat_key: str, m=5) -> dict:
    centers = swp["centers"]
    ctrl = centers[0::3]
    if len(ctrl) < 2:
        raise ValueError("antler sweep too few controls")
    samples = 2 if len(ctrl) > 2 else 1
    path = catmull_rom_open(ctrl, samples)
    K = len(path)
    r = float(np.median(swp["radii"]))
    T = path_tangents(path, False)
    frame_n = np.tile(np.array([[0.0, 0.0, 1.0]]), (K, 1))
    nn = normalize_rows(frame_n - T * np.einsum("ij,ij->i", frame_n, T)[:, None], fallback=(0.0, 0.0, 1.0))
    wd = normalize_rows(np.cross(T, nn), fallback=(1.0, 0.0, 0.0))
    phi = np.pi * 0.5 + TAU * (np.arange(m, dtype=np.float64) + 0.5) / m
    cp, sp = np.cos(phi), np.sin(phi)
    verts, vnorms = [], []
    for i in range(K):
        ring_v = path[i][None, :] + r * (cp[:, None] * wd[i][None, :] + sp[:, None] * nn[i][None, :])
        ring_n = cp[:, None] * wd[i][None, :] + sp[:, None] * nn[i][None, :]
        for j in range(m):
            verts.append(ring_v[j])
            vnorms.append(ring_n[j])
    faces, uvs, nrms = [], [], []
    for i in range(K - 1):
        for j in range(m):
            j2 = (j + 1) % m
            a, b = i * m + j, i * m + j2
            c, d = (i + 1) * m + j2, (i + 1) * m + j
            u0, u1 = j / float(m), (j + 1) / float(m)
            v0, v1 = i / float(K - 1), (i + 1) / float(K - 1)
            faces.append([a, b, c])
            uvs.append([[u0, v0], [u1, v0], [u1, v1]])
            nrms.append([vnorms[a], vnorms[b], vnorms[c]])
            faces.append([a, c, d])
            uvs.append([[u0, v0], [u1, v1], [u0, v1]])
            nrms.append([vnorms[a], vnorms[c], vnorms[d]])
    c_start = len(verts)
    verts.append(path[0].copy())
    vnorms.append(-T[0])
    c_end = len(verts)
    verts.append(path[-1].copy())
    vnorms.append(T[-1])
    for j in range(m):
        j2 = (j + 1) % m
        faces.append([c_start, j, j2])
        uvs.append([[0.5, 0.5], [0.0, 0.0], [1.0, 0.0]])
        nrms.append([T[0] * -1.0, T[0] * -1.0, T[0] * -1.0])
        base = (K - 1) * m
        faces.append([c_end, base + j2, base + j])
        uvs.append([[0.5, 0.5], [1.0, 0.0], [0.0, 0.0]])
        nrms.append([T[-1], T[-1], T[-1]])
    return make_chunk(np.array(verts), faces, uvs, nrms, mat_key, "antler_tube")


def vein_chunk(isl: Island, leaf_center: np.ndarray, mat_key: str, n_seg=3) -> dict:
    swp = extract_sweep(isl, cols=8)
    if swp is not None and len(swp["centers"][0::3]) >= 3:
        c = swp["centers"][0::3]
        c0, c1, c2 = c[0], c[1], c[2]
        ts = np.linspace(0.0, 1.0, n_seg + 1)
        C = np.array([((1 - t) ** 2) * c0 + 2 * (1 - t) * t * c1 + (t ** 2) * c2 for t in ts])
        hw = np.full(len(C), float(np.median(swp["radii"])))
    else:
        C = np.linspace(isl.aabb_min, isl.aabb_max, n_seg + 1)
        hw = np.full(len(C), 0.6)
    out = C[len(C) // 2] - leaf_center
    if np.linalg.norm(out) < 1e-3:
        out = np.array([0.0, 0.0, 1.0])
    n_out = normalize_rows(np.tile(out[None, :], (len(C), 1)))
    T = path_tangents(C, False)
    n_out = normalize_rows(n_out - T * np.einsum("ij,ij->i", n_out, T)[:, None], fallback=(0.0, 0.0, 1.0))
    lift = 0.6 * hw
    return make_ribbon_chunk(C, n_out, hw, mat_key, closed=False, lift=lift,
                             width_scale=1.15, min_hw=0.42, label="vein")


def extract_loft_rows(isl: Island):
    for rcount in range(3, 12):
        rs = rcount - 1
        if isl.nf % (2 * rs) != 0:
            continue
        nc = isl.nf // (2 * rs)
        if nc < 8:
            continue
        Q = []
        ok = True
        for q in range(rs * nc):
            pts = isl.pos_c[2 * q:2 * q + 2].reshape(-1, 3)
            s = {pkey(p) for p in pts}
            if len(s) != 4:
                ok = False
                break
            Q.append(s)
        if not ok:
            continue
        U = []
        for p in range(rs):
            u = set()
            for j in range(nc):
                u |= Q[p * nc + j]
            U.append(u)
        G = []
        good = True
        for r in range(rcount):
            if r == 0:
                s = U[0] - U[1]
            elif r == rcount - 1:
                s = U[rs - 1] - U[rs - 2]
            else:
                s = U[r - 1] & U[r]
            if len(s) != nc:
                good = False
                break
            arr = np.array(sorted(s), dtype=np.float64)
            ang = np.mod(np.arctan2(arr[:, 0], arr[:, 2]), TAU)
            G.append(arr[np.argsort(ang)])
        if good:
            return G, nc
    return None, 0


def loft_outer_band_chunk(isl: Island, mat_key: str, row_lo=1, row_hi=2, N=48, lift_px=0.15) -> dict:
    G, nc = extract_loft_rows(isl)
    if G is None:
        raise ValueError("loft row extraction failed")
    Plo = G[row_lo]
    Phi = G[row_hi]
    best_s, best_d = 0, 1e30
    for s in range(nc):
        d = float(np.mean(np.sum((Plo - np.roll(Phi, s, axis=0)) ** 2, axis=1)))
        if d < best_d:
            best_d, best_s = d, s
    Phi = np.roll(Phi, best_s, axis=0)
    idx = (np.arange(N, dtype=np.float64) * (nc / float(N))).astype(int) % nc
    C = 0.5 * (Plo[idx] + Phi[idx])
    delta = Phi[idx] - Plo[idx]
    hw = 0.5 * np.linalg.norm(delta, axis=1)
    W = normalize_rows(delta, fallback=(0.0, 1.0, 0.0))
    n_out = normalize_rows(np.column_stack((C[:, 0], np.zeros(N), C[:, 2])), fallback=(0.0, 0.0, 1.0))
    return make_ribbon_chunk(C, n_out, hw, mat_key, closed=True, lift=lift_px,
                             width_scale=1.0, min_hw=1.0, wdir_override=W, label="loft_band")


def axis_ring_ribbon(isl: Island, axis_hint, mat_key: str, N=20, min_hw=0.6, lift_px=0.5,
                     width_scale=1.05, label="axis_ring") -> dict:
    v, vn = isl.v, isl.n
    w = np.asarray(axis_hint, dtype=np.float64)
    w = w / np.linalg.norm(w)
    e1 = np.array([0.0, 1.0, 0.0]) - w * w[1]
    if np.linalg.norm(e1) < 1e-4:
        e1 = np.array([0.0, 0.0, 1.0]) - w * w[2]
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(w, e1)
    c0 = v.mean(0)
    rel = v - c0
    theta = np.arctan2(rel @ e1, rel @ e2)
    m_nb = max(8, min(24, int(len(v) / max(1, N) * 0.95)))
    Ms, Ns, hws, Ws, Ps = [], [], [], [], []
    for k in range(N):
        at = -math.pi + TAU * k / N
        d = np.abs(np.mod(theta - at + math.pi, TAU) - math.pi)
        idx = np.argsort(d)[:m_nb]
        Ms.append(v[idx].mean(0))
        Ns.append(vn[idx].mean(0))
        Ps.append(v[idx])
    C = np.array(Ms)
    T = path_tangents(C, True)
    n_o = []
    for k in range(N):
        M = C[k]
        rel_m = M - c0
        rad = rel_m - w * np.dot(rel_m, w)
        rad = rad / max(1e-8, np.linalg.norm(rad))
        nm = Ns[k] - np.dot(Ns[k], T[k]) * T[k]
        if np.dot(nm, rad) < 0.15 or np.linalg.norm(nm) < 1e-6:
            nm = rad
        out = 0.65 * (nm / max(1e-8, np.linalg.norm(nm))) + 0.35 * rad
        out = out - np.dot(out, T[k]) * T[k]
        out /= max(1e-8, np.linalg.norm(out))
        n_o.append(out)
    n_o = np.array(n_o)
    for k in range(N):
        wd = np.cross(T[k], n_o[k])
        wd /= max(1e-8, np.linalg.norm(wd))
        P = Ps[k]
        dw = (P - C[k]) @ wd
        hw_k = float(np.percentile(np.abs(dw - np.median(dw)), 85))
        hws.append(max(min_hw, hw_k * width_scale))
        Ws.append(wd)
    return make_ribbon_chunk(C, n_o, np.array(hws), mat_key, closed=True, lift=lift_px,
                             width_scale=1.0, min_hw=min_hw, wdir_override=np.array(Ws), label=label)


def slice_ribbon_chunk(isl: Island, mat_key: str, n_quads=4, out_ref=None, min_hw=0.3,
                       width_scale=1.05, use_orig_normal=True, extra_lift=0.0, label="slice") -> dict:
    v = isl.v
    c0 = v.mean(0)
    cov = np.cov((v - c0).T)
    _, evec = np.linalg.eigh(cov)
    d = evec[:, -1]
    if out_ref is None:
        out_ref = np.array([c0[0], 0.0, c0[2]])
        if np.linalg.norm(out_ref) < 1e-4:
            out_ref = np.array([0.0, 0.0, 1.0])
    out_ref = np.asarray(out_ref, dtype=np.float64)
    out_ref = out_ref / np.linalg.norm(out_ref)
    if use_orig_normal:
        nd = isl.n @ out_ref
        front = nd > 0.12
        if front.sum() < max(6, int(0.2 * len(v))):
            front = nd >= np.percentile(nd, 50)
        vf, nf = v[front], isl.n[front]
    else:
        vf, nf = v, np.tile(out_ref[None, :], (len(v), 1))
    s = (vf - c0) @ d
    s_min, s_max = float(np.percentile(s, 1)), float(np.percentile(s, 99))
    span = max(0.5, s_max - s_min)
    step = span / max(1, n_quads)
    tol = max(0.65 * step, 0.06 * span, 0.25)
    s_pos = np.linspace(s_min, s_max, n_quads + 1)
    Cs, Ns, HWs, Ws = [], [], [], []
    for st in s_pos:
        sel = np.where(np.abs(s - st) <= tol)[0]
        if len(sel) < 4:
            sel = np.argsort(np.abs(s - st))[:min(len(v), 8)]
        P = vf[sel]
        M = P.mean(0)
        nk = nf[sel].mean(0)
        nk = nk / max(1e-8, np.linalg.norm(nk))
        Cs.append(M)
        Ns.append(nk)
        # placeholder width filled after tangent known
        HWs.append(P)
    C = np.array(Cs)
    T = path_tangents(C, False)
    Ws, HW_list = [], []
    for k in range(len(C)):
        nk = Ns[k]
        nk = nk - np.dot(nk, T[k]) * T[k]
        nk = nk / max(1e-8, np.linalg.norm(nk))
        Ns[k] = nk
        wdir = np.cross(nk, T[k])
        wdir /= max(1e-8, np.linalg.norm(wdir))
        P = HWs[k]
        wp = (P - C[k]) @ wdir
        med_w = float(np.median(wp))
        hw_k = 0.5 * float(np.percentile(wp, 95) - np.percentile(wp, 5)) * width_scale
        C[k] = C[k] + wdir * med_w + nk * (0.06 + extra_lift)
        Ws.append(wdir)
        HW_list.append(max(min_hw, hw_k))
    return make_ribbon_chunk(C, np.array(Ns), np.array(HW_list), mat_key, closed=False, lift=0.0,
                             width_scale=1.0, min_hw=min_hw, wdir_override=np.array(Ws), label=label)


def disc_chunk(isl: Island, mat_key: str, nseg=6) -> dict:
    v = isl.v
    M = v.mean(0)
    n_out = np.array([M[0], 0.0, M[2]])
    if np.linalg.norm(n_out) < 1e-4:
        n_out = np.array([0.0, 0.0, 1.0])
    n_out = n_out / np.linalg.norm(n_out)
    h = (v - M) @ n_out
    ht = 0.5 * float(np.percentile(h, 95) - np.percentile(h, 5))
    C_disc = M + n_out * (0.72 * ht)
    e1 = np.cross(n_out, np.array([0.0, 1.0, 0.0]))
    if np.linalg.norm(e1) < 1e-4:
        e1 = np.cross(n_out, np.array([1.0, 0.0, 0.0]))
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(n_out, e1)
    rel = v - M
    rr = np.linalg.norm(rel - h[:, None] * n_out[None, :], axis=1)
    rad = max(0.6, float(np.percentile(rr, 92)))
    verts = [C_disc]
    for k in range(nseg):
        a = TAU * k / nseg
        verts.append(C_disc + rad * (math.cos(a) * e1 + math.sin(a) * e2))
    faces, uvs, nrms = [], [], []
    for k in range(nseg):
        k2 = (k + 1) % nseg + 1
        faces.append([0, k + 1, k2])
        uvs.append([[0.5, 0.5], [0.0, 0.0], [1.0, 0.0]])
        nrms.append([n_out, n_out, n_out])
    return make_chunk(np.array(verts), faces, uvs, nrms, mat_key, "disc")


def build_decimate_chunk(isl: Island, target: int, u: float, mat_key, label="dec") -> dict:
    n0 = len(isl.f)
    target = max(4, int(round(target)))
    if n0 <= target:
        ch = {
            "v": isl.v.copy(),
            "f": isl.f.copy(),
            "uvs": isl.uv_c.copy(),
            "nrm": isl.nrm_c.copy(),
            "mat_key": mat_key,
            "label": label + "_orig",
        }
        return orient_chunk_faces(ch)

    vb = to_bl(isl.v, u)
    me = bpy.data.meshes.new("__dec_tmp_me")
    me.from_pydata(vb.tolist(), [], isl.f.tolist())
    me.update()
    if len(me.polygons) != n0 or len(me.loops) != 3 * n0:
        bpy.data.meshes.remove(me)
        raise RuntimeError(f"unexpected decimate input topology {len(me.polygons)} != {n0}")
    uvl = me.uv_layers.new(name="UVMap")
    for pi, poly in enumerate(me.polygons):
        fverts = isl.f[pi].tolist()
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            ci = fverts.index(vi)
            uv = isl.uv_c[pi, ci]
            uvl.data[li].uv = (float(uv[0]), float(1.0 - uv[1]))
    for poly in me.polygons:
        poly.use_smooth = True

    obj = bpy.data.objects.new("__dec_tmp_obj", me)
    bpy.context.scene.collection.objects.link(obj)
    me2 = None
    try:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new(name="Decimate", type="DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = min(1.0, max(0.004, float(target) / float(n0)))
        mod.use_symmetry = False
        if hasattr(mod, "use_collapse_triangulate"):
            mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        me2 = obj.data
        me2.update()
        v2_bl = np.array([tuple(v.co) for v in me2.vertices], dtype=np.float64)
        v2_px = from_bl(v2_bl, u)
        uv2 = me2.uv_layers.active
        cn_arr = None
        if hasattr(me2, "corner_normals") and len(me2.corner_normals) == len(me2.loops):
            cn_arr = np.array([tuple(c.vector) for c in me2.corner_normals], dtype=np.float64)
        faces, uvs, nrms, loop_ids_all = [], [], [], []
        for poly in me2.polygons:
            pv = list(poly.vertices)
            pl = list(poly.loop_indices)
            if len(pv) < 3:
                continue
            for k in range(1, len(pv) - 1):
                faces.append([pv[0], pv[k], pv[k + 1]])
                lids = [pl[0], pl[k], pl[k + 1]]
                loop_ids_all.extend(lids)
                if uv2 is not None:
                    uvs.append([[float(uv2.data[l].uv[0]), float(1.0 - uv2.data[l].uv[1])] for l in lids])
                else:
                    uvs.append([[0.0, 0.0], [0.5, 0.0], [0.0, 1.0]])
                if cn_arr is not None:
                    nb = cn_arr[lids]
                    nrms.append(from_bl(nb, 1.0).tolist())
                else:
                    nrms.append([[0.0, 0.0, 0.0]] * 3)
        faces = np.asarray(faces, dtype=np.int64).reshape(-1, 3)
        uvs = np.asarray(uvs, dtype=np.float64).reshape(-1, 3, 2)
        nrms = np.asarray(nrms, dtype=np.float64).reshape(-1, 3, 3)
        if cn_arr is None and len(faces):
            vn = np.zeros_like(v2_px)
            a, b, c = v2_px[faces[:, 0]], v2_px[faces[:, 1]], v2_px[faces[:, 2]]
            fn = np.cross(b - a, c - a)
            for col in range(3):
                np.add.at(vn, faces[:, col], fn)
            vn = normalize_rows(vn)
            nrms = vn[faces]
        nrms = normalize_rows(nrms.reshape(-1, 3), fallback=(0.0, 0.0, 1.0)).reshape(-1, 3, 3)
        if len(faces):
            a, b, c = v2_px[faces[:, 0]], v2_px[faces[:, 1]], v2_px[faces[:, 2]]
            area2 = np.linalg.norm(np.cross(b - a, c - a), axis=1)
            keep = area2 > 1e-5
            faces, uvs, nrms = faces[keep], uvs[keep], nrms[keep]
        if len(faces):
            v_ids, inv_l = np.unique(faces.reshape(-1), return_inverse=True)
            v_comp = v2_px[v_ids]
            f_comp = inv_l.reshape(-1, 3).astype(np.int64)
        else:
            v_comp, f_comp = v2_px[:3], np.array([[0, 1, 2]], dtype=np.int64)
        return make_chunk(v_comp, f_comp, uvs, nrms, mat_key, label)
    finally:
        bpy.data.objects.remove(obj, do_unlink=True)
        if me2 is not None and me2 != me and me2.users == 0:
            bpy.data.meshes.remove(me2)
        if me.users == 0:
            bpy.data.meshes.remove(me)


class _TriSoup:
    """Accumulates independent triangles in px space; drops zero-area slivers."""

    def __init__(self, mat_key, label="chunk"):
        self.mat_key = mat_key
        self.label = label
        self.v = []
        self.n = []
        self.uv = []

    def tri(self, p0, p1, p2, n0, n1, n2, uv0=(0.0, 0.0), uv1=(0.5, 0.0), uv2=(0.5, 1.0)):
        p0 = np.asarray(p0, dtype=np.float64)
        p1 = np.asarray(p1, dtype=np.float64)
        p2 = np.asarray(p2, dtype=np.float64)
        cr = np.cross(p1 - p0, p2 - p0)
        if float(np.dot(cr, cr)) < 1e-10:
            return
        self.v.append((p0, p1, p2))
        self.n.append((np.asarray(n0, dtype=np.float64), np.asarray(n1, dtype=np.float64), np.asarray(n2, dtype=np.float64)))
        self.uv.append((uv0, uv1, uv2))

    def build(self):
        if not self.v:
            return make_chunk(np.zeros((0, 3)), np.zeros((0, 3), dtype=np.int64),
                              np.zeros((0, 3, 2)), np.zeros((0, 3, 3)), self.mat_key, self.label)
        v = np.asarray(self.v, dtype=np.float64).reshape(-1, 3)
        nrm = normalize_rows(np.asarray(self.n, dtype=np.float64).reshape(-1, 3)).reshape(-1, 3, 3)
        uvs = np.asarray(self.uv, dtype=np.float64).reshape(-1, 3, 2)
        f = np.arange(len(v), dtype=np.int64).reshape(-1, 3)
        return make_chunk(v, f, uvs, nrm, self.mat_key, self.label)


def extract_loft_grid(isl: Island):
    """Recover exact (row m, col k) lattice of a _loft/_loft_shell island via UV."""
    uv = isl.uv_c.reshape(-1, 2)
    pos = isl.pos_c.reshape(-1, 3)
    nrm = isl.nrm_c.reshape(-1, 3)
    u = uv[:, 0]
    nseg = None
    for cand in (32, 48, 56, 72, 96, 112, 144):
        ku = u * cand
        if np.max(np.abs(ku - np.round(ku))) < 0.015:
            nseg = cand
            break
    if nseg is None:
        return None
    ku_raw = np.round(u * nseg).astype(int)
    k_mod = np.mod(ku_raw, nseg)
    vr = np.round(uv[:, 1], 5)
    vs = np.unique(vr)
    rcount = len(vs)
    if rcount < 2 or len(np.unique(k_mod)) < max(8, int(0.4 * nseg)):
        return None
    mi = np.searchsorted(vs, vr)
    flat_id = mi * nseg + k_mod
    cnt = np.zeros((rcount * nseg,), dtype=np.float64)
    psum = np.zeros((rcount * nseg, 3), dtype=np.float64)
    nsum = np.zeros((rcount * nseg, 3), dtype=np.float64)
    np.add.at(cnt, flat_id, 1.0)
    np.add.at(psum, flat_id, pos)
    np.add.at(nsum, flat_id, nrm)
    P = np.zeros((rcount, nseg, 3), dtype=np.float64)
    N = np.zeros((rcount, nseg, 3), dtype=np.float64)
    present = np.zeros((rcount, nseg), dtype=bool)
    for m in range(rcount):
        row_c = cnt[m * nseg:(m + 1) * nseg]
        has = np.where(row_c > 0)[0]
        if len(has) == 0:
            return None
        for k in range(nseg):
            if row_c[k] > 0:
                P[m, k] = psum[m * nseg + k] / row_c[k]
                N[m, k] = nsum[m * nseg + k] / row_c[k]
                present[m, k] = True
        ang_all = np.arange(nseg, dtype=np.float64) * (TAU / float(nseg))
        for k in range(nseg):
            if row_c[k] <= 0:
                d_ang = np.abs(np.mod(ang_all - k * (TAU / float(nseg)) + math.pi, TAU) - math.pi)
                best_k = int(has[int(np.argmin(d_ang[has]))])
                P[m, k] = P[m, best_k]
                N[m, k] = N[m, best_k]
    N = normalize_rows(N.reshape(-1, 3)).reshape(rcount, nseg, 3)
    quads = set()
    n_quads = isl.nf // 2
    for q in range(n_quads):
        uv_q = isl.uv_c[2 * q:2 * q + 2].reshape(-1, 2)
        k_raw = np.round(uv_q[:, 0] * nseg).astype(int)
        v_q = np.round(uv_q[:, 1], 5)
        m_q = np.searchsorted(vs, v_q)
        qj = int(k_raw.min())
        mi_q = int(m_q.min())
        if 0 <= qj < nseg and 0 <= mi_q < rcount - 1:
            quads.add((mi_q, qj))
    return {"nseg": nseg, "rcount": rcount, "P": P, "N": N, "present": present, "quads": quads}


def loft_resample_chunk(isl: Island, mat_key: str, N: int = 32, rows=None, col_phase=0.0,
                        lift_px: float = 0.0, push_dir: str = "radial", quad_min_cover: float = 0.45,
                        tip_radius: float = 0.6, label: str = "loft") -> dict:
    lg = extract_loft_grid(isl)
    if lg is None:
        raise RuntimeError(f"loft lattice extract failed for island nf={isl.nf} label={label}")
    nseg, rcount = lg["nseg"], lg["rcount"]
    N = min(int(N), nseg)
    CI = []
    for j in range(N):
        kk = int(round(float(col_phase) + j * (nseg / float(N)))) % nseg
        if kk not in CI:
            CI.append(kk)
    N = len(CI)
    if rows is None:
        RI = list(range(rcount))
    else:
        RI = sorted(set(int(r) for r in rows if 0 <= int(r) < rcount))
    if len(RI) < 2:
        raise RuntimeError(f"loft rows < 2 for {label}")

    Vg = np.zeros((len(RI), N, 3), dtype=np.float64)
    Ng = np.zeros((len(RI), N, 3), dtype=np.float64)
    for i, m in enumerate(RI):
        for j, k in enumerate(CI):
            p = lg["P"][m, k]
            if push_dir == "normal":
                d = lg["N"][m, k]
            else:
                d = np.array([p[0], 0.0, p[2]], dtype=np.float64)
                if np.linalg.norm(d) < 1e-6:
                    d = np.array([0.0, 0.0, 1.0])
            d = d / max(1e-12, float(np.linalg.norm(d)))
            Vg[i, j] = p + d * float(lift_px)
            Ng[i, j] = lg["N"][m, k]

    collapse = [False] * len(RI)
    tip_n = {}
    for idx_r in (0, len(RI) - 1):
        m = RI[idx_r]
        pts = lg["P"][m]
        c_mean = pts.mean(axis=0)
        spread = float(np.mean(np.linalg.norm(pts - c_mean[None, :], axis=1)))
        if tip_radius > 0 and spread < tip_radius:
            collapse[idx_r] = True
            nn_m = normalize_rows(lg["N"][m].mean(axis=0, keepdims=True), fallback=(0.0, 1.0, 0.0))[0]
            tip_n[idx_r] = nn_m
    for idx_r in range(len(RI)):
        if collapse[idx_r]:
            c_pos = Vg[idx_r].mean(axis=0)
            for j in range(N):
                Vg[idx_r, j] = c_pos
                Ng[idx_r, j] = tip_n[idx_r]

    soup = _TriSoup(mat_key, label)
    quads = lg["quads"]
    for i in range(len(RI) - 1):
        m_lo, m_hi = RI[i], RI[i + 1]
        for j in range(N):
            j2 = (j + 1) % N
            k0 = CI[j]
            k_hi = CI[j2] if j2 != 0 else nseg
            total_q = max(1, (m_hi - m_lo) * max(1, k_hi - k0))
            present_q = sum(1 for mi in range(m_lo, m_hi) for qj in range(k0, max(k0 + 1, k_hi)) if (mi, qj) in quads)
            if present_q <= 0 or present_q < quad_min_cover * total_q:
                continue
            u0 = float(CI[j]) / float(nseg)
            u1 = float(CI[j2]) / float(nseg) if j2 != 0 else 1.0
            v0 = float(m_lo) / float(rcount - 1)
            v1 = float(m_hi) / float(rcount - 1)
            pA, pB = Vg[i, j], Vg[i + 1, j]
            pC, pD = Vg[i + 1, j2], Vg[i, j2]
            nA, nB = Ng[i, j], Ng[i + 1, j]
            nC, nD = Ng[i + 1, j2], Ng[i, j2]
            soup.tri(pA, pB, pC, nA, nB, nC, (u0, v0), (u0, v1), (u1, v1))
            soup.tri(pA, pC, pD, nA, nC, nD, (u0, v0), (u1, v1), (u1, v0))
    return soup.build()


def arch_trim(swp: dict, mat_key: str, mode: str = "uniform", n_seg: int = 36, step_angle=None,
              phase0: float = 0.0, top_extra: float = 0.4, top_scale: float = 1.0,
              base_below: float = 0.8, width_scale: float = 1.05, min_hw: float = 0.25,
              closed_ring=None, label: str = "arch") -> dict:
    centers = swp["centers"]
    hw_src = swp.get("hws", swp["radii"])
    ht_src = swp.get("hts", swp["radii"])
    nn_src = swp.get("nns")
    wd_src = swp.get("wdirs")
    if nn_src is None or wd_src is None:
        nn_src = np.tile(np.array([[0.0, 1.0, 0.0]]), (len(centers), 1))
        wd_src = np.tile(np.array([[1.0, 0.0, 0.0]]), (len(centers), 1))

    if mode == "index_closed":
        M = len(centers)
        ns = int(n_seg)
        idx = np.arange(ns, dtype=np.float64) * (M / float(ns))
        C = interp_closed_loop(centers, idx)
        hw = interp_closed_loop(np.asarray(hw_src)[:, None], idx)[:, 0]
        ht = interp_closed_loop(np.asarray(ht_src)[:, None], idx)[:, 0]
        nn = interp_closed_loop(nn_src, idx)
        wd = interp_closed_loop(wd_src, idx)
        is_closed = True
    else:
        a_unw = np.unwrap(np.arctan2(centers[:, 0], centers[:, 2]))
        if a_unw[-1] < a_unw[0]:
            centers = centers[::-1].copy()
            hw_src = np.asarray(hw_src)[::-1].copy()
            ht_src = np.asarray(ht_src)[::-1].copy()
            nn_src = np.asarray(nn_src)[::-1].copy()
            wd_src = np.asarray(wd_src)[::-1].copy()
            a_unw = np.unwrap(np.arctan2(centers[:, 0], centers[:, 2]))
        a0, a_last = float(a_unw[0]), float(a_unw[-1])
        if closed_ring is None:
            closed_ring = bool(np.linalg.norm(centers[0] - centers[-1]) < 0.5 and len(centers) > 10)
        is_closed = bool(closed_ring)
        M_arr = len(centers)
        if is_closed:
            P_per = int(swp.get("row_steps", M_arr - 1))
            P_per = max(4, min(P_per, M_arr - 1 if M_arr > 4 else P_per))
            Cp = centers[:P_per]
            a_p = np.unwrap(np.arctan2(Cp[:, 0], Cp[:, 2]))
            if a_p[-1] < a_p[0]:
                Cp = Cp[::-1].copy()
                a_p = np.unwrap(np.arctan2(Cp[:, 0], Cp[:, 2]))
                hw_arr_src = np.asarray(hw_src[:P_per])[::-1].copy()
                ht_arr_src = np.asarray(ht_src[:P_per])[::-1].copy()
                nn_arr_src = np.asarray(nn_src[:P_per])[::-1].copy()
                wd_arr_src = np.asarray(wd_src[:P_per])[::-1].copy()
            else:
                hw_arr_src = np.asarray(hw_src[:P_per]).copy()
                ht_arr_src = np.asarray(ht_src[:P_per]).copy()
                nn_arr_src = np.asarray(nn_src[:P_per]).copy()
                wd_arr_src = np.asarray(wd_src[:P_per]).copy()
            a_start = float(a_p[0])
            a_ext = np.concatenate([a_p, [a_start + TAU]])
            idx_ext = np.arange(P_per + 1, dtype=np.float64)
            if mode == "grid" and step_angle:
                n_cyc = max(4, int(round(TAU / float(step_angle))))
                a_raw = float(phase0) + np.arange(n_cyc, dtype=np.float64) * float(step_angle)
            else:
                ns = int(n_seg)
                a_raw = a_start + np.arange(ns, dtype=np.float64) * (TAU / float(ns))
            a_t = a_start + np.mod(a_raw - a_start, TAU)
            a_t = np.sort(a_t)
            j_idx = np.interp(a_t, a_ext, idx_ext)
            C = interp_closed_loop(Cp, j_idx)
            hw = interp_closed_loop(hw_arr_src[:, None], j_idx)[:, 0]
            ht = interp_closed_loop(ht_arr_src[:, None], j_idx)[:, 0]
            nn = interp_closed_loop(nn_arr_src, j_idx)
            wd = interp_closed_loop(wd_arr_src, j_idx)
        else:
            if mode == "grid" and step_angle:
                st = float(step_angle)
                k_min = int(math.ceil((a0 - float(phase0)) / st - 1e-6))
                k_max = int(math.floor((a_last - float(phase0)) / st + 1e-6))
                a_int = np.array([float(phase0) + k * st for k in range(k_min, k_max + 1)], dtype=np.float64)
                a_t = np.unique(np.concatenate([[a0], a_int, [a_last]]))
            else:
                a_t = np.linspace(a0, a_last, int(n_seg) + 1)
            j_idx = np.interp(a_t, a_unw, np.arange(M_arr, dtype=np.float64))
            C = interp_open_arr(centers, j_idx)
            hw = interp_open_arr(np.asarray(hw_src)[:, None], j_idx)[:, 0]
            ht = interp_open_arr(np.asarray(ht_src)[:, None], j_idx)[:, 0]
            nn = interp_open_arr(nn_src, j_idx)
            wd = interp_open_arr(wd_src, j_idx)

    M_samp = len(C)
    T = path_tangents(C, is_closed)
    n_o = normalize_rows(nn - T * np.einsum("ij,ij->i", nn, T)[:, None], fallback=(0.0, 1.0, 0.0))
    W = wd - T * np.einsum("ij,ij->i", wd, T)[:, None] - n_o * np.einsum("ij,ij->i", wd, n_o)[:, None]
    W = normalize_rows(W, fallback=(1.0, 0.0, 0.0))
    hw_a = np.maximum(float(min_hw), np.asarray(hw, dtype=np.float64) * float(width_scale))
    top_h = np.asarray(ht, dtype=np.float64) * float(top_scale) + float(top_extra)
    bot_h = float(base_below)
    L = C - W * hw_a[:, None] - n_o * bot_h
    Mp = C + n_o * top_h[:, None]
    R = C + W * hw_a[:, None] - n_o * bot_h

    nL = normalize_rows(n_o * 0.8 - W * 0.6, fallback=(0.0, 1.0, 0.0))
    nR = normalize_rows(n_o * 0.8 + W * 0.6, fallback=(0.0, 1.0, 0.0))
    nM = n_o
    soup = _TriSoup(mat_key, label)
    n_quads = M_samp if is_closed else M_samp - 1
    for k in range(n_quads):
        j = (k + 1) % M_samp
        u0 = float(k) / float(max(1, n_quads))
        u1 = float(k + 1) / float(max(1, n_quads))
        soup.tri(L[k], Mp[k], Mp[j], nL[k], nM[k], nM[j], (u0, 0.0), (u0, 0.5), (u1, 0.5))
        soup.tri(L[k], Mp[j], L[j], nL[k], nM[j], nL[j], (u0, 0.0), (u1, 0.5), (u1, 0.0))
        soup.tri(Mp[k], R[k], R[j], nM[k], nR[k], nR[j], (u0, 0.5), (u0, 1.0), (u1, 1.0))
        soup.tri(Mp[k], R[j], Mp[j], nM[k], nR[j], nM[j], (u0, 0.5), (u1, 1.0), (u1, 0.5))
    return soup.build()


def ell_chunk(isl: Island, mat_key: str, m: int = 10, K: int = 2, lift_px: float = 0.0,
              push_vec=None, label: str = "ell") -> dict:
    uv = isl.uv_c.reshape(-1, 2)
    pos = isl.pos_c.reshape(-1, 3)
    nrm = isl.nrm_c.reshape(-1, 3)
    nu = None
    for cand in (16, 28, 24, 20, 12, 10, 8):
        ku = uv[:, 0] * cand
        if np.max(np.abs(ku - np.round(ku))) < 0.02:
            nu = cand
            break
    if nu is None:
        raise RuntimeError(f"ellipsoid u lattice not found nf={isl.nf} label={label}")
    j_all = np.mod(np.round(uv[:, 0] * nu).astype(int), nu)
    vr = np.round(uv[:, 1], 5)
    vs = np.unique(vr)
    nv = len(vs) - 1
    i_all = np.searchsorted(vs, vr)
    P = np.zeros((nv + 1, nu, 3), dtype=np.float64)
    N = np.zeros((nv + 1, nu, 3), dtype=np.float64)
    cnt = np.zeros((nv + 1, nu), dtype=np.float64)
    for i in range(nv + 1):
        sel = np.where(i_all == i)[0]
        if len(sel) == 0:
            raise RuntimeError(f"ellipsoid row {i} missing nf={isl.nf}")
        for j in range(nu):
            s2 = sel[j_all[sel] == j]
            if len(s2) > 0:
                P[i, j] = pos[s2].mean(axis=0)
                N[i, j] = nrm[s2].mean(axis=0)
                cnt[i, j] = 1.0
        has = np.where(cnt[i] > 0)[0]
        for j in range(nu):
            if cnt[i, j] == 0:
                bj = min(has, key=lambda jj: min(abs(j - jj), nu - abs(j - jj)))
                P[i, j] = P[i, bj]
                N[i, j] = N[i, bj]
    N = normalize_rows(N.reshape(-1, 3)).reshape(nv + 1, nu, 3)
    CJ = []
    for j in range(int(m)):
        jj = int(round(j * nu / float(m))) % nu
        if jj not in CJ:
            CJ.append(jj)
    K = int(K)
    if K == 1:
        interior = [int(round(nv * 0.5))]
    else:
        interior = []
        for ii in range(1, K + 1):
            r_i = min(nv - 1, max(1, int(round(ii * nv / float(K + 1)))))
            if r_i not in interior:
                interior.append(r_i)
        interior.sort()
    K_eff = len(interior)

    Ps = P[0].mean(axis=0)
    Ns = normalize_rows(N[0].mean(axis=0, keepdims=True), fallback=(0.0, -1.0, 0.0))[0]
    Pn = P[nv].mean(axis=0)
    Nn = normalize_rows(N[nv].mean(axis=0, keepdims=True), fallback=(0.0, 1.0, 0.0))[0]

    def push(p, n):
        if push_vec is not None:
            d = np.asarray(push_vec, dtype=np.float64)
            d = d / max(1e-12, float(np.linalg.norm(d)))
        else:
            d = n / max(1e-12, float(np.linalg.norm(n)))
        return p + d * float(lift_px)

    Ps = push(Ps, Ns)
    Pn = push(Pn, Nn)
    rings_p, rings_n = [], []
    for ri in interior:
        rp = np.array([push(P[ri, j], N[ri, j]) for j in CJ], dtype=np.float64)
        rn = np.array([N[ri, j] for j in CJ], dtype=np.float64)
        rings_p.append(rp)
        rings_n.append(rn)

    soup = _TriSoup(mat_key, label)
    mm = len(CJ)
    for j in range(mm):
        j2 = (j + 1) % mm
        soup.tri(Ps, rings_p[0][j], rings_p[0][j2], Ns, rings_n[0][j], rings_n[0][j2],
                 (0.5, 0.0), (j / float(mm), 1.0 / (K_eff + 1)), ((j + 1) / float(mm), 1.0 / (K_eff + 1)))
    for r in range(K_eff - 1):
        for j in range(mm):
            j2 = (j + 1) % mm
            v0 = (r + 1) / float(K_eff + 1)
            v1 = (r + 2) / float(K_eff + 1)
            soup.tri(rings_p[r][j], rings_p[r + 1][j], rings_p[r + 1][j2],
                     rings_n[r][j], rings_n[r + 1][j], rings_n[r + 1][j2],
                     (j / float(mm), v0), (j / float(mm), v1), ((j + 1) / float(mm), v1))
            soup.tri(rings_p[r][j], rings_p[r + 1][j2], rings_p[r][j2],
                     rings_n[r][j], rings_n[r + 1][j2], rings_n[r][j2],
                     (j / float(mm), v0), ((j + 1) / float(mm), v1), ((j + 1) / float(mm), v0))
    for j in range(mm):
        j2 = (j + 1) % mm
        soup.tri(Pn, rings_p[-1][j], rings_p[-1][j2], Nn, rings_n[-1][j], rings_n[-1][j2],
                 (0.5, 1.0), (j / float(mm), K_eff / float(K_eff + 1)), ((j + 1) / float(mm), K_eff / float(K_eff + 1)))
    return soup.build()


def top_fan_chunk(isl: Island, mat_key: str, n_fan: int = 16, lift_px: float = 1.1, label: str = "top_fan") -> dict:
    Pc = isl.pos_c
    Nc = isl.nrm_c
    cr = np.cross(Pc[:, 1] - Pc[:, 0], Pc[:, 2] - Pc[:, 0])
    fn_u = normalize_rows(cr)
    ct = Pc.mean(axis=1)
    rad = np.column_stack((ct[:, 0], np.zeros(len(ct)), ct[:, 2]))
    rad = normalize_rows(rad, fallback=(0.0, 0.0, 1.0))
    align = np.einsum("ij,ij->i", fn_u, rad)
    sel_t = np.where(align > 0.65)[0]
    if len(sel_t) < 6:
        sel_t = np.where(align >= np.percentile(align, 65))[0]
    pts = isl.pos_c[sel_t].reshape(-1, 3)
    nrms = isl.nrm_c[sel_t].reshape(-1, 3)
    acc = {}
    for p, n in zip(pts, nrms):
        k = pkey(p)
        if k not in acc:
            acc[k] = [p.copy(), n.copy(), 1.0]
        else:
            acc[k][0] += p
            acc[k][1] += n
            acc[k][2] += 1.0
    Vt = np.array([v[0] / v[2] for v in acc.values()], dtype=np.float64)
    Nt = normalize_rows(np.array([v[1] / v[2] for v in acc.values()], dtype=np.float64))
    N_mean = normalize_rows(Nt.mean(axis=0, keepdims=True), fallback=(0.0, 0.0, 1.0))[0]
    O = Vt.mean(axis=0)
    up = np.array([0.0, 1.0, 0.0])
    e1 = np.cross(N_mean, up)
    if np.linalg.norm(e1) < 0.1:
        e1 = np.cross(N_mean, np.array([1.0, 0.0, 0.0]))
    e1 = e1 / np.linalg.norm(e1)
    e2 = np.cross(N_mean, e1)
    rel = Vt - O[None, :]
    x2 = rel @ e1
    y2 = rel @ e2
    cx, cy = float(x2.mean()), float(y2.mean())
    ci = int(np.argmin((x2 - cx) ** 2 + (y2 - cy) ** 2))
    ang = np.arctan2(y2 - cy, x2 - cx)
    rr = np.hypot(x2 - cx, y2 - cy)
    sel_idx = []
    for k in range(int(n_fan)):
        ak = -math.pi + TAU * float(k) / float(n_fan)
        da = np.abs(np.mod(ang - ak + math.pi, TAU) - math.pi)
        cand = np.where(da <= (math.pi / float(n_fan)) + 1e-6)[0]
        if len(cand) == 0:
            cand = np.arange(len(ang))
        best = int(cand[int(np.argmax(rr[cand]))])
        if best not in sel_idx:
            sel_idx.append(best)
    sel_idx.sort(key=lambda ii: math.atan2(y2[ii] - cy, x2[ii] - cx))
    n_c = Nt[ci] / max(1e-12, float(np.linalg.norm(Nt[ci])))
    C_v = Vt[ci] + n_c * float(lift_px)
    soup = _TriSoup(mat_key, label)
    cnt = len(sel_idx)
    for k in range(cnt):
        i0, i1 = sel_idx[k], sel_idx[(k + 1) % cnt]
        n0 = Nt[i0] / max(1e-12, float(np.linalg.norm(Nt[i0])))
        n1 = Nt[i1] / max(1e-12, float(np.linalg.norm(Nt[i1])))
        p0 = Vt[i0] + n0 * float(lift_px)
        p1 = Vt[i1] + n1 * float(lift_px)
        soup.tri(C_v, p0, p1, n_c, n0, n1)
    return soup.build()


class MaterialFactory:
    def __init__(self, tex_dir: Path):
        self.tex_dir = tex_dir
        self.cache = {}

    def get(self, key):
        # key = (color, accent, weave, use_texture, style_tag)
        if key in self.cache and self.cache[key].name in bpy.data.materials:
            return self.cache[key]
        color, accent, weave, use_texture, style_tag = key
        mname = f"hol021_{color}_{weave}_{'tex' if use_texture else 'c'}_{style_tag}"
        mat = bpy.data.materials.new(name=mname)
        if hasattr(mat, "use_nodes"):
            mat.use_nodes = True
        nt = mat.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        mat.use_backface_culling = False
        metallic, rough = 0.0, 0.85
        if style_tag == "gold":
            metallic, rough = 0.28, 0.42
        elif color in ("ffc353", "e39b35") and weave == 0:
            metallic, rough = 0.12, 0.55
        if "Roughness" in bsdf.inputs:
            bsdf.inputs["Roughness"].default_value = rough
        if "Metallic" in bsdf.inputs:
            bsdf.inputs["Metallic"].default_value = metallic
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.25
        if use_texture and weave in (2, 3, 5):
            png = make_weave_png(weave, color, accent, self.tex_dir)
            img = bpy.data.images.load(str(png), check_existing=True)
            if hasattr(img, "colorspace_settings"):
                try:
                    img.colorspace_settings.name = "sRGB"
                except Exception:
                    pass
            if getattr(img, "packed_file", None) is None:
                img.pack()
            tnode = nt.nodes.new("ShaderNodeTexImage")
            tnode.image = img
            tnode.interpolation = "Linear"
            tnode.extension = "REPEAT"
            nt.links.new(tnode.outputs["Color"], bsdf.inputs["Base Color"])
        else:
            rgb = hex_to_linear_rgb(color)
            bsdf.inputs["Base Color"].default_value = (float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
        self.cache[key] = mat
        return mat


def smoothstep(a: float, b: float, x: float) -> float:
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def vertex_weights(suffix: str, y: float, is_yesbi: bool) -> dict:
    if suffix == "Headgear":
        raw = {"Head": 1.0}
    elif suffix == "Neck":
        raw = {"Spine": 1.0}
    elif suffix == "Bottom":
        ts = (0.35 * smoothstep(10.0, 26.0, y)) if is_yesbi else (0.70 * smoothstep(12.0, 32.0, y))
        raw = {"Pelvis": 1.0 - ts, "Spine": ts}
    else:
        if is_yesbi:
            ts = smoothstep(24.0, 46.0, y)
            raw = {"Pelvis": 1.0 - ts, "Spine": ts}
        else:
            wn = 0.40 * smoothstep(48.0, 60.0, y)
            tp = smoothstep(26.0, 42.0, y)
            raw = {"Pelvis": (1.0 - wn) * (1.0 - tp), "Spine": (1.0 - wn) * tp, "Neck": wn}
    clean = {k: v for k, v in raw.items() if v >= 0.0005}
    if not clean:
        clean = {next(iter(raw)): 1.0}
    q = {k: round(float(v), 3) for k, v in clean.items() if round(float(v), 3) > 0}
    s = round(sum(q.values()), 3)
    kmax = max(q, key=lambda k: q[k])
    q[kmax] = round(q[kmax] + (1.0 - s), 3)
    return {k: v for k, v in q.items() if v > 0}


def assemble_part(oid: str, suffix: str, chunks: list, arm, u: float, is_yesbi: bool,
                  mat_factory: MaterialFactory, collection):
    vs, fs, uvs, nrms, mat_ids = [], [], [], [], []
    mkeys = []
    v_off = 0
    for ch in chunks:
        if len(ch["f"]) == 0:
            continue
        mk = ch["mat_key"]
        if mk not in mkeys:
            mkeys.append(mk)
        mi = mkeys.index(mk)
        vs.append(ch["v"])
        fs.append(ch["f"] + v_off)
        uvs.append(ch["uvs"])
        nrms.append(ch["nrm"])
        mat_ids.extend([mi] * len(ch["f"]))
        v_off += len(ch["v"])
    if not vs:
        raise RuntimeError(f"empty part {oid}_{suffix}")
    V_px = np.concatenate(vs, axis=0)
    F_all = np.concatenate(fs, axis=0)
    UV_all = np.concatenate(uvs, axis=0)
    N_all = normalize_rows(np.concatenate(nrms, axis=0).reshape(-1, 3)).reshape(-1, 3, 3)
    V_bl = to_bl(V_px, u)
    name = f"{oid}_{suffix}"
    me = bpy.data.meshes.new(name)
    me.from_pydata(V_bl.tolist(), [], F_all.tolist())
    me.update()
    if len(me.polygons) != len(F_all) or len(me.loops) != 3 * len(F_all):
        raise RuntimeError(f"assembled topology mismatch for {name}: polys={len(me.polygons)} faces={len(F_all)} loops={len(me.loops)}")
    mats = [mat_factory.get(k) for k in mkeys]
    for m in mats:
        me.materials.append(m)
    uvl = me.uv_layers.new(name="UVMap")
    for pi, poly in enumerate(me.polygons):
        poly.use_smooth = True
        poly.material_index = int(mat_ids[pi])
        fverts = F_all[pi].tolist()
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            ci = fverts.index(vi)
            uv = UV_all[pi, ci]
            uvl.data[li].uv = (float(uv[0]), float(1.0 - uv[1]))
    nrm_bl = to_bl(N_all.reshape(-1, 3), 1.0)
    nrm_bl = normalize_rows(nrm_bl, fallback=(0.0, 0.0, 1.0))
    me.normals_split_custom_set(nrm_bl.tolist())

    obj = bpy.data.objects.new(name, me)
    collection.objects.link(obj)
    obj.parent = arm
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.matrix_basis = Matrix.Identity(4)
    obj.location = (0.0, 0.0, 0.0)
    obj.rotation_euler = (0.0, 0.0, 0.0)
    obj.scale = (1.0, 1.0, 1.0)
    mod = obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm

    arm_bones = set(b.name for b in arm.data.bones)
    batches = {}
    for vi in range(len(V_px)):
        wmap = vertex_weights(suffix, float(V_px[vi, 1]), is_yesbi)
        for bn, w in wmap.items():
            if bn in arm_bones:
                batches.setdefault((bn, w), []).append(vi)
    vgroups = {}
    for bn in sorted({k[0] for k in batches}):
        vgroups[bn] = obj.vertex_groups.new(name=bn)
    for (bn, w), idxs in sorted(batches.items()):
        vgroups[bn].add(idxs, float(w), "REPLACE")

    stats = {
        "name": name,
        "suffix": suffix,
        "triangles": int(len(F_all)),
        "vertices": int(len(V_px)),
        "materials": [m.name for m in mats],
        "vertex_groups": sorted(vgroups.keys()),
        "aabb_min_m": [round(float(x), 6) for x in V_bl.min(0)],
        "aabb_max_m": [round(float(x), 6) for x in V_bl.max(0)],
        "size_m": [round(float(x), 6) for x in (V_bl.max(0) - V_bl.min(0))],
    }
    return obj, stats


PART_PLAN = {
    "nobi": [("Body", [1]), ("Bottom", [4]), ("Headgear", [2, 5])],
    "bobo": [("Body", [1]), ("Bottom", [4]), ("Headgear", [5])],
    "bibi": [("Body", [1]), ("Bottom", [4]), ("Headgear", [2, 5])],
    "banban": [("Body", [1]), ("Bottom", [4]), ("Headgear", [2, 5])],
    "yesbi": [("Body", [1]), ("Neck", [3]), ("Bottom", [4])],
}

# Policy table over verified manifest (slot, group_index) pairs.
POLICY = {
    "nobi": {
        (1, 0): ("nobi_cape", {"N": 24}),
        (1, 1): ("nobi_tail_rim", {"N_rim": 18}),
        (1, 2): ("merged", {}),  # 领口和披风下摆与红色衣身共用边界。
        (1, 3): ("nobi_stitch", {}),
        (1, 4): ("dec", {"target": 22}),
        (1, 5): ("omit", {}),
        (1, 6): ("ell", {"m": 8, "K": 3, "lift_px": 0.2}),
        (1, 7): ("ink", {}),
        (2, 0): ("dec", {"target": 90, "tex": True}),
        (2, 1): ("dec", {"target": 80}),
        (2, 2): ("ell", {"m": 16, "K": 4, "lift_px": 0.55}),
        (4, 0): ("nobi_skirt", {"N": 24}),
        (4, 1): ("merged", {}),  # 裙子与绒边共用一套环线。
        (5, 0): ("dec", {"target": 90, "tex": True}),
        (5, 1): ("dec", {"target": 80}),
        (5, 2): ("ell", {"m": 16, "K": 4, "lift_px": 0.55}),
    },
    "bobo": {
        (1, 0): ("dec", {"target": 220}),
        (1, 1): ("tail", {"N": 32}),
        (1, 2): ("soldier_gold", {}),
        (1, 3): ("dec", {"target": 48}),
        (1, 4): ("axis_ring", {"N": 20, "min_hw": 2.0, "lift_px": 0.45, "ws": 1.0}),
        (1, 5): ("axis_ring", {"N": 20, "min_hw": 0.7, "lift_px": 0.65, "ws": 1.05}),
        (1, 6): ("dec", {"target": 30}),
        (1, 7): ("fringe", {}),
        (1, 8): ("dec", {"target": 16}),
        (4, 0): ("dec", {"target": 28}),
        (4, 1): ("dec", {"target": 150}),
        (4, 2): ("side_patch", {"n_quads": 4}),
        (4, 3): ("stitch", {}),
        (5, 0): ("dec", {"target": 56}),
        (5, 1): ("dec", {"target": 88}),
        (5, 2): ("dec", {"target": 32}),
        (5, 3): ("cord_loop", {"N": 48}),
        (5, 4): ("dec", {"target": 32}),
        (5, 5): ("dec", {"target": 24}),
        (5, 6): ("ink", {}),
    },
    "bibi": {
        (1, 0): ("dec", {"target": 275}),
        (1, 1): ("tail", {"N": 32}),
        (1, 2): ("elf_braid", {}),
        (1, 3): ("dec", {"target": 26}),
        (1, 4): ("omit", {}),
        (1, 5): ("bells2", {}),
        (1, 6): ("ink", {}),
        (2, 0): ("dec", {"target": 112, "tex": True}),
        (2, 1): ("dec", {"target": 104}),
        (2, 2): ("cord_loop", {"N": 32}),
        (2, 3): ("dec", {"target": 26}),
        (2, 4): ("ink", {}),
        (4, 0): ("dec", {"target": 340, "tex": True}),
        (4, 1): ("body_ring", {"N": 36, "min_hw": 0.7}),
        (4, 2): ("body_ring", {"N": 36, "min_hw": 0.45}),
        (4, 3): ("body_ring", {"N": 36, "min_hw": 0.9}),
        (5, 0): ("dec", {"target": 24}),
        (5, 1): ("vein", {}),
        (5, 2): ("dec", {"target": 22}),
        (5, 3): ("dec", {"target": 22}),
    },
    "banban": {
        (1, 0): ("dec", {"target": 245}),
        (1, 1): ("tail", {"N": 32}),
        (1, 2): ("icing_wave", {}),
        (1, 3): ("discs", {}),
        (1, 4): ("dec", {"target": 26}),
        (1, 5): ("omit", {}),
        (1, 6): ("dec", {"target": 28}),
        (1, 7): ("ink", {}),
        (2, 0): ("antler", {}),
        (2, 1): ("dec", {"target": 22}),
        (2, 2): ("vein", {}),
        (2, 3): ("dec", {"target": 28}),
        (2, 4): ("dec", {"target": 20}),
        (4, 0): ("dec", {"target": 320, "tex": True}),
        (4, 1): ("body_ring", {"N": 36, "min_hw": 0.7}),
        (4, 2): ("body_ring", {"N": 36, "min_hw": 0.45}),
        (5, 0): ("antler", {}),
        (5, 1): ("dec", {"target": 22}),
        (5, 2): ("vein", {}),
        (5, 3): ("dec", {"target": 28}),
        (5, 4): ("dec", {"target": 20}),
    },
    "yesbi": {
        (1, 0): ("dec", {"target": 240, "tex": True}),
        (1, 1): ("body_ring", {"N": 36, "min_hw": 0.8}),
        (1, 2): ("belt_loft", {}),
        (1, 3): ("body_ring", {"N": 32, "min_hw": 0.42, "lift_frac": 0.55}),
        (1, 4): ("dec", {"target": 76, "keep": True}),
        (1, 5): ("dec", {"target": 16, "keep": True}),
        (1, 6): ("dec", {"target": 16}),
        (3, 0): ("dec", {"target": 200, "tex": True}),
        (3, 1): ("body_ring", {"N": 36, "min_hw": 0.5}),
        (4, 0): ("dec", {"target": 170}),
    },
}


def mat_key_of(pd: PieceData, use_tex=False):
    style = "gold" if pd.weave == 6 else "cloth"
    return (pd.color, pd.accent, pd.weave, bool(use_tex), style)


def nearest_center(c, centers):
    best = None
    bd = 1e30
    for tc in centers:
        d = float(np.sum((np.asarray(tc) - c) ** 2))
        if d < bd:
            bd, best = d, np.asarray(tc, dtype=np.float64)
    return best


# 021 诺比。尺寸沿用原服装像素坐标。开孔只作用于背面，尾圈与衣片共用椭圆。
NOBI_HOLE_ELLIPSE = (0.0, 29.0, 14.0, 12.0, math.sqrt(0.85))


def _nobi_loft_grid(isl: Island):
    """先补齐旧尾孔处的径向曲面，再按统一轮廓裁剪披风与裙子。"""
    grid = extract_loft_grid(isl)
    if grid is None:
        raise RuntimeError(f"nobi loft UV lattice not found, triangles={isl.nf}")
    nseg = grid["nseg"]
    for row, present in enumerate(grid["present"]):
        missing = np.flatnonzero(~present)
        if not len(missing):
            continue
        has = np.flatnonzero(present)
        p, n = grid["P"][row], grid["N"][row]
        angles = -math.pi + missing * (TAU / nseg)
        radius = np.interp(missing, has, np.hypot(p[has, 0], p[has, 2]), period=nseg)
        p[missing, 0] = radius * np.sin(angles)
        p[missing, 1] = np.interp(missing, has, p[has, 1], period=nseg)
        p[missing, 2] = radius * np.cos(angles)
        n[missing] = np.column_stack((np.sin(angles), np.zeros(len(missing)), np.cos(angles)))
    return grid


def _nobi_hole_poly(cx, cy, rx, ry, r_cut, n_poly=32):
    return [(cx + rx * r_cut * math.cos(k * TAU / n_poly),
             cy + ry * r_cut * math.sin(k * TAU / n_poly)) for k in range(n_poly)]


def _nobi_poly_area2(poly):
    # 3D projected xy signed double area of list of 8-component vertex rows
    s = 0.0
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        s += float(a[0]) * float(b[1]) - float(b[0]) * float(a[1])
    return s


def _nobi_hole_intersection(rows, hole):
    """只求三角面与圆孔的交集，保留原三角形每条边上真正的裁剪点。"""
    poly = rows
    for i, a in enumerate(hole):
        b = hole[(i + 1) % len(hole)]
        ex, ey = b[0] - a[0], b[1] - a[1]
        dist = [ex * (v[1] - a[1]) - ey * (v[0] - a[0]) for v in poly]
        if max(dist) < 0:
            return []
        if min(dist) >= 0:
            continue
        keep = []
        for j, v in enumerate(poly):
            d0, d1 = dist[j - 1], dist[j]
            if (d0 < 0 < d1) or (d1 < 0 < d0):
                keep.append(poly[j - 1] + d0 / (d0 - d1) * (v - poly[j - 1]))
            if d1 >= 0:
                keep.append(v)
        if len(keep) < 3:
            return []
        poly = keep
    return poly


def _nobi_emit_hole_tri(soup, rows, hole):
    """从面内减去凸孔，避免半平面的延长线把邻面的共边切成 T 形。"""
    def emit(a, b, c):
        soup.tri(a[:3], b[:3], c[:3], a[3:6], b[3:6], c[3:6], a[6:8], b[6:8], c[6:8])

    if max(p[2] for p in rows) >= 0.0:
        emit(*rows)
        return
    cut = _nobi_hole_intersection(rows, hole)
    if not cut or abs(_nobi_poly_area2(cut)) < 1e-10:
        emit(*rows)
        return
    if _nobi_poly_area2(cut) < 0:
        cut.reverse()
    target = abs(_nobi_poly_area2(rows)) - _nobi_poly_area2(cut)
    if target <= 1e-10:
        return

    # CDT 的凸包就是原三角形。裁剪面须逆时针，带该面编号的三角形都在孔内。
    # 使用输入索引还原双精度的交点、法线和 UV，保留相邻衣片的接缝精度。
    points = rows + cut
    xy = [(float(p[0]), float(p[1])) for p in points]
    face = list(range(3, len(points)))
    _, _, triangles, sources, _, owners = delaunay_2d_cdt(xy, [], [face], 0, 1e-5)
    covered = 0.0
    for tri, tags in zip(triangles, owners):
        if tags:
            continue
        if len(tri) != 3 or not all(sources[k] for k in tri):
            raise RuntimeError("nobi tail cut produced an unexpected vertex")
        verts = [points[min(sources[k])] for k in tri]
        covered += abs(_nobi_poly_area2(verts))
        emit(*verts)
    if abs(covered - target) > 1e-6 * max(1.0, target):
        raise RuntimeError(f"nobi tail cut coverage mismatch: {covered} vs {target}")


def _nobi_surface_bands(rings, materials, N, label, col_phase=0):
    """从源衣片选取一组共同的环线。相邻材质在同一处换色，避免独立减面后交叠。"""
    nseg = rings[0][0]["nseg"]
    if len(materials) != len(rings) - 1 or any(g["nseg"] != nseg for g, _, _ in rings):
        raise RuntimeError(f"{label} incompatible ring layout")
    N = min(int(N), nseg)
    cols = sorted({int(round(col_phase + j * nseg / N)) % nseg for j in range(N)})
    grid = np.empty((len(rings), len(cols) + 1, 8), dtype=np.float64)
    for i, (g, row, lift) in enumerate(rings):
        p = g["P"][row, cols]
        radial = p - p.mean(axis=0)
        radial[:, 1] = 0.0
        grid[i, :-1, :3] = p + normalize_rows(radial) * lift
        grid[i, :-1, 3:6] = g["N"][row, cols]
        grid[i, :-1, 6] = np.asarray(cols) / nseg
        grid[i, :-1, 7] = i / (len(rings) - 1)
        grid[i, -1] = grid[i, 0]
        grid[i, -1, 6] += 1.0
    hole = _nobi_hole_poly(*NOBI_HOLE_ELLIPSE)
    soups = {}
    for i, mk in enumerate(materials):
        if mk not in soups:
            soups[mk] = _TriSoup(mk, f"{label}_m{len(soups)}")
        for j in range(len(cols)):
            a, b = grid[i, j], grid[i + 1, j]
            c, d = grid[i + 1, j + 1], grid[i, j + 1]
            _nobi_emit_hole_tri(soups[mk], [a, b, c], hole)
            _nobi_emit_hole_tri(soups[mk], [a, c, d], hole)
    return [soup.build() for soup in soups.values()]


def _nobi_raycast(chunks, origins, dirs):
    v_list, n_list = [], []
    for ch in chunks:
        if len(ch["f"]) == 0:
            continue
        v_list.append(ch["v"][ch["f"]])
        n_list.append(ch["nrm"])
    if not v_list:
        raise RuntimeError("_nobi_raycast empty target chunks")
    tris = np.concatenate(v_list, axis=0)
    tn = np.concatenate(n_list, axis=0)
    v0, v1, v2 = tris[:, 0], tris[:, 1], tris[:, 2]
    e1, e2 = v1 - v0, v2 - v0
    hp = np.zeros((len(origins), 3), dtype=np.float64)
    hn = np.zeros((len(origins), 3), dtype=np.float64)
    mask = np.zeros(len(origins), dtype=bool)
    for idx in range(len(origins)):
        rd = np.asarray(dirs[idx], dtype=np.float64)
        rd = rd / max(1e-12, float(np.linalg.norm(rd)))
        o = np.asarray(origins[idx], dtype=np.float64)
        h = np.cross(rd, e2)
        a = np.einsum("ij,ij->i", e1, h)
        ok = np.abs(a) > 1e-9
        f = np.zeros_like(a)
        f[ok] = 1.0 / a[ok]
        s = o[None, :] - v0
        u = f * np.einsum("ij,ij->i", s, h)
        q = np.cross(s, e1)
        v = f * np.einsum("j,ij->i", rd, q)
        t = f * np.einsum("ij,ij->i", e2, q)
        valid = ok & (u >= -1e-6) & (v >= -1e-6) & (u + v <= 1.0 + 1e-6) & (t > 1e-4)
        if np.any(valid):
            ti = np.where(valid)[0][int(np.argmin(t[valid]))]
            b0 = 1.0 - u[ti] - v[ti]
            hp[idx] = o + t[ti] * rd
            nn = b0 * tn[ti, 0] + u[ti] * tn[ti, 1] + v[ti] * tn[ti, 2]
            nn = nn / max(1e-12, float(np.linalg.norm(nn)))
            if np.dot(nn, rd) > 0.0:
                nn = -nn
            hn[idx] = nn
            mask[idx] = True
    return hp, hn, mask


def _nobi_cape_base(all_pd, N=32, lift_red=0.04, lift_cream=0.08):
    pd_c = all_pd[(1, 0)]
    pd_hem_col = all_pd[(1, 2)]
    isls12 = sorted(pd_hem_col.islands, key=lambda i: i.centroid[1])
    hem_isl, col_isl = isls12[0], isls12[-1]
    lg_hem = _nobi_loft_grid(hem_isl)
    lg_c = _nobi_loft_grid(pd_c.islands[0])
    lg_col = _nobi_loft_grid(col_isl)
    rings = [
        (lg_hem, 1, lift_cream),   # r0 waist cream outer bottom (y21 back / ~30 front)
        (lg_hem, 2, lift_cream),   # r1 waist cream roll (y23 back)
        (lg_hem, 3, lift_cream),   # r2 waist cream top (y25 back)
        (lg_c, 5, lift_red),       # r3 red cape y~31
        (lg_c, 8, lift_red),       # r4 red cape y~40
        (lg_c, 9, lift_red),       # r5 red cape y=43
        (lg_col, 1, lift_cream),   # r6 collar bottom y=45
        (lg_col, 2, lift_cream),   # r7 y=47
        (lg_col, 3, lift_cream),   # r8 y=51
        (lg_col, 4, lift_cream),   # r9 y=54
        (lg_col, 5, lift_cream),   # r10 collar top y=56
    ]
    mk_cream = mat_key_of(pd_hem_col, False)
    mk_red = mat_key_of(pd_c, False)
    b_mks = [mk_cream, mk_cream, mk_red, mk_red, mk_red, mk_red,
             mk_cream, mk_cream, mk_cream, mk_cream]
    return _nobi_surface_bands(rings, b_mks, N=N, label="nobi_cape")


def _nobi_skirt_base(all_pd, N=24, lift_px=0.06, col_phase=None):
    pd_sk = all_pd[(4, 0)]
    pd_ch = all_pd[(4, 1)]
    lg_sk = _nobi_loft_grid(pd_sk.islands[0])
    lg_ch = _nobi_loft_grid(pd_ch.islands[0])
    if col_phase is None:
        P1 = lg_sk["P"][1]
        cx, cz = float(P1[:, 0].mean()), float(P1[:, 2].mean())
        rr = np.hypot(P1[:, 0] - cx, P1[:, 2] - cz)
        nseg = lg_sk["nseg"]
        per = max(1, int(round(nseg / float(N))))
        scores = [float(np.mean([rr[k] for k in range(p, nseg, per)])) for p in range(per)]
        col_phase = float(int(np.argmax(scores)))
    rings = [
        (lg_ch, 1, lift_px),   # y=8 cream bottom outer (exact y_min=8)
        (lg_ch, 2, lift_px),   # y=9 cream hem outer bulge
        (lg_ch, 4, lift_px),   # y=14 cream hem top
        (lg_sk, 5, lift_px),   # y=19 red skirt
        (lg_sk, 7, lift_px),   # y=23 red skirt
        (lg_sk, 9, lift_px),   # y=28 red skirt top tucked inside cape
    ]
    mk_red = mat_key_of(pd_sk, True)
    mk_cream = mat_key_of(pd_ch, False)
    b_mks = [mk_cream, mk_cream, mk_red, mk_red, mk_red]
    return _nobi_surface_bands(rings, b_mks, N=N, col_phase=col_phase, label="nobi_skirt")


def _nobi_tail_rim_chunk(all_pd, surface, prm):
    cx, cy, rx, ry, r_cut = NOBI_HOLE_ELLIPSE
    N_rim = int(prm.get("N_rim", 24))
    origins, dirs = [], []
    for k in range(N_rim):
        t = TAU * float(k) / float(N_rim)
        origins.append([cx + rx * r_cut * math.cos(t), cy + ry * r_cut * math.sin(t), -120.0])
        dirs.append([0.0, 0.0, 1.0])
    hp, hn, mask = _nobi_raycast(surface, origins, dirs)
    mask &= hp[:, 2] < 0  # 禁止穿过尾孔后拾取衣服正面。
    if not bool(np.all(mask)):
        raise RuntimeError(f"nobi tail rim surface ray missed {int((~mask).sum())} of {N_rim} rays")
    T = path_tangents(hp, True)
    B = normalize_rows(np.cross(T, hn), fallback=(1.0, 0.0, 0.0))
    w_r = float(prm.get("w_r", 1.75))
    h_r = float(prm.get("h_r", 1.25))
    lift_c = float(prm.get("lift_c", 0.25))
    m = int(prm.get("m", 4))
    soup = _TriSoup(mat_key_of(all_pd[(1, 1)], False), "nobi_tail_rim")
    ring_p, ring_n = [], []
    for k in range(N_rim):
        ps, ns = [], []
        for j in range(m):
            phi = TAU * float(j) / float(m)
            p = hp[k] + B[k] * (w_r * math.cos(phi)) + hn[k] * (lift_c + h_r * math.sin(phi))
            n = p - hp[k]
            n = n / max(1e-12, float(np.linalg.norm(n)))
            ps.append(p)
            ns.append(n)
        ring_p.append(ps)
        ring_n.append(ns)
    for k in range(N_rim):
        k2 = (k + 1) % N_rim
        u0, u1 = float(k) / float(N_rim), float(k + 1) / float(N_rim)
        for j in range(m):
            j2 = (j + 1) % m
            v0, v1 = float(j) / float(m), float(j + 1) / float(m)
            soup.tri(ring_p[k][j], ring_p[k2][j], ring_p[k2][j2],
                     ring_n[k][j], ring_n[k2][j], ring_n[k2][j2], (u0, v0), (u1, v0), (u1, v1))
            soup.tri(ring_p[k][j], ring_p[k2][j2], ring_p[k][j2],
                     ring_n[k][j], ring_n[k2][j2], ring_n[k][j2], (u0, v0), (u1, v1), (u0, v1))
    return soup.build()


def _nobi_stitch_chunk(all_pd, cape_chs, prm):
    isls = all_pd[(1, 3)].islands
    centers = np.array([isl.centroid for isl in isls], dtype=np.float64)
    out_dirs = normalize_rows(np.array([[c[0], 0.0, c[2]] for c in centers], dtype=np.float64),
                              fallback=(0.0, 0.0, 1.0))
    origins = centers + out_dirs * 20.0
    dirs = -out_dirs
    hp, hn, mask = _nobi_raycast(cape_chs, origins, dirs)
    mask &= np.einsum("ij,ij->i", hp, out_dirs) > 0
    if not bool(np.all(mask)):
        raise RuntimeError(f"nobi stitches cape ray missed {int((~mask).sum())} of {len(isls)} stitches")
    half_w = float(prm.get("half_w", 1.5))
    half_h = float(prm.get("half_h", 0.36))
    lift_px = float(prm.get("lift_px", 0.3))
    soup = _TriSoup(mat_key_of(all_pd[(1, 3)], False), "nobi_stitches")
    for p, n in zip(hp, hn):
        u_ax = normalize_rows(np.cross(np.array([0.0, 1.0, 0.0]), n)[None, :], fallback=(1.0, 0.0, 0.0))[0]
        v_ax = normalize_rows(np.cross(n, u_ax)[None, :], fallback=(0.0, 1.0, 0.0))[0]
        if v_ax[1] < 0.0:
            v_ax = -v_ax
        cq = p + n * lift_px
        q0 = cq - u_ax * half_w - v_ax * half_h
        q1 = cq + u_ax * half_w - v_ax * half_h
        q2 = cq + u_ax * half_w + v_ax * half_h
        q3 = cq - u_ax * half_w + v_ax * half_h
        soup.tri(q0, q1, q2, n, n, n)
        soup.tri(q0, q2, q3, n, n, n)
    return soup.build()


def _nobi_fixed_chunks(all_pd):
    # 只构建一次。调节总面数时，尾圈、绣线始终贴在同一组衣片上。
    policy = POLICY["nobi"]
    cape = _nobi_cape_base(all_pd, **policy[(1, 0)][1])
    skirt = _nobi_skirt_base(all_pd, **policy[(4, 0)][1])
    rim = _nobi_tail_rim_chunk(all_pd, cape + skirt, policy[(1, 1)][1])
    stitches = _nobi_stitch_chunk(all_pd, cape, policy[(1, 3)][1])
    return {"nobi_cape": cape, "nobi_skirt": skirt, "nobi_tail_rim": [rim],
            "nobi_stitch": [stitches], "merged": []}


def build_group_chunks(hero: str, pd: PieceData, all_pd: dict, dec_scale: float, fixed=None):
    key = (pd.slot, pd.gi)
    if key not in POLICY[hero]:
        raise KeyError(f"missing policy for {hero} group {key}")
    kind, prm = POLICY[hero][key]
    if hero == "nobi" and (kind.startswith("nobi_") or kind == "merged"):
        if fixed is None:
            fixed = _nobi_fixed_chunks(all_pd)
        return fixed[kind], "merged" if kind == "merged" else "built"
    mk = mat_key_of(pd, bool(prm.get("tex", False)))
    chunks = []
    if kind == "omit":
        return chunks, "omit"
    if kind == "ell":
        return [ell_chunk(isl, mk, **prm) for isl in pd.islands], "built"
    if kind == "dec":
        base_t = int(prm["target"])
        for isl in pd.islands:
            t = max(base_t, isl.nf) if prm.get("keep") else max(6, int(round(base_t * dec_scale)))
            chunks.append(build_decimate_chunk(isl, t, pd_u_scale(pd), mk, f"s{pd.slot}g{pd.gi}_dec"))
        return chunks, "built"
    if kind == "tail":
        for isl in pd.islands:
            swp = extract_sweep(isl, cols=8, closed=True)
            if swp is None:
                raise RuntimeError(f"tail rim sweep extract failed {hero} {key}")
            chunks.append(tail_rim_chunk(swp, mk, N=int(prm.get("N", 32))))
        return chunks, "built"
    if kind == "body_ring":
        for isl in pd.islands:
            swp = extract_sweep(isl, cols=6, closed=False)
            if swp is None:
                raise RuntimeError(f"body ring sweep extract failed {hero} {key} nf={isl.nf}")
            chunks.append(body_sweep_ribbon(swp, mk, mode="uniform", n_seg=int(prm.get("N", 36)),
                                            lift_frac=float(prm.get("lift_frac", 0.65)),
                                            width_scale=1.1, min_hw=float(prm.get("min_hw", 0.4))))
        return chunks, "built"
    if kind == "stitch":
        for isl in pd.islands:
            out_ref = np.array([isl.centroid[0], 0.0, isl.centroid[2]])
            chunks.append(slice_ribbon_chunk(isl, mk, n_quads=1, out_ref=out_ref, min_hw=0.3))
        return chunks, "built"
    if kind == "side_patch":
        for isl in pd.islands:
            out_ref = np.array([isl.centroid[0], 0.0, isl.centroid[2]])
            chunks.append(slice_ribbon_chunk(isl, mk, n_quads=int(prm.get("n_quads", 4)), out_ref=out_ref, min_hw=0.5))
        return chunks, "built"
    if kind == "ink":
        for isl in pd.islands:
            if isl.nf >= 250:
                chunks.append(build_decimate_chunk(isl, 12, pd_u_scale(pd), mk, "bell_slit"))
        return chunks, "built"
    if kind == "soldier_gold":
        for isl in pd.islands:
            if isl.nf >= 1200 or isl.max_dim > 80:
                swp = extract_sweep(isl, cols=6, closed=False)
                if swp is None:
                    raise RuntimeError(f"soldier bottom ring sweep failed nf={isl.nf}")
                chunks.append(body_sweep_ribbon(swp, mk, mode="uniform", n_seg=36, lift_frac=0.68,
                                                width_scale=1.08, min_hw=0.65))
            else:
                out_ref = np.array([isl.centroid[0], 0.0, isl.centroid[2]])
                chunks.append(slice_ribbon_chunk(isl, mk, n_quads=5, out_ref=out_ref, min_hw=0.65))
        return chunks, "built"
    if kind == "axis_ring":
        for isl in pd.islands:
            sx = 1.0 if isl.centroid[0] >= 0 else -1.0
            chunks.append(axis_ring_ribbon(isl, (sx, 0.0, 0.0), mk, N=int(prm["N"]),
                                           min_hw=float(prm["min_hw"]), lift_px=float(prm["lift_px"]),
                                           width_scale=float(prm["ws"])))
        return chunks, "built"
    if kind == "fringe":
        tray_c = [isl.centroid for isl in all_pd[(1, 6)].islands]
        for isl in pd.islands:
            tc = nearest_center(isl.centroid, tray_c)
            out_ref = np.array([isl.centroid[0] - tc[0], 0.0, isl.centroid[2] - tc[2]])
            if np.linalg.norm(out_ref) < 1e-4:
                out_ref = np.array([isl.centroid[0], 0.0, isl.centroid[2]])
            chunks.append(slice_ribbon_chunk(isl, mk, n_quads=1, out_ref=out_ref, min_hw=0.75,
                                             use_orig_normal=False, extra_lift=0.4))
        return chunks, "built"
    if kind == "cord_loop":
        for isl in pd.islands:
            swp = extract_sweep(isl, cols=8, closed=False)
            if swp is None:
                raise RuntimeError(f"cord loop sweep failed {hero} {key}")
            chunks.append(cord_loop_ribbon(swp, mk, N=prm.get("N")))
        return chunks, "built"
    if kind == "elf_braid":
        ys = sorted([isl.centroid[1] for isl in pd.islands])
        split_y = 0.5 * (ys[0] + ys[-1]) if len(ys) > 1 else 33.0
        for isl in pd.islands:
            swp = extract_sweep(isl, cols=6, closed=False)
            if swp is None:
                raise RuntimeError(f"elf braid sweep failed nf={isl.nf}")
            if isl.centroid[1] >= split_y:
                # chest chevron: |sin(4a)| extrema at multiples of TAU/16
                chunks.append(body_sweep_ribbon(swp, mk, mode="grid", n_seg=16, step_angle=TAU / 16.0,
                                                lift_frac=0.68, width_scale=1.15, min_hw=0.65))
            else:
                # hem zigzag: |sin(8a)| extrema at multiples of TAU/32
                chunks.append(body_sweep_ribbon(swp, mk, mode="grid", n_seg=32, step_angle=TAU / 32.0,
                                                lift_frac=0.68, width_scale=1.15, min_hw=0.65))
        return chunks, "built"
    if kind == "bells2":
        isls = sorted(pd.islands, key=lambda i: -i.max_dim)
        for rank, isl in enumerate(isls):
            chunks.append(build_decimate_chunk(isl, 28 if rank == 0 else 24, pd_u_scale(pd), mk, "bell"))
        return chunks, "built"
    if kind == "vein":
        leaf_group = all_pd.get((pd.slot, pd.gi - 1))
        leaf_centers = [i.centroid for i in leaf_group.islands] if leaf_group else []
        for isl in pd.islands:
            lc = nearest_center(isl.centroid, leaf_centers) if leaf_centers else isl.centroid - np.array([0.0, 0.0, 3.0])
            chunks.append(vein_chunk(isl, lc, mk, n_seg=3))
        return chunks, "built"
    if kind == "icing_wave":
        for isl in pd.islands:
            swp = extract_sweep(isl, cols=6, closed=False)
            if swp is None:
                raise RuntimeError(f"icing wave sweep failed nf={isl.nf}")
            seg = 52 if isl.max_dim > 50 else 3
            chunks.append(body_sweep_ribbon(swp, mk, mode="uniform", n_seg=seg, lift_frac=0.78,
                                            width_scale=1.12, min_hw=0.9))
        return chunks, "built"
    if kind == "discs":
        for isl in pd.islands:
            chunks.append(disc_chunk(isl, mk, nseg=6))
        return chunks, "built"
    if kind == "antler":
        for isl in pd.islands:
            swp = extract_sweep(isl, cols=8, closed=False)
            if swp is None:
                raise RuntimeError(f"antler sweep failed {hero} nf={isl.nf}")
            chunks.append(antler_tube_chunk(swp, mk, m=5))
        return chunks, "built"
    if kind == "belt_loft":
        chunks.append(loft_outer_band_chunk(pd.islands[0], mk, row_lo=1, row_hi=2, N=48, lift_px=0.15))
        return chunks, "built"
    raise ValueError(f"unhandled policy kind {kind}")


def pd_u_scale(pd: PieceData) -> float:
    return float(getattr(pd, "u", 0.00502369668246446))


def _remove_object_and_mesh(obj) -> None:
    me = obj.data if obj.type == "MESH" else None
    bpy.data.objects.remove(obj, do_unlink=True)
    if me is not None and me.users == 0:
        bpy.data.meshes.remove(me)


def _reset_scene_for_hero(hero_key: str, arm, col):
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    for o in list(bpy.data.objects):
        if o != arm:
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    for c in list(arm.users_collection):
        c.objects.unlink(arm)
    col.objects.link(arm)
    for c in list(bpy.data.collections):
        if c != col and c != scene.collection and len(c.objects) == 0:
            bpy.data.collections.remove(c)

    if arm.animation_data is not None:
        arm.animation_data_clear()
    if arm.data.animation_data is not None:
        arm.data.animation_data_clear()
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    arm.parent = None
    arm.matrix_world = Matrix.Identity(4)
    arm.location = (0.0, 0.0, 0.0)
    arm.rotation_euler = (0.0, 0.0, 0.0)
    arm.scale = (1.0, 1.0, 1.0)
    arm.data.pose_position = "POSE"
    bpy.context.view_layer.update()


def build_hero_parts(hero_key: str, h_info: dict, raw_bytes: bytes, arm, u: float,
                     mat_factory: MaterialFactory, collection):
    oid = str(h_info["oid"])
    all_pd = {}
    for p in h_info["pieces"]:
        key = (int(p["slot"]), int(p["group_index"]))
        if key in all_pd:
            raise RuntimeError(f"duplicate piece group {hero_key} {key}")
        all_pd[key] = PieceData(p, raw_bytes, u)
    if set(POLICY[hero_key].keys()) != set(all_pd.keys()):
        raise RuntimeError(f"policy mismatch for {hero_key}: {set(POLICY[hero_key]) ^ set(all_pd)}")
    plan = PART_PLAN[hero_key]
    planned_slots = []
    for _, ps in plan:
        planned_slots.extend(ps)
    if sorted(planned_slots) != sorted(int(s) for s in h_info["slots"]) or len(set(planned_slots)) != len(planned_slots):
        raise RuntimeError(f"PART_PLAN slot coverage mismatch for {hero_key}: {planned_slots} vs {h_info['slots']}")

    fixed = _nobi_fixed_chunks(all_pd) if hero_key == "nobi" else None
    budget = int(_ACTIVE_BUDGET)
    dec_scale = 1.0
    adjustments = []
    part_objs, part_stats, group_status, omitted = [], [], {}, []
    total = 0
    for attempt in range(5):
        all_tex_mks = set()
        chunks_by_slot = {int(s): [] for s in h_info["slots"]}
        group_status = {}
        omitted = []
        for key in sorted(all_pd.keys()):
            pd = all_pd[key]
            chs, st = build_group_chunks(hero_key, pd, all_pd, dec_scale, fixed)
            chunks_by_slot[pd.slot].extend(chs)
            group_status[f"{key[0]}:{key[1]}"] = {"status": st, "chunk_count": len(chs),
                                                  "triangles": int(sum(len(c["f"]) for c in chs))}
            if st == "omit":
                omitted.append([key[0], key[1]])
        part_objs, part_stats = [], []
        for suffix, part_slots in plan:
            pch = []
            for s in part_slots:
                pch.extend(chunks_by_slot[int(s)])
            for ch in pch:
                mk = ch["mat_key"]
                if mk[3] and mk[2] in (2, 3, 5):
                    all_tex_mks.add(mk)
            obj, st = assemble_part(oid, suffix, pch, arm, u, hero_key == "yesbi", mat_factory, collection)
            obj["holiday_source_slots"] = json.dumps(part_slots)
            obj["holiday_candidate"] = "kimi_holiday26"
            part_objs.append(obj)
            st["source_slots"] = list(part_slots)
            part_stats.append(st)
        total = int(sum(s["triangles"] for s in part_stats))
        if total <= budget:
            break
        adjustments.append({"attempt": attempt, "dec_scale": round(dec_scale, 6), "triangles": total})
        for obj in part_objs:
            _remove_object_and_mesh(obj)
        if attempt == 4:
            counts = [s["triangles"] for s in part_stats]
            raise RuntimeError(f"{hero_key} mesh over budget: total={total}, budget={budget}, parts={counts}")
        part_objs, part_stats = [], []
        dec_scale *= min(0.92, max(0.5, (float(budget) / float(total)) * 0.95))
    if total > HARD_TRI_CAP:
        raise RuntimeError(f"{hero_key} exceeds hard tri cap {HARD_TRI_CAP}: {total}")
    max_part = max(s["triangles"] for s in part_stats)
    return (oid, part_objs, part_stats, total, max_part, omitted, group_status, dec_scale, adjustments,
            len(all_tex_mks))


_ACTIVE_BUDGET = 1750


def export_hero_glb(oid: str, arm, part_objs: list, out_path: Path) -> None:
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    for obj in part_objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = arm
    props = set(bpy.ops.export_scene.gltf.get_rna_type().properties.keys())
    kwargs = {
        "filepath": str(out_path),
        "export_format": "GLB",
        "use_selection": True,
        "export_yup": True,
        "export_texcoords": True,
        "export_normals": True,
        "export_materials": "EXPORT",
        "export_skins": True,
        "export_animations": False,
        "export_def_bones": False,
        "export_apply": False,
        "export_influence_nb": 4,
    }
    kwargs = {k: v for k, v in kwargs.items() if k in props}
    bpy.ops.export_scene.gltf(**kwargs)


def _node_trs_diff(nd: dict) -> float:
    d = 0.0
    if "matrix" in nd:
        m = nd["matrix"]
        ident = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]
        d = max(d, max(abs(float(a) - float(b)) for a, b in zip(m, ident)))
    for v in nd.get("translation", [0, 0, 0]):
        d = max(d, abs(float(v)))
    for a, b in zip(nd.get("rotation", [0, 0, 0, 1]), [0, 0, 0, 1]):
        d = max(d, abs(float(a) - float(b)))
    for v in nd.get("scale", [1, 1, 1]):
        d = max(d, abs(float(v) - 1.0))
    return float(d)


def inspect_exported_glb(path: Path, oid: str, part_stats: list, expected_bones: set, expected_tex_mats: int):
    gltf, _bin = read_glb_container(path)
    if len(gltf.get("animations", [])) != 0:
        raise RuntimeError(f"{oid} exported animations={len(gltf['animations'])}")
    mesh_nodes = [(i, n) for i, n in enumerate(gltf.get("nodes", [])) if "mesh" in n]
    got_names = [str(n.get("name", "")) for _, n in mesh_nodes]
    exp_names = [s["name"] for s in part_stats]
    if len(mesh_nodes) != len(exp_names) or set(got_names) != set(exp_names):
        raise RuntimeError(f"{oid} mesh node names mismatch: {got_names} != {exp_names}")
    accs = gltf["accessors"]
    meshes = gltf["meshes"]
    expected_tris = {s["name"]: int(s["triangles"]) for s in part_stats}
    gltf_tris = {}
    max_node_trs_diff = 0.0
    skins = gltf.get("skins", [])
    skin_joint_counts = []
    skin_joint_names = []
    for _, nd in mesh_nodes:
        nm = str(nd["name"])
        max_node_trs_diff = max(max_node_trs_diff, _node_trs_diff(nd))
        tcount = 0
        mat_indices = set()
        for prim in meshes[nd["mesh"]].get("primitives", []):
            if "indices" not in prim:
                raise RuntimeError(f"{nm} primitive missing indices")
            tcount += int(accs[prim["indices"]]["count"]) // 3
            if "material" in prim:
                mat_indices.add(int(prim["material"]))
        gltf_tris[nm] = tcount
        if tcount != expected_tris[nm]:
            raise RuntimeError(f"{nm} glTF tris {tcount} != blender {expected_tris[nm]}")
        if "skin" not in nd:
            raise RuntimeError(f"{nm} mesh node missing skin")
        sk = skins[int(nd["skin"])]
        jnames = [str(gltf["nodes"][j]["name"]) for j in sk["joints"]]
        skin_joint_counts.append(len(jnames))
        skin_joint_names.append(jnames)
        if set(jnames) != set(expected_bones):
            raise RuntimeError(f"{nm} skin joints != rig bones: diff={set(jnames) ^ set(expected_bones)}")
    if max_node_trs_diff > 1e-5:
        raise RuntimeError(f"{oid} mesh node TRS not identity: {max_node_trs_diff}")

    mats = gltf.get("materials", [])
    imgs = gltf.get("images", [])
    texs = gltf.get("textures", [])
    mat_summary = []
    used_mat_indices = set()
    for _, nd in mesh_nodes:
        for prim in meshes[nd["mesh"]].get("primitives", []):
            if "material" in prim:
                used_mat_indices.add(int(prim["material"]))
    tex_mat_count = 0
    for mi in sorted(used_mat_indices):
        m = mats[mi]
        if m.get("doubleSided") is not True:
            raise RuntimeError(f"material {m.get('name')} is not doubleSided")
        pbr = m.get("pbrMetallicRoughness", {})
        bct = "baseColorTexture" in pbr
        if bct:
            ti = int(pbr["baseColorTexture"]["index"])
            src = int(texs[ti]["source"])
            if "bufferView" not in imgs[src]:
                raise RuntimeError(f"texture image {src} is not embedded bufferView")
            tex_mat_count += 1
        mat_summary.append({
            "name": str(m.get("name", "")),
            "doubleSided": bool(m.get("doubleSided")),
            "has_base_color_texture": bct,
            "metallicFactor": pbr.get("metallicFactor", 1.0),
            "roughnessFactor": pbr.get("roughnessFactor", 1.0),
        })
    if tex_mat_count != int(expected_tex_mats):
        raise RuntimeError(f"{oid} textured materials {tex_mat_count} != expected {expected_tex_mats}")
    if tex_mat_count > 0 and len(imgs) < 1:
        raise RuntimeError(f"{oid} textured materials present but no images exported")
    if any("uri" in im for im in imgs):
        raise RuntimeError(f"{oid} contains external image URIs")
    return {
        "gltf_mesh_node_names": got_names,
        "gltf_part_triangles": gltf_tris,
        "embedded_animations": len(gltf.get("animations", [])),
        "gltf_skins": len(skins),
        "gltf_skin_joint_counts": skin_joint_counts,
        "gltf_skin_joint_names": sorted(set(jn for sub in skin_joint_names for jn in sub)),
        "gltf_images": len(imgs),
        "gltf_images_embedded": sum(1 for im in imgs if "bufferView" in im),
        "gltf_textures": len(texs),
        "gltf_materials": mat_summary,
        "textured_material_count": tex_mat_count,
        "mesh_node_trs_max_diff": max_node_trs_diff,
    }


def main() -> int:
    global _ACTIVE_BUDGET
    ns = parse_args()
    _ACTIVE_BUDGET = int(ns.budget_tris)
    if ns.budget_tris < 600 or ns.budget_tris > HARD_TRI_CAP:
        raise ValueError(f"--budget-tris must be in [600, {HARD_TRI_CAP}], got {ns.budget_tris}")
    manifest = json.loads((ns.extract_dir / "extract_manifest.json").read_text(encoding="utf-8"))
    ns.out_dir.mkdir(parents=True, exist_ok=True)
    tex_dir = KDIR / "textures"
    mat_factory = MaterialFactory(tex_dir)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0

    items_by_hero = {}
    if ns.report_path.is_file():
        try:
            prev = json.loads(ns.report_path.read_text(encoding="utf-8"))
            for it in prev.get("items", []):
                hk = str(it.get("hero_key", ""))
                if hk in ORDER and hk not in ns.heroes:
                    oid_prev = str(it.get("id", f"outfit_021_{hk}"))
                    target_glb = (ns.out_dir / f"{oid_prev}.glb").resolve()
                    target_glb.relative_to(ns.out_dir)
                    if not target_glb.is_file():
                        raise RuntimeError(
                            f"partial build --only={ns.heroes} needs existing candidate {target_glb}; "
                            "build missing heroes first or use a separate --report-path"
                        )
                    it = dict(it)
                    it["file"] = str(target_glb)
                    items_by_hero[hk] = it
        except RuntimeError:
            raise
        except Exception as exc:
            raise RuntimeError(f"could not merge previous report {ns.report_path}: {exc}")

    for hero_key in ns.heroes:
        h_info = manifest["heroes"][hero_key]
        raw_path = (ns.extract_dir / str(h_info["bin"])).resolve()
        raw_path.relative_to(ns.extract_dir)
        raw_bytes = raw_path.read_bytes()
        if len(raw_bytes) != int(h_info["bin_bytes"]):
            raise RuntimeError(f"bin size mismatch for {hero_key}")
        u = float(h_info["scale_m_per_px"])
        rig_path = (REPO / "game" / "art" / "characters" / hero_key / f"{hero_key}_rig.glb").resolve()

        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        for c in list(bpy.data.collections):
            if c != scene.collection:
                bpy.data.collections.remove(c)
        for me in list(bpy.data.meshes):
            if me.users == 0:
                bpy.data.meshes.remove(me)

        bpy.ops.import_scene.gltf(filepath=str(rig_path))
        arms = [o for o in bpy.context.scene.objects if o.type == "ARMATURE"]
        if not arms:
            raise RuntimeError(f"no armature imported from {rig_path}")
        arm = max(arms, key=lambda a: len(a.data.bones))
        col = bpy.data.collections.new(f"hol021_{hero_key}")
        scene.collection.children.link(col)
        _reset_scene_for_hero(hero_key, arm, col)
        arm_world_max_diff = max(abs(float(arm.matrix_world[r][c]) - (1.0 if r == c else 0.0))
                                 for r in range(4) for c in range(4))
        if arm_world_max_diff > 1e-5:
            raise RuntimeError(f"{hero_key} armature world matrix not identity: {arm_world_max_diff}")

        bone_names = sorted(b.name for b in arm.data.bones)
        bone_lengths = {b.name: round(float(b.length), 6) for b in arm.data.bones}
        anim_lengths = rig_animation_lengths(rig_path)

        oid, part_objs, part_stats, total, max_part, omitted, group_status, dec_scale, adj, exp_tex = build_hero_parts(
            hero_key, h_info, raw_bytes, arm, u, mat_factory, col)
        glb_path = (ns.out_dir / f"{oid}.glb").resolve()
        glb_path.relative_to(ns.out_dir)
        export_hero_glb(oid, arm, part_objs, glb_path)
        gltf_info = inspect_exported_glb(glb_path, oid, part_stats, set(bone_names), exp_tex)

        slot_ids = [int(s) for s in h_info["slot_ids"]]
        full_row = [21 if s in slot_ids else 0 for s in range(1, 6)]
        data_bytes = glb_path.read_bytes()
        item = {
            "id": oid,
            "hero_key": hero_key,
            "hero": str(h_info["hero"]),
            "file": str(glb_path),
            "bytes": len(data_bytes),
            "sha256": hashlib.sha256(data_bytes).hexdigest(),
            "triangles": total,
            "max_part_triangles": max_part,
            "vertices": int(sum(s["vertices"] for s in part_stats)),
            "raw_tris": int(h_info["raw_tris"]),
            "parts": part_stats,
            "part_slots": {s["suffix"]: s["source_slots"] for s in part_stats},
            "slot_ids": slot_ids,
            "expected_full_outfit_row": full_row,
            "bones": len(bone_names),
            "bone_names": bone_names,
            "bone_lengths_m": bone_lengths,
            "bone_length_sum_m": round(sum(bone_lengths.values()), 6),
            "rig_animation_lengths_s": anim_lengths,
            "walk_length_s": anim_lengths.get("walk"),
            "source_rig": str(rig_path),
            "scale_m_per_px": u,
            "arm_world_max_diff": arm_world_max_diff,
            "omitted_groups": omitted,
            "group_status": group_status,
            "dec_scale_final": round(dec_scale, 6),
            "budget_adjustments": adj,
        }
        item.update(gltf_info)
        item["expected_textured_materials"] = exp_tex
        items_by_hero[hero_key] = item
        print(f"BUILT {oid} tris={total} verts={item['vertices']} bytes={len(data_bytes)} "
              f"sha256={item['sha256'][:16]} bones={len(bone_names)} skins={item['gltf_skins']} "
              f"tex_mats={item['textured_material_count']}", flush=True)

        for obj in list(part_objs):
            _remove_object_and_mesh(obj)
        for me in list(bpy.data.meshes):
            if me.users == 0:
                bpy.data.meshes.remove(me)

    items = [items_by_hero[k] for k in ORDER if k in items_by_hero]
    report = {
        "generator": "tools/build_holiday_outfits_blender.py",
        "blender_version": bpy.app.version_string,
        "unit_note": "Blender meters; glTF +Y up meters matching rig GLB skeleton rest space",
        "budget_tris": ns.budget_tris,
        "hard_tri_cap": HARD_TRI_CAP,
        "built_this_run": ns.heroes,
        "items": items,
    }
    tmp_path = ns.report_path.with_suffix(".json.tmp")
    tmp_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp_path.replace(ns.report_path)
    print(f"HOLIDAY_BUILD_OK heroes={len(ns.heroes)} report={ns.report_path}", flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception:
        import traceback
        traceback.print_exc()
        sys.exit(2)
