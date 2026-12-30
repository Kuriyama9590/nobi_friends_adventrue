extends RefCounted
## 每个区域分格查询烘焙时保留的建筑、树冠和家具外包盒。
const CELL:=6.
const River=preload("res://snow_street/river_park.gd")
var grids:={}
var length_m:=-1.
var rise:=0.
var last_heading:=Vector3.ZERO
var last_arm:=Vector3.ZERO
var previous:=-1
var origin:=Vector3.INF

class Obstacle:
	var center:Vector3
	var inverse:Basis
	var bounds:AABB
	var tiny:=false
	var worktop:=false

# 西岸老宅原在步行区外，向下走到草坡后，镜头会从地板下穿进空屋。
# 按邻里庭院的河岸偏距和原宅尺寸给镜头留边。只进入视线查询，不改变场景或行走边界。
func _bank_houses(rows:PackedVector3Array)->void:
	for z:float in River.WEST_HOUSES:
		var x:=River.shore_x(z)-6.4
		var bottom:=River.WATER_Y
		rows.append_array(PackedVector3Array([
			# 墙与挡土台，临河一面的木廊，向两侧伸出的雪檐。
			Vector3(x,(3.6+bottom)*.5,z),Vector3(2.76,(3.6-bottom)*.5,3.26),Vector3.ZERO,
			Vector3(x+3.08,1.35,z),Vector3(.5,1.5,2.96),Vector3.ZERO,
			Vector3(x,3.62,z),Vector3(3.02,.56,3.54),Vector3.ZERO,
			Vector3(x,4.65,z),Vector3(1.92,.99,3.48),Vector3.ZERO]))

func index_scene(scene:Node3D)->void:
	var shapes:Dictionary=scene.get_meta("occluders")
	for group in shapes:
		var rows:PackedVector3Array=shapes[group]
		# 进门由切换楼层处理。街上转镜时不让机位从敞开的入口钻进建筑。
		if group=="street":
			rows=rows.duplicate()
			_bank_houses(rows)
			rows.append_array(PackedVector3Array([
				Vector3(-64.1,2.37,42.92),Vector3(2.37,2.45,3.34),Vector3.ZERO,
				Vector3(-49,5.,-51.1),Vector3(15.,5.,.82),Vector3.ZERO,
				Vector3(10,1.93,7),Vector3(10.,1.93,7.),Vector3.ZERO]))
		var grid:={}
		for i in range(0,rows.size(),3):
			var box:=Obstacle.new()
			box.center=rows[i]
			var half:=rows[i+1]
			# 面前的矮岛台只挡住腰部。判定露脸的视线时从头顶下方量，墙柜仍按原来判定。
			if group=="home1" and box.center.x>12.8 and box.center.x<17.3:
				if absf(box.center.y-1.387)<.002 and absf(half.x-.4315)<.003:
					# 三张工具凳已收起，只有烹饪的固定镜头才会拿出来。
					continue
				box.worktop=box.center.z>=4.25 and box.center.z<5.96 and box.center.y+half.y<2.16
			var rotation:=rows[i+2]
			var axes:=Basis(Vector3.UP,rotation.x)*Basis(Vector3.RIGHT,rotation.y)
			box.inverse=axes.transposed()
			box.tiny=half[half.max_axis_index()]<.55
			box.bounds=AABB(-half,half*2.).grow(.19)
			# 薄雨棚底面留 14 厘米，横向仍保留 19 厘米。不会隔着空气把升高的机位推回。
			if group=="street" and half.y<.08 and half.x>1. and half.z>1.:
				box.bounds.position.y+=.05
				box.bounds.size.y-=.05
			var bounds:=Transform3D(axes,box.center)*box.bounds
			for x in range(floori(bounds.position.x/CELL),floori(bounds.end.x/CELL)+1):
				for z in range(floori(bounds.position.z/CELL),floori(bounds.end.z/CELL)+1):
					var key:=Vector2i(x,z)
					if not grid.has(key):grid[key]=[]
					grid[key].append(box)
		grids[group]=grid

# 跟随镜头要忽略紧贴角色的小物体，拍照时却不能从矮篱内部向外穿透。
# 用原尺寸的烘焙盒，看从脸中心到镜头的线段是否经过实物，去掉机臂的 19 厘米余量。
func outdoor_clear(face:Vector3,eye:Vector3)->bool:
	var grid:Dictionary=grids.street
	for x in range(floori(minf(face.x,eye.x)/CELL),floori(maxf(face.x,eye.x)/CELL)+1):
		for z in range(floori(minf(face.z,eye.z)/CELL),floori(maxf(face.z,eye.z)/CELL)+1):
			for box:Obstacle in grid.get(Vector2i(x,z),[]):
				var bounds:=box.bounds.grow(-.19)
				if not bounds.has_volume():continue
				var start:=box.inverse*(face-box.center)
				var finish:=box.inverse*(eye-box.center)
				if bounds.intersects_segment(start,finish)!=null:return false
	return true

func available(grid:Dictionary,center:Vector3,arm:Vector3)->float:
	var end:=center+arm
	var limit:=arm.length()
	var dir:=arm.normalized()
	for x in range(floori(minf(center.x,end.x)/CELL),floori(maxf(center.x,end.x)/CELL)+1):
		for z in range(floori(minf(center.z,end.z)/CELL),floori(maxf(center.z,end.z)/CELL)+1):
			for box:Obstacle in grid.get(Vector2i(x,z),[]):
				var start:=box.inverse*(center-box.center)
				# 靠在操作台上的小器物不能把镜头推到角色头部中心。
				if box.tiny and box.bounds.grow(.28).has_point(start):continue
				var finish:=start+box.inverse*(dir*limit)
				if box.worktop and dir.y>.26 and center.y>1.19 and center.y<1.73:
					start+=box.inverse*Vector3.UP*.45
				var hit:Variant=box.bounds.intersects_segment(start,finish)
				if hit!=null and not box.bounds.has_point(start):
					limit*=start.distance_to(hit)/maxf(.0001,start.distance_to(finish))
	return limit

func follow(center:Vector3,desired:Vector3,zone:int,dt:float,reset:bool)->Vector3:
	var grid:Dictionary=grids[["street","home1","home2","street","Hall","Music"][zone]]
	var arm:=desired-center
	var fresh:=reset or previous!=zone or origin.distance_to(center)>2. or length_m<0.
	previous=zone
	origin=center
	var wanted:=arm.length()
	var safe:=available(grid,center,arm)
	# 取左右肩线，转过墙角前先缓收。左右探针只预警，不作为硬碰撞面。
	var limit:=safe
	for sign_x in [-1.,1.]:
		for angle in [.09,.19,.31]:
			var neighbor:=arm.rotated(Vector3.UP,angle*sign_x)
			limit=minf(limit,available(grid,center,neighbor)+angle*6.8)
	# 依本帧转速预判墙角和细柱。移动预测只会提前收缩，实际朝向仍由玩家控制。
	var heading:=Vector3(arm.x,0,arm.z).normalized()
	var snap_turn:=heading.dot(last_heading)<.76
	if not fresh and dt>.0:
		var speed_angle:=clampf(last_heading.signed_angle_to(heading,Vector3.UP)/dt,-2.8,2.8)
		if absf(speed_angle)>.1:
			for lead in [.055,.11,.18,.26]:
				var ray:=arm.rotated(Vector3.UP,speed_angle*lead)
				limit=minf(limit,available(grid,center,ray)+lead*8.6)
	last_heading=heading
	if fresh:length_m=limit
	else:
		var speed:=6.8 if limit>length_m else 18.
		length_m=minf(safe,lerpf(length_m,limit,1.-exp(-dt*speed)))
		if absf(length_m-limit)<.009:length_m=limit
	# 收短水平投影，尽量保持高度，避免贴墙时相机撞到角色身上。
	var weight:=smoothstep(.0,.72,wanted-length_m)*(1.-smoothstep(1.65,3.55,length_m))
	rise=weight if fresh else lerpf(rise,weight,1.-exp(-dt*13.))
	var adjusted:=arm.normalized()*length_m
	var min_height:=2.42 if zone in [1,2,4,5] else 1.92
	adjusted.y=lerpf(adjusted.y,clampf(arm.y,min_height,2.85),rise)
	var reach:=available(grid,center,adjusted)
	if reach<1.53 and wanted>1.64 and reach<adjusted.length()-.001:
		# 窄缝处缩短水平分量，改从角色上方看，仍逐次检查实际遮挡。
		for scale_xz in [.67,.35,.12]:
			var lifted:=Vector3(adjusted.x*scale_xz,min_height,adjusted.z*scale_xz)
			var room:=available(grid,center,lifted)
			if room>reach:
				adjusted=lifted
				reach=room
			if reach>=1.53:break
	var next:=adjusted.normalized()*maxf(.12,reach)
	if not fresh and not snap_turn:
		# 贴墙变俯角与进入楼梯转角时，限制机臂末端的瞬时速度。
		var travel:=maxf(dt*maxf(15.,wanted*2.55),.001)
		if next.distance_to(last_arm)>travel:
			var glide:=last_arm.move_toward(next,travel)
			var space:=available(grid,center,glide)
			# 穿越圆角时最多借用 8 厘米的外包盒余量，仍给近裁面留 11 厘米。
			if space>=glide.length()-.08:next=glide
			elif space>1.45 and glide.length()-space<travel:next=glide.normalized()*space
			else:
				# 直线插值会切过灯罩或柜角时，先抬高或收近，再沿可见的一侧绕开。
				for detour in [Vector3.UP*min_height,Vector3.ZERO]:
					var candidate:=last_arm.move_toward(detour,travel)
					if candidate.distance_to(next)>=last_arm.distance_to(next) and detour!=Vector3.ZERO:continue
					if candidate.length()>1.32 and available(grid,center,candidate)>=candidate.length()-.001:
						next=candidate
						break
	last_arm=next
	return center+next
