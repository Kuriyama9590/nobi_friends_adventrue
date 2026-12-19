extends SceneTree
## 固定时钟，把五个脚底依次放到同一处，区分谁触发了动作和单纯的时间变化。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0
const FAR:=Vector3(-20.,0.,-20.)

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,label:String) -> void:
	if not ok:
		push_error(label)
		failed+=1

func _shore(lake,feet:PackedVector3Array) -> void:
	var t:=0.
	for group in 2:
		var shore:=Vector2(113.94,55.24) if group==0 else Vector2(147.5,63.8)
		check(town.walkable(shore),"岸边触发点不可达")
		for i in feet.size():
			feet.fill(FAR)
			for j in 70:
				t+=.2
				lake.pose(t,0.,feet,.2)
			check(lake.alert[group]<.05,"离开湖岸未平静")
			var before:Vector2=lake.anchors[group]
			feet[i]=town.xyz(shore)
			for j in 20:
				t+=.05
				lake.pose(t,0.,feet,.05)
				var group_nodes:Array=lake.ducks if group==0 else lake.fish
				for idx in group_nodes.size():
					var p:Vector3=group_nodes[idx].position
					var offset:Vector2=Vector2(p.x,p.z)-lake.zones[group*2]
					check((offset/lake.zones[group*2+1]).length()<=1.001,"受惊后越出活动区")
					for other in idx:
						check(p.distance_to(group_nodes[other].position)>(.6 if group==0 else .4),"受惊后挤在一起")
			check(lake.alert[group]>.55,"岸边没有引起注意 %d/%d"%[group,i])
			check(lake.anchors[group].distance_to(shore)>before.distance_to(shore)+.2,"没有往水深处游")
			if group==1:check(lake.dart>.1,"鱼群未加速")
	feet.fill(FAR)
	for j in 60:
		t+=.1
		lake.pose(t,1.,feet,.1)
	check(lake.rest>.97 and lake.dabble<.05,"夜里仍在戏水")
	check(lake.blocked==0,"湖面活动触发越界保护 "+str(lake.blocked))

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	var life=town.life
	var flock=town.flock
	var song=life.song
	var feet:=PackedVector3Array([FAR,FAR,FAR,FAR,FAR])
	var sheep:Node3D=flock.root.get_child(1)
	for i in feet.size():
		feet.fill(FAR)
		flock.lambs(2.,0.,feet,0.)
		check(flock.alert[1]==0.,"远处的羊误响应")
		feet[i]=sheep.position+Vector3(2.,0.,.8)
		flock.lambs(2.,0.,feet,0.)
		check(flock.alert[1]>.9 and flock.gaze[1]<0.,"靠近小羊 "+str(i))
		flock.lambs(2.,1.,feet,0.)
		check(flock.lids[1].visible and not flock.eyes[1].visible and flock.heads[1].position.y<.72,"羊未闭眼休息")
		feet[i]=flock.perches[0]
		flock.flutter(1.89,0.,feet)
		check(flock.butterflies[0].position.y-flock.perches[0].y>.51,"粉蝶未飞开 "+str(i))
		flock.flutter(1.89,1.,feet)
		check(flock.butterflies[0].position.distance_to(flock.perches[0])<.11,"粉蝶未停栖")
		feet[i]=town.xyz(song.HOME[0])
		for j in 20:song.pose(town,j*.04,0.,feet,.04)
		check(song.startled and song.birds[0].position.y>feet[i].y+1.,"鸟群未起飞 "+str(i))
		feet.fill(FAR)
		for j in 120:song.pose(town,.8+j*.04,0.,feet,.04)
		check(not song.startled and song.flight[0]==0.,"鸟群未落下")
		for n in life.pets.size():
			feet[i]=town.xyz(life.YARD[n]+Vector2(0,1.))
			life._yard(town,n,1.5,0.,feet,0.)
			check(life._attention[n]>.95,"院内动物未注意到伙伴 %d/%d"%[n,i])
			life._yard(town,n,1.5,1.,feet,0.)
			check(life.pets[n].get_node("Head/Dozing").visible and not life.pets[n].get_node("Head/Eyes").visible,"夜间未闭眼 "+str(n))
	check(life.pets.size()==6,"农舍与街坊数量")
	_shore(life.lake,feet)
	# 离开所有活动区，固定步长 4 秒。各组可降频，时钟不能暂停。
	town.reset_at(town.CLOCK_HILL)
	town._process(0.)
	var near:int=life.near_ticks
	var far:int=life.far_ticks
	var t:float=town.water_time
	for j in 240:town._process(1./60.)
	var count:int=life.far_ticks-far
	check(life.near_ticks==near and count>=100 and count<=120,"远处更新频率 "+str(count))
	check(is_equal_approx(town.water_time-t,4.),"降频后时钟漂移")
	print("REACTIONS feet=",feet.size()," pets=",life.pets.size()," far_updates=",count,"/1440 failures=",failed)
	quit(int(failed>0))
