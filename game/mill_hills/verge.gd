extends RefCounted
const Weights=preload("res://mill_hills/plant_weights.gd")
## 草地与石路相邻处的路缘点缀：低矮聚簇野花、小卵石、匍匐叶片。
## 只读 terrain._surface 找边缘，不改碰撞、不加通行数据。用法：terrain.load_ground() 之后调用 Verge.build(terrain)。

const GRASS_MAX := 25 # 草区掩码值小于此
const ROAD := 50 # 与第五版导出脚本的石路值一致
const MAX_CHUNKS := 160 # 全镇 MeshInstance3D 上限
const MAX_TRIANGLES := 180000
const TARGET_ITEMS := 4000 # 期望件数，按边缘总长等比调疏密
const CHUNK_SIZES := [20, 28, 36, 48, 64, 80, 112, 160] # 依次放大直到块数不超上限
const VISIBILITY_END := 53.0
const SEED := 51409
const CLEAR_MARGIN := 0.3 # 留空区与落地检查的外扩
const FLOWER_RATE := 0.34 # 聚片最密处每个边缘格的生成概率
const CREEPER_RATE := 0.22
const PEBBLE_RATE := 0.12
const FOOTPRINT := [0.21, 0.13, 0.19] # 野花、卵石、匍匐叶的落地半径（未缩放）
const SCALE_SPAN := [Vector2(0.85, 1.25), Vector2(0.85, 1.35), Vector2(0.8, 1.4)]
const PICNIC := Rect2(44.8, 189.8, 10.4, 8.4) # 野餐毯
const TRACK_CENTER := Vector2(83.6, 82.0) # 学校操场
const TRACK_RADII := Vector2(7.8, 2.4)
const FLOWER_HUES := [Color("f6f1dc"), Color("f4dd86"), Color("c3aede"), Color("efb9c4"), Color("f0a56c")]
const HUE_WEIGHTS := [0.3, 0.6, 0.8, 0.95] # 奶白、浅黄、淡紫、浅粉，余下少量暖橙
const STEM := Color("5d8a43")
const BLADES := [Color("648c42"), Color("92ad4a")]
const HEART := Color("e8a93c")
const PEBBLE_TONES := [Color("b9b1a3"), Color("a59c8e"), Color("cbc3b4")]
const LEAF_TONES := [Color("7fa855"), Color("94b862"), Color("6c9548")]


static func build(town) -> void:
	var surface: PackedByteArray = town._surface
	if surface.is_empty():
		return
	var width: int = town.width
	var depth: int = town.depth
	var res: int = maxi(1, town.res)
	var nx: int = width * res
	var nz: int = depth * res
	if surface.size() < nx * nz:
		return
	var stride: int = maxi(1, res >> 1) # 半米格点粗扫，只对候选块细查
	var table: PackedByteArray = _class_table()
	var blocks: PackedInt32Array = _candidate_blocks(surface, table, width, depth, stride, nx, nz)
	var found: Dictionary = _refine(surface, table, blocks, width, stride, nx, nz)
	var cells: PackedInt32Array = found.cells
	var dirs: PackedByteArray = found.dirs
	if cells.is_empty():
		push_warning("Verge: 没有找到草区与石路的相邻边缘，请核对 GRASS_MAX 与 ROAD")
		return
	var count: int = cells.size()
	var centers: PackedVector2Array = PackedVector2Array()
	centers.resize(count)
	for i in count:
		@warning_ignore("integer_division")
		var cz: int = cells[i] / nx
		centers[i] = Vector2((float(cells[i] - cz * nx) + 0.5) / float(res), (float(cz) + 0.5) / float(res))
	var size: int = _chunk_size(centers)
	var cell: float = 1.0 / float(res)
	var half: float = cell * 0.5
	# 先按聚片噪声算全镇期望件数，再整体缩放，保证疏密有留白又不超预算。
	var wf: PackedFloat32Array = PackedFloat32Array()
	var wc: PackedFloat32Array = PackedFloat32Array()
	var wp: PackedFloat32Array = PackedFloat32Array()
	wf.resize(count)
	wc.resize(count)
	wp.resize(count)
	var total: float = 0.0
	var noise:=FastNoiseLite.new()
	noise.seed=SEED
	noise.noise_type=FastNoiseLite.TYPE_VALUE
	noise.frequency=.14
	noise.fractal_type=FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves=2
	noise.fractal_lacunarity=2.8
	for i in count:
		var c: Vector2 = centers[i]
		wf[i]=smoothstep(-.2,.24,noise.get_noise_2d(c.x,c.y))
		wc[i]=smoothstep(-.2,.24,noise.get_noise_2d(c.x+319.,c.y))
		wp[i]=smoothstep(-.2,.24,noise.get_noise_2d(c.x,c.y+419.))
		total += wf[i] * FLOWER_RATE + wc[i] * CREEPER_RATE + wp[i] * PEBBLE_RATE
	var density: float = clampf(float(TARGET_ITEMS) / maxf(total, 1.0), 0.0, 1.0)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var kits: Dictionary = {}
	var stairs: Array[Rect2] = _stair_rects(town)
	var picnic: Rect2 = PICNIC.grow(CLEAR_MARGIN)
	var track: Vector2 = TRACK_RADII + Vector2(CLEAR_MARGIN, CLEAR_MARGIN)
	var tris: int = 0
	for i in count:
		if tris + 60 > MAX_TRIANGLES:
			break
		var m: int = dirs[i]
		var road: Vector2 = Vector2.ZERO
		if m & 1:
			road.x += 1.0
		if m & 2:
			road.x -= 1.0
		if m & 4:
			road.y += 1.0
		if m & 8:
			road.y -= 1.0
		var normal: Vector2 = -road.normalized() # 指向草地内侧
		var tangent: Vector2 = Vector2(-normal.y, normal.x)
		var roll: float = rng.randf()
		var kind: int = -1 # 0 野花，1 卵石，2 匍匐叶
		var cut: float = wf[i] * FLOWER_RATE * density
		if roll < cut:
			kind = 0
		else:
			cut += wc[i] * CREEPER_RATE * density
			if roll < cut:
				kind = 2
			else:
				cut += wp[i] * PEBBLE_RATE * density
				if roll < cut:
					kind = 1
		if kind < 0:
			continue
		var span: Vector2 = SCALE_SPAN[kind]
		var scale_m: float = rng.randf_range(span.x, span.y)
		var radius: float = float(FOOTPRINT[kind]) * scale_m
		var reach: float = half + radius + rng.randf_range(0.02, 0.6)
		if rng.randf() < 0.12:
			reach += rng.randf_range(0.3, 0.8) # 少量往草地里散
		var p: Vector2 = centers[i] + normal * reach + tangent * (rng.randf_range(-0.45, 0.45) * cell)
		if picnic.has_point(p) or ((p - TRACK_CENTER) / track).length_squared() <= 1.0:
			continue
		var blocked: bool = false
		for rect: Rect2 in stairs:
			if rect.has_point(p):
				blocked = true
				break
		if blocked or not town.plant_space(p) or not _clear(surface, table, p, radius, res, nx, nz):
			continue
		var key: Vector2i = Vector2i(floori(p.x / float(size)), floori(p.y / float(size)))
		var k: Variant = kits.get(key)
		if k == null:
			k = town.Kit.new()
			kits[key] = k
		var basis: Basis = Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_m)
		var origin: Vector3 = _origin(key, size)
		match kind:
			0:
				tris += _flowers(k, town, origin, p, basis, rng)
			1:
				tris += _pebbles(k, town, origin, p, basis, scale_m, rng)
			_:
				tris += _creeper(k, town, origin, p, basis, rng)
	for key: Vector2i in kits:
		var k: Variant = kits[key]
		var obj: MeshInstance3D = k.bake(town)
		obj.material_override=town.plant_material
		obj.name = "Verge_%d_%d" % [key.x, key.y]
		obj.position = _origin(key, size)
		obj.visibility_range_end = VISIBILITY_END
		obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _class_table() -> PackedByteArray:
	var table: PackedByteArray = PackedByteArray()
	table.resize(256)
	for v in 256:
		var value: int = 4 # 其他（台阶、建筑、水等）
		if v < GRASS_MAX:
			value = 1
		elif v == ROAD:
			value = 2
		table[v] = value
	return table


# 半米格点扫一遍，只把四角同时含草与石路的格子记为候选块，不做全分辨率扫描。
static func _candidate_blocks(surface: PackedByteArray, table: PackedByteArray, width: int, depth: int, stride: int, nx: int, nz: int) -> PackedInt32Array:
	var blocks: PackedInt32Array = PackedInt32Array()
	var columns: int = (width << 1) + 1
	var prev: PackedByteArray = PackedByteArray()
	prev.resize(columns)
	for lx in columns:
		prev[lx] = table[surface[mini(lx * stride, nx - 1)]]
	for lz in range(1, (depth << 1) + 1):
		var row_offset: int = mini(lz * stride, nz - 1) * nx
		var row: PackedByteArray = PackedByteArray()
		row.resize(columns)
		for lx in columns:
			row[lx] = table[surface[row_offset + mini(lx * stride, nx - 1)]]
		var base: int = (lz - 1) * (columns - 1)
		for lx in columns - 1:
			if ((prev[lx] | prev[lx + 1] | row[lx] | row[lx + 1]) & 3) == 3:
				blocks.append(base + lx)
		prev = row
	return blocks


# 候选块内逐格细查：草格且四邻有石路的记为边缘格，记下石路方向位（1 +x，2 -x，4 +z，8 -z）。
static func _refine(surface: PackedByteArray, table: PackedByteArray, blocks: PackedInt32Array, columns: int, stride: int, nx: int, nz: int) -> Dictionary:
	var cells: PackedInt32Array = PackedInt32Array()
	var dirs: PackedByteArray = PackedByteArray()
	var per_row: int = (columns << 1)
	var seen:Dictionary={}
	for b in blocks.size():
		@warning_ignore("integer_division")
		var bz: int = blocks[b] / per_row
		var bx: int = blocks[b] - bz * per_row
		var x0: int = bx * stride
		var z0: int = bz * stride
		var x1: int = mini(x0 + stride + 1, nx)
		var z1: int = mini(z0 + stride + 1, nz)
		for cz in range(z0, z1):
			var offset: int = cz * nx
			for cx in range(x0, x1):
				var i: int = offset + cx
				if table[surface[i]] != 1:
					continue
				var m: int = 0
				if cx + 1 < nx and table[surface[i + 1]] == 2:
					m = 1
				if cx > 0 and table[surface[i - 1]] == 2:
					m |= 2
				if cz + 1 < nz and table[surface[i + nx]] == 2:
					m |= 4
				if cz > 0 and table[surface[i - nx]] == 2:
					m |= 8
				# 草地从下个半米块的第一个格点开始时也算一次，交界处去重。
				if m != 0 and not seen.has(i):
					seen[i]=true
					cells.append(i)
					dirs.append(m)
	return {"cells": cells, "dirs": dirs}


static func _chunk_size(centers: PackedVector2Array) -> int:
	var last: int = CHUNK_SIZES.size() - 1
	for s in CHUNK_SIZES.size():
		var size: int = CHUNK_SIZES[s]
		var seen: Dictionary = {}
		for i in centers.size():
			var p: Vector2 = centers[i]
			seen[Vector2i(floori(p.x / float(size)), floori(p.y / float(size)))] = true
			if seen.size() > MAX_CHUNKS:
				break
		if seen.size() <= MAX_CHUNKS:
			return size
	return int(CHUNK_SIZES[last])


static func _origin(key: Vector2i, size: int) -> Vector3:
	return Vector3((float(key.x) + 0.5) * float(size), 0.0, (float(key.y) + 0.5) * float(size))


static func _stair_rects(town: Variant) -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for run: Array in town.STAIRS:
		var w: float = float(run[3])
		var y0: float = float(run[1])
		rects.append(Rect2(float(run[0]) - w * 0.5 - CLEAR_MARGIN, y0 - CLEAR_MARGIN, w + CLEAR_MARGIN * 2.0, float(run[2]) - y0 + CLEAR_MARGIN * 2.0))
	return rects


# 落地半径内的八个方向和中心都必须仍是草格，保证不压到石路、台阶、操场、地毯和水域。
static func _clear(surface: PackedByteArray, table: PackedByteArray, p: Vector2, radius: float, res: int, nx: int, nz: int) -> bool:
	if not _grass(surface, table, p, res, nx, nz):return false
	for j in 8:
		var edge:=p+Vector2.RIGHT.rotated(j*TAU/8.)*radius
		if not _grass(surface,table,edge,res,nx,nz):return false
	return true

static func _grass(surface: PackedByteArray, table: PackedByteArray, p: Vector2, res: int, nx: int, nz: int) -> bool:
	if p.x < 0.0 or p.y < 0.0 or p.x * res >= float(nx) or p.y * res >= float(nz):
		return false
	return table[surface[floori(p.y * res) * nx + floori(p.x * res)]] == 1


# 世界位置落到地表高度后换成分块局部坐标，顶点各自贴地。
static func _ground(town: Variant, origin: Vector3, p: Vector2, basis: Basis, local: Vector3, lift: float) -> Vector3:
	var offset: Vector3 = basis * local
	var wx: float = p.x + offset.x
	var wz: float = p.y + offset.z
	var y: float = town.ground_y(Vector2(wx, wz)) + lift
	return Vector3(wx - origin.x, y, wz - origin.z)


static func _hue_index(rng: RandomNumberGenerator) -> int:
	var roll: float = rng.randf()
	for i in HUE_WEIGHTS.size():
		if roll < float(HUE_WEIGHTS[i]):
			return i
	return HUE_WEIGHTS.size()


# 三到五朵小野花一簇，花头朝上微倾，衬两片草叶。
static func _flowers(k: Variant, town: Variant, origin: Vector3, p: Vector2, basis: Basis, rng: RandomNumberGenerator) -> int:
	var count: int = rng.randi_range(3, 5)
	var hue: Color = FLOWER_HUES[_hue_index(rng)]
	var blade: Color = BLADES[rng.randi_range(0, BLADES.size() - 1)]
	var tris: int = 0
	for n in 2:
		var angle: float = rng.randf() * TAU
		var v: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var edge: Vector3 = basis * (v.cross(Vector3.UP) * 0.022)
		var foot: Vector3 = _ground(town, origin, p, basis, v * rng.randf_range(0.0, 0.05), -0.005)
		var first:int=k._vertices.size()
		var tip: Vector3 = foot + basis * (v * 0.09) + Vector3.UP * rng.randf_range(0.1, 0.17)
		k.tri(foot - edge, foot + edge, tip, blade)
		Weights.bend(k,first,foot.y,tip.y-foot.y,.031)
		tris += 1
	for i in count:
		var angle: float = rng.randf() * TAU
		var dist: float = sqrt(rng.randf()) * 0.11
		var foot: Vector3 = _ground(town, origin, p, basis, Vector3(cos(angle) * dist, 0.0, sin(angle) * dist), -0.005)
		var first:int=k._vertices.size()
		var height: float = rng.randf_range(0.1, 0.2)
		var lean: Vector3 = basis * (Vector3(cos(angle + 1.9), 0.0, sin(angle + 1.9)) * rng.randf_range(0.0, 0.04))
		var top: Vector3 = foot + lean + Vector3.UP * height
		var side: Vector3 = basis.x * 0.007
		k.tri(foot - side, foot + side, top, STEM)
		tris += 1
		var tilt: Basis = basis * Basis(Vector3(-sin(angle), 0.0, cos(angle)), rng.randf_range(0.0, 0.45))
		var spin: float = rng.randf() * TAU
		var reach: float = rng.randf_range(0.032, 0.048)
		for j in 5:
			var a: float = spin + TAU * float(j) / 5.0
			var dir: Vector3 = Vector3(cos(a), 0.0, sin(a))
			var wing: Vector3 = Vector3(-dir.z, 0.0, dir.x) * (reach * 0.42)
			var tip: Vector3 = top + tilt * (dir * reach) + Vector3.UP * 0.012
			k.tri(top, tip - wing, tip + wing, hue)
			tris += 1
		var c0: Vector3 = top + tilt * Vector3(0.016, 0.014, 0.0)
		var c1: Vector3 = top + tilt * Vector3(-0.012, 0.014, 0.014)
		var c2: Vector3 = top + tilt * Vector3(-0.012, 0.014, -0.014)
		k.tri(c0, c1, c2, HEART)
		Weights.bend(k,first,foot.y,height,.036)
		tris += 1
	return tris


# 一到三颗扁圆卵石，半埋进土里。
static func _pebbles(k: Variant, town: Variant, origin: Vector3, p: Vector2, basis: Basis, scale_m: float, rng: RandomNumberGenerator) -> int:
	var count: int = rng.randi_range(1, 3)
	var tone: Color = PEBBLE_TONES[rng.randi_range(0, PEBBLE_TONES.size() - 1)]
	var tris: int = 0
	for i in count:
		var angle: float = rng.randf() * TAU
		var dist: float = sqrt(rng.randf()) * 0.065
		var foot: Vector3 = _ground(town, origin, p, basis, Vector3(cos(angle) * dist, 0.0, sin(angle) * dist), 0.0)
		var radii: Vector3 = Vector3(rng.randf_range(0.026, 0.056), rng.randf_range(0.016, 0.03), rng.randf_range(0.022, 0.046)) * scale_m
		var shade: Color = tone.lightened(rng.randf_range(0.0, 0.1)) if rng.randf() < 0.5 else tone.darkened(rng.randf_range(0.0, 0.1))
		var segments: int = 4 if rng.randf() < 0.65 else 5
		k.ball(foot + Vector3.UP * (radii.y * 0.4), radii, shade, segments)
		tris += 16 if segments == 4 else 20
	return tris


# 四到六片贴地叶片从一点向外匍匐，每片两个三角，顶点各自贴地。
static func _creeper(k: Variant, town: Variant, origin: Vector3, p: Vector2, basis: Basis, rng: RandomNumberGenerator) -> int:
	var count: int = rng.randi_range(4, 6)
	var tone: Color = LEAF_TONES[rng.randi_range(0, LEAF_TONES.size() - 1)]
	var heart: Vector3 = _ground(town, origin, p, basis, Vector3.ZERO, 0.012)
	var spin: float = rng.randf() * TAU
	var tris: int = 0
	for i in count:
		var angle: float = spin + TAU * float(i) / float(count) + rng.randf_range(-0.35, 0.35)
		var along: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var across: Vector3 = Vector3(-along.z, 0.0, along.x)
		var length: float = rng.randf_range(0.07, 0.13)
		var width: float = length * rng.randf_range(0.3, 0.46)
		var lift: float = rng.randf_range(0.008, 0.02)
		var root: Vector3 = heart + basis * (along * 0.01)
		var left: Vector3 = _ground(town, origin, p, basis, along * (length * 0.42) - across * width * 0.5, lift)
		var right: Vector3 = _ground(town, origin, p, basis, along * (length * 0.42) + across * width * 0.5, lift)
		var tip: Vector3 = _ground(town, origin, p, basis, along * length, lift + 0.012)
		var first:int=k._vertices.size()
		k.quad(root, left, tip, right, tone.lightened(rng.randf_range(0.0, 0.12)))
		Weights.leaf(k,first,root,tip,.014)
		tris += 2
	return tris
