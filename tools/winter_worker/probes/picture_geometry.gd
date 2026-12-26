extends SceneTree
## 在隔离的无头工程复核平安夜合影。三位坐姿角色各采样 336 次，另验 Yesbi 双掌、星星和地垫。
## 输出只写入新建的 game/builds/verify 目录。启动参数见上级 README。
const Cast = preload("res://nobi_study/friend_models.gd")
const Wardrobe = preload("res://nobi_study/wardrobe.gd")
const Shot = preload("res://snow_street/eve_picture.gd")
const Story = preload("res://snow_street/eve_story.gd")
const CELL := 12.0

var fails: int = 0
var checks: int = 0
var stage = null
var models: Array = []
var star_poly := PackedVector2Array()

class TriGrid:
    var pts := PackedVector3Array()
    var bmin := PackedFloat32Array()
    var bmax := PackedFloat32Array()
    var grid: Dictionary = {}
    var count: int = 0

    func add_tri(a: Vector3, b: Vector3, c: Vector3) -> void:
        pts.append(a)
        pts.append(b)
        pts.append(c)
        bmin.append(minf(a.x, minf(b.x, c.x)))
        bmin.append(minf(a.y, minf(b.y, c.y)))
        bmin.append(minf(a.z, minf(b.z, c.z)))
        bmax.append(maxf(a.x, maxf(b.x, c.x)))
        bmax.append(maxf(a.y, maxf(b.y, c.y)))
        bmax.append(maxf(a.z, maxf(b.z, c.z)))
        count += 1

    func build_grid(cell: float) -> void:
        grid.clear()
        for t in range(count):
            var i3: int = t * 3
            var x0: int = int(floor(bmin[i3] / cell))
            var y0: int = int(floor(bmin[i3 + 1] / cell))
            var z0: int = int(floor(bmin[i3 + 2] / cell))
            var x1: int = int(floor(bmax[i3] / cell))
            var y1: int = int(floor(bmax[i3 + 1] / cell))
            var z1: int = int(floor(bmax[i3 + 2] / cell))
            for x in range(x0, x1 + 1):
                for y in range(y0, y1 + 1):
                    for z in range(z0, z1 + 1):
                        var k := Vector3i(x, y, z)
                        if grid.has(k):
                            var arr: PackedInt32Array = grid[k]
                            arr.append(t)
                            grid[k] = arr
                        else:
                            grid[k] = PackedInt32Array([t])

func _initialize() -> void:
    call_deferred("_run")

func verify(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        fails += 1
        if fails <= 80:
            printerr("FAIL ", label)

func seg_tri(a: Vector3, b: Vector3, v0: Vector3, v1: Vector3, v2: Vector3) -> bool:
    var d: Vector3 = b - a
    var e1: Vector3 = v1 - v0
    var e2: Vector3 = v2 - v0
    var h: Vector3 = d.cross(e2)
    var det: float = e1.dot(h)
    if absf(det) < 1e-9:
        return false
    var inv: float = 1.0 / det
    var s: Vector3 = a - v0
    var u: float = s.dot(h) * inv
    if u < 0.0 or u > 1.0:
        return false
    var q: Vector3 = s.cross(e1)
    var v: float = d.dot(q) * inv
    if v < 0.0 or u + v > 1.0:
        return false
    var t: float = e2.dot(q) * inv
    return t > 0.0 and t < 1.0

func tri_hit(a0: Vector3, a1: Vector3, a2: Vector3, b0: Vector3, b1: Vector3, b2: Vector3) -> bool:
    return seg_tri(a0, a1, b0, b1, b2) or seg_tri(a1, a2, b0, b1, b2) or seg_tri(a2, a0, b0, b1, b2) or seg_tri(b0, b1, a0, a1, a2) or seg_tri(b1, b2, a0, a1, a2) or seg_tri(b2, b0, a0, a1, a2)

func under_meshes(node: Node, skip_names: Array) -> Array:
    var res: Array = []
    if node == null:
        return res
    for ch in node.get_children():
        if String(ch.name) in skip_names:
            continue
        if ch is MeshInstance3D and ch.mesh != null and ch.is_visible_in_tree():
            res.append(ch)
        res.append_array(under_meshes(ch, skip_names))
    return res

func append_tris_rel(grid_out, node: Node, rel_to: Node3D, skip_names: Array) -> void:
    var inv_rel: Transform3D = rel_to.global_transform.affine_inverse()
    for m in under_meshes(node, skip_names):
        var xf: Transform3D = inv_rel * m.global_transform
        for s in m.mesh.get_surface_count():
            var arr: Array = m.mesh.surface_get_arrays(s)
            var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
            var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
            if idx.size() > 0:
                for k in range(0, idx.size(), 3):
                    grid_out.add_tri(xf * v[idx[k]], xf * v[idx[k + 1]], xf * v[idx[k + 2]])
            else:
                for k in range(0, v.size(), 3):
                    grid_out.add_tri(xf * v[k], xf * v[k + 1], xf * v[k + 2])

func append_verts_rel(out: PackedVector3Array, node: Node, rel_to: Node3D, skip_names: Array) -> PackedVector3Array:
    var inv_rel: Transform3D = rel_to.global_transform.affine_inverse()
    for m in under_meshes(node, skip_names):
        var xf: Transform3D = inv_rel * m.global_transform
        for s in m.mesh.get_surface_count():
            var arr: Array = m.mesh.surface_get_arrays(s)
            var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
            for p in v:
                out.append(xf * p)
    return out

func hand_local_verts(part: Node3D) -> PackedVector3Array:
    var out := PackedVector3Array()
    if part == null:
        return out
    for ch in part.get_children():
        if ch is MeshInstance3D and ch.mesh != null:
            for s in ch.mesh.get_surface_count():
                var arr: Array = ch.mesh.surface_get_arrays(s)
                out.append_array(arr[Mesh.ARRAY_VERTEX])
            break
    return out

func seat_y(x: float, z: float) -> float:
    var y: float = 0.333 if (absf(x) <= 1.39 and z >= -0.705 and z <= -0.015) else 0.031
    var dx: float = x / 0.48
    var dz: float = (z + 0.46) / 0.345
    var r2: float = dx * dx + dz * dz
    if r2 < 1.0:
        y = maxf(y, 0.338 + 0.1095 * sqrt(maxf(0.0, 1.0 - r2)))
    return y

func build_star_poly() -> void:
    star_poly.clear()
    for j in range(10):
        var a: float = j * TAU / 10.0
        var r: float = 0.134 if j % 2 else 0.284
        star_poly.append(Vector2(Shot.STAR.x + sin(a) * r, Shot.STAR.z - cos(a) * r))

func in_star(x: float, z: float) -> bool:
    var inside: bool = false
    var n: int = star_poly.size()
    for i in range(n):
        var p1: Vector2 = star_poly[i]
        var p2: Vector2 = star_poly[(i + 1) % n]
        if (p1.y > z) != (p2.y > z):
            var xi: float = (p2.x - p1.x) * (z - p1.y) / (p2.y - p1.y) + p1.x
            if x < xi:
                inside = not inside
    return inside

func wear_all(clothes, model_list: Array, dname: String) -> void:
    for i in range(model_list.size()):
        for slot in range(1, 6):
            clothes.change(model_list[i], slot, 0)
        if dname == "holiday":
            var sp: Array = Cast.outfit(i, Cast.HOLIDAY[i])
            for j in range(5):
                clothes.change(model_list[i], j + 1, sp[j])
        elif dname == "gala21":
            for j in range(5):
                clothes.change(model_list[i], j + 1, 21)
        model_list[i].animate({}, "smile", 0.0, false)

func _run() -> void:
    var t0: int = Time.get_ticks_msec()
    if DisplayServer.get_name() != "headless" or AudioServer.get_driver_name() != "Dummy":
        printerr("FAIL verify_geometry requires --headless --audio-driver Dummy")
        quit(2)
        return
    var base := ProjectSettings.globalize_path("res://builds/verify/").simplify_path().replace("\\", "/").trim_suffix("/") + "/"
    var data := ProjectSettings.globalize_path("user://").simplify_path().replace("\\", "/")
    if not data.to_lower().begins_with(base.to_lower()):
        printerr("FAIL APPDATA 或 XDG_DATA_HOME 没有指向测试目录")
        quit(2)
        return
    var out_dir := base.path_join("picture-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
    if DirAccess.dir_exists_absolute(out_dir) or DirAccess.make_dir_recursive_absolute(out_dir) != OK:
        printerr("FAIL 需要新建测试输出目录")
        quit(2)
        return
    var max_seconds: float = 900.0
    build_star_poly()

    root.content_scale_size = Vector2i(1280, 800)
    stage = Shot.new()
    root.add_child(stage)
    var clothes = Wardrobe.new()
    for i in range(5):
        var a = Cast.make(i)
        root.add_child(a)
        a.scale = Vector3.ONE * Cast.HOME_UNIT * Cast.RATIO[i]
        models.append(a)

    var body_grid: Array = []
    var gala_grid: Array = []
    var holiday_grid: Array = []
    wear_all(clothes, models, "plain")
    for i in range(3):
        var tg := TriGrid.new()
        append_tris_rel(tg, models[i].parts.body, models[i], [])
        tg.build_grid(CELL)
        body_grid.append(tg)
    wear_all(clothes, models, "gala21")
    for i in range(3):
        var tg := TriGrid.new()
        var bnode: Node3D = models[i].parts.body
        append_tris_rel(tg, bnode.get_node_or_null("Bottom"), models[i], [])
        append_tris_rel(tg, bnode.get_node_or_null("Coat"), models[i], [])
        tg.build_grid(CELL)
        gala_grid.append(tg)
    wear_all(clothes, models, "holiday")
    for i in range(3):
        var tg := TriGrid.new()
        var bnode: Node3D = models[i].parts.body
        append_tris_rel(tg, bnode.get_node_or_null("Bottom"), models[i], [])
        append_tris_rel(tg, bnode.get_node_or_null("Coat"), models[i], [])
        tg.build_grid(CELL)
        holiday_grid.append(tg)

    var cseen_store: Dictionary = {}
    for tg in body_grid + gala_grid + holiday_grid:
        var zarr: Array = []
        zarr.resize(tg.count)
        zarr.fill(0)
        cseen_store[tg.get_instance_id()] = zarr

    var foot_tris_local: Array = []
    var foot_pts_local: Array = []
    var fseen_store: Array = []
    for i in range(3):
        for part_name in ["left_foot", "right_foot"]:
            var part: Node3D = models[i].parts[part_name]
            var tg := TriGrid.new()
            append_tris_rel(tg, part, part, [])
            foot_tris_local.append(tg.pts)
            foot_pts_local.append(append_verts_rel(PackedVector3Array(), part, part, []))
            var fz: Array = []
            fz.resize(tg.count)
            fz.fill(0)
            fseen_store.append(fz)
    print("GEOM_GRIDS_READY elapsed_s=", snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.01))

    var us: Array = [0.0, 0.05, 0.1, 0.15, 0.2, 0.274, 0.35, 0.4, 0.5, 0.51, 0.6, 0.68, 0.84, 1.0]
    var inter_map: Dictionary = {}
    var seat_map: Dictionary = {}
    var body_dev_max: float = 0.0
    var timed_out: bool = false
    var cstamp: int = 0
    var fstamp: int = 0

    for i in range(3):
        var max_by_set: Dictionary = {"plain_body": 0, "gala21": 0, "holiday": 0}
        var seat_min: Array = [INF, INF]
        var poses_done: int = 0
        for result in ["center", "catch", "sit"]:
            if timed_out:
                break
            stage.ending = result
            var time_acc: float = 0.0
            for phase in Shot.STEPS:
                var seconds: float = 2.0 if phase == "cover" else float(Story.TIMES.photo[phase])
                for u in us:
                    if (Time.get_ticks_msec() - t0) / 1000.0 > max_seconds:
                        timed_out = true
                        break
                    var ue: float = 1.0 if phase == "cover" else float(u)
                    stage.paint(models, Vector3.ZERO, phase, ue, time_acc + seconds * ue)
                    var m = models[i]
                    var btf: Transform3D = m.parts.body.transform
                    body_dev_max = maxf(body_dev_max, btf.origin.distance_to(Vector3(0.0, 39.0, 0.0)))
                    body_dev_max = maxf(body_dev_max, maxf(absf(btf.basis.x.x - 1.0), maxf(absf(btf.basis.y.y - 1.0), absf(btf.basis.z.z - 1.0))))
                    var inv_actor: Transform3D = m.global_transform.affine_inverse()
                    poses_done += 1
                    for side_idx in range(2):
                        var lidx: int = i * 2 + side_idx
                        var foot_node: Node3D = m.parts["left_foot" if side_idx == 0 else "right_foot"]
                        var fl_local: Transform3D = inv_actor * foot_node.global_transform
                        var fl_src: PackedVector3Array = foot_tris_local[lidx]
                        var ft_cnt: int = fl_src.size() / 3
                        var fpts := PackedVector3Array()
                        fpts.resize(fl_src.size())
                        var fbmin := PackedFloat32Array()
                        fbmin.resize(ft_cnt * 3)
                        var fbmax := PackedFloat32Array()
                        fbmax.resize(ft_cnt * 3)
                        var fgrid: Dictionary = {}
                        var flo := Vector3(INF, INF, INF)
                        var fhi := Vector3(-INF, -INF, -INF)
                        for ti in range(ft_cnt):
                            var a: Vector3 = fl_local * fl_src[ti * 3]
                            var b: Vector3 = fl_local * fl_src[ti * 3 + 1]
                            var c: Vector3 = fl_local * fl_src[ti * 3 + 2]
                            fpts[ti * 3] = a
                            fpts[ti * 3 + 1] = b
                            fpts[ti * 3 + 2] = c
                            var mnx: float = minf(a.x, minf(b.x, c.x))
                            var mny: float = minf(a.y, minf(b.y, c.y))
                            var mnz: float = minf(a.z, minf(b.z, c.z))
                            var mxx: float = maxf(a.x, maxf(b.x, c.x))
                            var mxy: float = maxf(a.y, maxf(b.y, c.y))
                            var mxz: float = maxf(a.z, maxf(b.z, c.z))
                            fbmin[ti * 3] = mnx
                            fbmin[ti * 3 + 1] = mny
                            fbmin[ti * 3 + 2] = mnz
                            fbmax[ti * 3] = mxx
                            fbmax[ti * 3 + 1] = mxy
                            fbmax[ti * 3 + 2] = mxz
                            flo = Vector3(minf(flo.x, mnx), minf(flo.y, mny), minf(flo.z, mnz))
                            fhi = Vector3(maxf(fhi.x, mxx), maxf(fhi.y, mxy), maxf(fhi.z, mxz))
                            for gx in range(int(floor(mnx / CELL)), int(floor(mxx / CELL)) + 1):
                                for gy in range(int(floor(mny / CELL)), int(floor(mxy / CELL)) + 1):
                                    for gz in range(int(floor(mnz / CELL)), int(floor(mxz / CELL)) + 1):
                                        var key := Vector3i(gx, gy, gz)
                                        if fgrid.has(key):
                                            var farr: PackedInt32Array = fgrid[key]
                                            farr.append(ti)
                                            fgrid[key] = farr
                                        else:
                                            fgrid[key] = PackedInt32Array([ti])
                        var foot_world: Transform3D = foot_node.global_transform
                        var fpv: PackedVector3Array = foot_pts_local[lidx]
                        var smin_side: float = INF
                        for vp in fpv:
                            var wv: Vector3 = foot_world * vp
                            smin_side = minf(smin_side, wv.y - seat_y(wv.x, wv.z))
                        seat_min[side_idx] = minf(seat_min[side_idx], smin_side)
                        var fseen: Array = fseen_store[lidx]

                        var sets: Array = [["plain_body", body_grid[i]], ["gala21", gala_grid[i]], ["holiday", holiday_grid[i]]]
                        for pair in sets:
                            var sname: String = pair[0]
                            var cg: TriGrid = pair[1]
                            var cseen: Array = cseen_store[cg.get_instance_id()]
                            cstamp += 1
                            var cand_c: Array = []
                            for gx in range(int(floor(flo.x / CELL)), int(floor(fhi.x / CELL)) + 1):
                                for gy in range(int(floor(flo.y / CELL)), int(floor(fhi.y / CELL)) + 1):
                                    for gz in range(int(floor(flo.z / CELL)), int(floor(fhi.z / CELL)) + 1):
                                        var bk = cg.grid.get(Vector3i(gx, gy, gz), null)
                                        if bk == null:
                                            continue
                                        for cidx in bk:
                                            var cj: int = cidx
                                            if cseen[cj] == cstamp:
                                                continue
                                            cseen[cj] = cstamp
                                            if cg.bmax[cj * 3] < flo.x or cg.bmin[cj * 3] > fhi.x:
                                                continue
                                            if cg.bmax[cj * 3 + 1] < flo.y or cg.bmin[cj * 3 + 1] > fhi.y:
                                                continue
                                            if cg.bmax[cj * 3 + 2] < flo.z or cg.bmin[cj * 3 + 2] > fhi.z:
                                                continue
                                            cand_c.append(cj)
                            var hits_here: int = 0
                            for cidx in cand_c:
                                fstamp += 1
                                var ci3: int = cidx * 3
                                var c0: Vector3 = cg.pts[ci3]
                                var c1: Vector3 = cg.pts[ci3 + 1]
                                var c2: Vector3 = cg.pts[ci3 + 2]
                                var cmx: Vector3 = Vector3(cg.bmin[ci3], cg.bmin[ci3 + 1], cg.bmin[ci3 + 2])
                                var cMx: Vector3 = Vector3(cg.bmax[ci3], cg.bmax[ci3 + 1], cg.bmax[ci3 + 2])
                                for gx in range(int(floor(cmx.x / CELL)), int(floor(cMx.x / CELL)) + 1):
                                    for gy in range(int(floor(cmx.y / CELL)), int(floor(cMx.y / CELL)) + 1):
                                        for gz in range(int(floor(cmx.z / CELL)), int(floor(cMx.z / CELL)) + 1):
                                            var fbk = fgrid.get(Vector3i(gx, gy, gz), null)
                                            if fbk == null:
                                                continue
                                            for fidx in fbk:
                                                var fj: int = fidx
                                                if fseen[fj] == fstamp:
                                                    continue
                                                fseen[fj] = fstamp
                                                if fbmax[fj * 3] < cmx.x or fbmin[fj * 3] > cMx.x:
                                                    continue
                                                if fbmax[fj * 3 + 1] < cmx.y or fbmin[fj * 3 + 1] > cMx.y:
                                                    continue
                                                if fbmax[fj * 3 + 2] < cmx.z or fbmin[fj * 3 + 2] > cMx.z:
                                                    continue
                                                if tri_hit(fpts[fj * 3], fpts[fj * 3 + 1], fpts[fj * 3 + 2], c0, c1, c2):
                                                    hits_here += 1
                            max_by_set[sname] = maxi(max_by_set[sname], hits_here)
                if timed_out:
                    break
                time_acc += seconds
            stage.release(models)
            await process_frame
        verify(poses_done == 336, "每个角色须覆盖 336 个时刻")
        verify(not timed_out, "intersection/seat audit time budget exceeded")
        verify(max_by_set["plain_body"] == 0 and max_by_set["gala21"] == 0 and max_by_set["holiday"] == 0, "seated foot triangle intersection actor " + str(i) + " " + str(max_by_set))
        verify(is_finite(seat_min[0]) and is_finite(seat_min[1]) and seat_min[0] >= 0.0 and seat_min[1] >= 0.0, "seated foot seat clearance actor " + str(i))
        inter_map[str(i)] = {"poses": poses_done, "max_inter_by_set": max_by_set}
        seat_map[str(i)] = snappedf(minf(seat_min[0], seat_min[1]), 0.0001)
        print("GEOM_ACTOR_DONE i=", i, " poses=", poses_done, " inter=", JSON.stringify(max_by_set), " seat_min=", snappedf(minf(seat_min[0], seat_min[1]), 0.0001), " elapsed_s=", snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.1))

    var turn_us: Array = []
    for k in range(51):
        turn_us.append(snappedf(k * 0.02, 0.0001))
    for extra in [0.14, 0.16, 0.274, 0.51, 0.62, 0.64]:
        if not turn_us.has(extra):
            turn_us.append(extra)
    turn_us.sort()
    var yesbi_summary: Dictionary = {}
    if not timed_out:
        for dname in ["plain", "holiday", "gala21"]:
            wear_all(clothes, models, dname)
            models[4].animate({}, "smile", 0.0, false)
            var yroot: Node3D = models[4].root_joint
            var ybody_local: PackedVector3Array = append_verts_rel(PackedVector3Array(), yroot, yroot, ["greens", "left_hand", "right_hand"])
            var ycoat_local: PackedVector3Array = append_verts_rel(PackedVector3Array(), yroot.get_node_or_null("Coat"), yroot, [])
            var hl_local: PackedVector3Array = hand_local_verts(models[4].parts.left_hand)
            var hr_local: PackedVector3Array = hand_local_verts(models[4].parts.right_hand)
            var body_min_all: float = INF
            var coat_min_all: float = INF
            var face_min_all: float = INF
            var star_min_body: float = INF
            var palm_min_err: float = 0.0
            var hand_y_lo: float = INF
            var hand_y_hi: float = -INF
            var dstar_max_win: float = 0.0
            for result in ["center", "catch", "sit"]:
                stage.ending = result
                for u in turn_us:
                    var uf: float = float(u)
                    stage.paint(models, Vector3.ZERO, "turn", uf, 6.0 + float(Story.TIMES.photo["turn"]) * uf)
                    var rw: Transform3D = yroot.global_transform
                    var bm: float = INF
                    var sm: float = INF
                    var fm: float = INF
                    for v2 in ybody_local:
                        var w2: Vector3 = rw * v2
                        if w2.y < bm:
                            bm = w2.y
                        if w2.y < sm and in_star(w2.x, w2.z):
                            sm = w2.y
                        if v2.y >= -22.0 and v2.y <= 12.0 and v2.z > 25.0 and w2.y < fm:
                            fm = w2.y
                    body_min_all = minf(body_min_all, bm)
                    if not is_inf(fm):
                        face_min_all = minf(face_min_all, fm)
                    if not is_inf(sm):
                        star_min_body = minf(star_min_body, sm)
                    if not ycoat_local.is_empty():
                        var cm: float = INF
                        for cv in ycoat_local:
                            cm = minf(cm, (rw * cv).y)
                        coat_min_all = minf(coat_min_all, cm)
                    if uf >= 0.14 and uf <= 0.64:
                        var hlp: Vector3 = models[4].parts.left_hand.global_position
                        var hrp: Vector3 = models[4].parts.right_hand.global_position
                        hand_y_lo = minf(hand_y_lo, minf(hlp.y, hrp.y))
                        hand_y_hi = maxf(hand_y_hi, maxf(hlp.y, hrp.y))
                        dstar_max_win = maxf(dstar_max_win, maxf(hlp.distance_to(Shot.STAR), hrp.distance_to(Shot.STAR)))
                        var pat: float=stage._bump(uf,.274,.126)+stage._bump(uf,.51,.126)
                        var contact:=Shot.STAR.y+.001+.0045*(1.-pat)
                        var pl: float = INF
                        var pr: float = INF
                        var hbl: Transform3D = models[4].parts.left_hand.global_transform
                        var hbr: Transform3D = models[4].parts.right_hand.global_transform
                        for hv in hl_local:
                            pl = minf(pl, (hbl * hv).y)
                        for hv2 in hr_local:
                            pr = minf(pr, (hbr * hv2).y)
                        palm_min_err = maxf(palm_min_err, maxf(absf(pl - contact), absf(pr - contact)))
                        verify(hlp.y > 0.05 and hlp.y < 0.072 and hrp.y > 0.05 and hrp.y < 0.072, "turn contact hand y in (.05,.072)")
                        verify(hlp.distance_to(Shot.STAR) < 0.31 and hrp.distance_to(Shot.STAR) < 0.31, "turn contact hand near STAR")
                stage.release(models)
                await process_frame
            verify(body_min_all > 0.031, "turn body min above blanket .031 " + dname)
            if not is_inf(coat_min_all):
                verify(coat_min_all > 0.045, "turn coat/envelope min above .045 " + dname)
            verify(is_finite(face_min_all) and face_min_all > 0.15, "turn face front min above .15 " + dname)
            verify(palm_min_err < 0.0015, "turn palm lands on star twice in [.14,.64] " + dname)
            verify(is_finite(star_min_body) and star_min_body > 0.039, "turn body inside star polygon above star plane " + dname)
            yesbi_summary[dname] = {
                "turn_body_min_all_u": snappedf(body_min_all, 0.0001),
                "turn_coat_bag_min": (snappedf(coat_min_all, 0.0001) if not is_inf(coat_min_all) else null),
                "turn_face_front_min": snappedf(face_min_all, 0.0001),
                "star_polygon_body_min": (snappedf(star_min_body, 0.0001) if not is_inf(star_min_body) else null),
                "contact_u_window": [0.14, 0.64],
                "contact_hand_joint_y": [snappedf(hand_y_lo, 0.0001), snappedf(hand_y_hi, 0.0001)],
                "contact_dstar_max": snappedf(dstar_max_win, 0.0001),
                "contact_palm_min_max_abs_err": snappedf(palm_min_err, 0.00001)
            }
            print("GEOM_YESBI_DONE ", dname, " ", JSON.stringify(yesbi_summary[dname]))

    verify(body_dev_max < 0.01, "body joint stays at reference transform during paint")
    stage.release(models)
    var report: Dictionary = {
        "ok": fails == 0,
        "checks": checks,
        "failures": fails,
        "inter_poses_per_actor": (336 if not timed_out else "partial"),
        "inter_cross_sets": ["plain_body", "gala21_Bottom_Coat", "holiday_Bottom_Coat"],
        "inter": inter_map,
        "body_transform_dev_max": snappedf(body_dev_max, 0.00001),
        "seat_min_rel_blanket": seat_map,
        "yesbi_turn": yesbi_summary,
        "elapsed_s": snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.01)
    }
    var f := FileAccess.open(out_dir + "/geometry_report.json", FileAccess.WRITE)
    if f != null:
        f.store_string(JSON.stringify(report, "  "))
        f.close()
    else:
        verify(false, "write geometry_report.json")
    print("GEOM_CHECK checks=", checks, " failures=", fails, " dir=", out_dir, " elapsed_s=", snappedf((Time.get_ticks_msec() - t0) / 1000.0, 0.01))
    quit(1 if fails else 0)
