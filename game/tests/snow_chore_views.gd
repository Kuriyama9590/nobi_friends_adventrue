extends SceneTree
## 正式镜头，模拟步进。无头只验地点、道具、动作与结算，隔离横屏另存关字原帧。
## 盲审只交编号 PNG。0 是走近时的起势，1 动作，2 接触，3 结果。
const Life=preload("res://snow_street/life.tscn")
const Sim=preload("res://snow_street/life_state.gd")
const Work=preload("res://snow_street/family_housework.gd")
const LINEN:=["Together","Bundle","Quilts","Folded","Sleeping"]
var app
var s:Sim
var art
var folder:=""
var film:=false
var checks:=0
var errors:=0
var samples:={}
var frames:=0
var surfaces:={}
var rug_before:={}
const CLIP_FPS:=20
var clip_index:=0
var clip_prev:=Vector3.ZERO
var clip_clock:=0.
var clip_jump:=0.
var clip_ok:=true
var clip_saved:=0

func isolated(path:String)->bool:
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").simplify_path().to_lower().trim_suffix("/")+"/"
	return path.replace("\\","/").simplify_path().to_lower().begins_with(base)

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	film=DisplayServer.get_name()!="headless"
	folder=OS.get_environment("APPDATA")
	var safe:=isolated(ProjectSettings.globalize_path("user://")) and AudioServer.get_driver_name()=="Dummy"
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:safe=safe and isolated(OS.get_environment(key))
	if not safe or "--isolated" not in args or "--free-life" not in args or (film and ("--touch-preview" not in args or "--mobile-budget" not in args)):
		printerr("仅限 builds/verify 独立静音副本。图形采样须用隔离桌面手机横屏入口。")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String)->bool:
	checks+=1
	print("OK " if ok else "FAIL ",label)
	if not ok:errors+=1
	return ok

func step(n:=1)->void:
	for j in n:s.update(.05,Vector2.ZERO,true)

func start(place:String,count:=1)->void:
	s.teams=[[0,1,2,3,4]] if count>1 else [[0],[1],[2],[3],[4]]
	s.select(0)
	for i in 5:
		s.clear(i)
		var p:Array=Sim.Plan.PLACES[place if i<count else ("卧室" if place in ["冰箱","餐桌"] else "餐桌")]
		var a:Dictionary=s.people[i]
		a.zone=p[0]
		a.p=s.position_for(a.zone,Vector2(p[1],p[2]),i)
		a.auto=false
		a.moving=false
		check(s.nav.allows(a.zone,a.p),"%s 出发位 %d"%[place,i])

func in_view(p:Vector3)->bool:
	return not app.camera.is_position_behind(p) and root.get_visible_rect().has_point(app.camera.unproject_position(p))

func paint()->void:
	app._update_view()
	app.ui.hide()
	app.story_log.entry.hide()
	for label:Label3D in app.find_children("*","Label3D",true,false):
		if label.is_visible_in_tree():label.hide()

func capture(id:String,targets:Array=[])->void:
	check(not samples.has(id) and not app.ui.visible and not app.story_log.entry.visible and art.icons.all(func(icon):return not icon.is_visible_in_tree()),id+" 关字")
	samples[id]=true
	print("SAMPLE ",id," time=",s.time," pos=",s.actor().p," task=",s.actor().busy," left=",s.actor().remaining," camera=",app.camera.position)
	if not film:return
	for j in 2:await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	if not check(img!=null and img.get_width()>img.get_height() and img.get_height()>=1080,id+" 手机横屏短边"):return
	if check(img.save_png(folder.path_join(id+".png"))==OK,id+" 写入原帧"):frames+=1
	if id in ["C-0","C-3"]:compare_rug(id,img)
	if targets.is_empty():return
	# 同一时刻同一机位只撤受检物，再复原。不把角色挥手、相机移动算成清理差异。
	var shown:=targets.filter(func(node):return node.is_visible_in_tree())
	if not check(not shown.is_empty(),id+" 可见对照物"):return
	for node in shown:node.hide()
	for j in 2:await RenderingServer.frame_post_draw
	var other:Image=root.get_texture().get_image()
	for node in shown:node.show()
	if not check(other!=null and other.get_size()==img.get_size(),id+" 同机位对照"):return
	var changed:=0
	var hits:=[]
	var scale:=Vector2(img.get_size())/root.get_visible_rect().size
	for node in shown:
		if node.name=="Liquid":hits.append(app.camera.unproject_position(node.global_position)*scale)
	for y in range(0,img.get_height(),3):
		for x in range(0,img.get_width(),3):
			var d:=img.get_pixel(x,y)-other.get_pixel(x,y)
			if maxf(absf(d.r),maxf(absf(d.g),absf(d.b)))<=.09:continue
			changed+=1
			for k in range(hits.size()-1,-1,-1):
				if hits[k].distance_to(Vector2(x,y))<.022*img.get_height():hits.remove_at(k)
	check(changed>=12,"%s 撤物有可见差异，隔 3 像素抽样 %d 点"%[id,changed])
	if shown[0].name=="Liquid":check(hits.is_empty(),id+" 各碗残汤投影附近均有差异")

# 回到同一批落点看地毯。按实际机位重新投影，避免把收镜或走近带来的像素位移当成扫净。
func compare_rug(id:String,img:Image)->void:
	var scale:=Vector2(img.get_size())/root.get_visible_rect().size
	var changed:=0
	for c:MeshInstance3D in art.crumbs:
		if id=="C-3" and not rug_before.has(c):continue
		var p:Vector3=c.global_transform*c.get_aabb().get_center() if id=="C-0" else rug_before[c][0]
		if not check(in_view(p),id+" 地毯原落点在镜内"):continue
		var color:=img.get_pixelv(Vector2i(app.camera.unproject_position(p)*scale))
		if id=="C-0":rug_before[c]=[p,color]
		else:
			var diff:Color=color-rug_before[c][1]
			if maxf(absf(diff.r),maxf(absf(diff.g),absf(diff.b)))>.1:changed+=1
	if id=="C-3":check(changed*2>=art.crumbs.size(),"扫前扫后原落点变色 "+str(changed))

func wash_props(id:String,count:int,phase:int,hand:Vector3)->Array:
	var bowls:=[]
	var marks:=[]
	var positions:=[]
	for i in 5:
		var bowl:Node3D=art.supper.get_node_or_null("Wash%d"%i)
		if not bowl or not bowl.is_visible_in_tree():continue
		bowls.append(bowl)
		if not positions.has(bowl.global_position) and in_view(bowl.global_position):positions.append(bowl.global_position)
		var mark:=bowl.get_node_or_null("Liquid")
		if mark and mark.is_visible_in_tree():marks.append(mark)
	check(bowls.size()==count and positions.size()==count,"%s 取景内碗数 %d/%d"%[id,positions.size(),count])
	check(marks.size()==count-(1 if phase==2 else 0),"%s 残汤可见 %d"%[id,marks.size()])
	if phase in [1,2]:
		check(not bowls.is_empty() and bowls[0].global_position.distance_to(hand)<.32,id+" 洗的碗在手边")
	if phase==2:
		check(not bowls.is_empty() and bowls[0].has_node("Liquid") and not bowls[0].get_node("Liquid").is_visible_in_tree(),id+" 手边这只已洗净")
	return marks if phase==0 else bowls

func inspect(kind:String,id:String,phase:int,n:int,hand:Vector3)->Array:
	var done:=phase==3
	match kind:
		"洗碗":
			check(s.dirty_dishes==(0 if done else n),id+" 开洗不预扣，收尾清池")
			if phase in [1,2]:check(s.actor().tasks[0].get("wash_count")==n,id+" 到池数碗")
			return wash_props(id,0 if done else n,phase,hand)
		"扫地":
			var broom:Node3D=art.brooms[0]
			var visible:=0
			var nearest:=INF
			for c:MeshInstance3D in art.crumbs:
				if c.is_visible_in_tree():
					var center:=c.global_transform*c.get_aabb().get_center()
					if in_view(center):visible+=1
					nearest=minf(nearest,broom.global_position.distance_to(center))
			check(not art.crumbs.is_empty() and s.dirt!=done and visible==(0 if done else art.crumbs.size()) and (not done or art.crumbs.all(func(c):return not c.visible)),id+" 地面碎屑 "+str(visible))
			check(broom.is_visible_in_tree()==(phase in [1,2]),id+" 扫帚显隐")
			if phase==2:
				check(nearest<.32,id+" 扫帚落在碎屑旁 "+str(nearest))
				var grip:=Geometry3D.get_closest_point_to_segment(hand,broom.to_global(Vector3.UP*.16),broom.to_global(Vector3.UP*.935))
				check(grip.distance_to(hand)<.10,id+" 手握帚柄")
			return art.crumbs if phase in [0,1] else [broom] if phase==2 else []
		_:
			var folded:bool=(kind=="叠被子")==done
			var layer:String="Bundle" if folded else "Together"
			var shown:=LINEN.filter(func(key):return art.rooms.get_node(key).is_visible_in_tree())
			check(s.done.folded==folded and shown==[layer],id+" 唯一床品层 "+str(shown))
			if phase==2:
				var gap:=Vector2(hand.y,hand.z).distance_to(Vector2(4.55,4.01))
				check(gap<.24 and absf(hand.x-6.)<.6,id+" 手到床尾被沿 "+str(gap))
			return [art.rooms.get_node(layer)] if phase in [0,3] else []

# 在原四帧间逐步跟拍，不重派、换位或改变模拟步长。独立编号不计入 27 张原帧。
func clip_frame(key:String)->void:
	paint()
	var model:Node3D=art.models[0]
	if clip_index>0:
		clip_jump=maxf(clip_jump,model.global_position.distance_to(clip_prev))
		clip_ok=clip_ok and is_equal_approx(s.time-clip_clock,1./CLIP_FPS)
	clip_prev=model.global_position
	clip_clock=s.time
	clip_ok=clip_ok and model.is_visible_in_tree() and not app.ui.visible and not app.story_log.entry.visible and art.icons.all(func(icon):return not icon.is_visible_in_tree())
	if key=="C" and s.actor().busy=="扫地":
		var broom:Node3D=art.brooms[0]
		var hand:=broom.to_local(model.parts.right_hand.global_position)
		clip_ok=clip_ok and broom.is_visible_in_tree() and in_view(broom.to_global(Vector3.UP*.935)) and in_view(broom.global_position)
		clip_ok=clip_ok and hand.y>=.16 and hand.y<=.935 and Vector2(hand.x,hand.z).length()<.025
	if film:
		await RenderingServer.frame_post_draw
		var img:Image=root.get_texture().get_image()
		var path:=folder.path_join("%s-clip-%03d.png"%[key,clip_index])
		if img!=null and img.get_width()>img.get_height() and img.get_height()>=1080 and img.save_png(path)==OK:clip_saved+=1
	clip_index+=1

func chore(key:String,kind:String,place:String,n:=0)->void:
	start({"厨房":"冰箱","客厅":"餐桌","卧室":"游戏室"}[place])
	var a:=s.actor()
	var before:=s.book.size()
	var from:Vector2=a.p
	var seconds:=4. if kind=="扫地" else 3.
	s.dirty_dishes=n
	app.ui.task(place,kind,seconds)
	if not check(a.tasks.size()==1 and a.tasks[0].kind==kind,key+" 派工 "+kind):return
	var goal:Vector2=a.tasks[0].goal
	var steps:=0
	while steps<600 and a.busy=="" and not a.tasks.is_empty() and a.p.distance_to(goal)>.18:
		step()
		steps+=1
	if not check(steps>1 and a.moving and a.busy=="" and a.p.distance_to(goal)<=.18 and from.distance_to(goal)>1.,key+" 实走接近 "+str(steps)):return
	var poses:=[]
	var spread:=[]
	var clip:=key in ["A","C","D"] and "--review-clip" in OS.get_cmdline_user_args()
	if clip:
		clip_index=0
		clip_saved=0
		clip_jump=0.
		clip_ok=true
		await clip_frame(key)
	for phase in 4:
		var id:="%s-%d"%[key,phase]
		if phase==1:
			for j in 8:
				if a.busy==kind:break
				step()
				if clip:await clip_frame(key)
			if not check(a.busy==kind and a.zone==Sim.Plan.PLACES[place][0] and a.p.distance_to(goal)<.002 and s.nav.allows(a.zone,a.p),id+" 抵达 "+place):return
		if phase>0:
			var left:float=seconds*[1.,.70,.32,0.][phase]
			for j in 100:
				if a.tasks.is_empty() or (phase!=3 and a.remaining<=left+.001):break
				step()
				if clip:await clip_frame(key)
			if phase<3 and not check(a.busy==kind and not a.tasks.is_empty() and absf(a.remaining-left)<.051 and s.book.size()==before,id+" 动作进度未结算"):return
			if phase==3:check(a.busy=="" and a.tasks.is_empty() and s.book.size()==before+1,id+" 结算一次")
		paint()
		var model:Node3D=art.models[0]
		var hand:Vector3=model.parts.right_hand.global_position
		check(model.is_visible_in_tree() and in_view(hand),id+" 演员与右手在取景内")
		poses.append(hand)
		spread.append(hand.distance_to(model.parts.left_hand.global_position))
		var targets:=inspect(kind,id,phase,n,hand)
		print("DETAIL ",id," hand=",hand," broom=",art.brooms[0].position," dirt=",s.dirt," dishes=",s.dirty_dishes," folded=",s.done.folded)
		await capture(id,targets)
	if clip:
		var length:=roundi((seconds+.5)*CLIP_FPS)
		while clip_index<length:
			step()
			await clip_frame(key)
		check(clip_ok and clip_jump<.45 and clip_index==length and clip_saved==(length if film else 0) and a.tasks.is_empty(),key+" 关字连续步进至收尾，最大单步 "+str(clip_jump))
		print("CHORE_CLIP ",key," fps=",CLIP_FPS," seconds=",float(clip_index)/CLIP_FPS," samples=",clip_index," frames=",clip_saved)
	check(poses[1].distance_to(poses[2])>.04 and poses[2].distance_to(poses[3])>.04,key+" 关键、接触、收手位置有别")
	if kind in Work.QUILT:
		var delta:float=spread[2]-spread[1]
		check(delta>.05 if kind=="铺被子" else delta<-.05,key+" 铺开时分手，叠起时合手 "+str(delta))
	if kind=="洗碗":
		check(("洗净了 %d 只碗"%n) in s.message,key+" 数量反馈")
		app.ui.task(place,kind,seconds)
		check(a.tasks.is_empty() and "干净" in app.ui.notice_text,key+" 空池拒派")

func bath_frame(id:String,place:String,expected:Array,queue:Array)->void:
	paint()
	var seats:=[]
	var active:=[]
	var waiting:=[]
	for i in 5:
		var a:Dictionary=s.people[i]
		if a.bath_wait:
			waiting.append(i)
			check(art.models[i].is_visible_in_tree() and a.busy=="" and not a.tasks.is_empty() and a.p.distance_to(a.tasks[0].goal)<.002,id+" 候位者抵达且未入水")
		if not a.busy.begins_with("泡澡"):continue
		active.append(i)
		var job:=Work.bath_job(a,place)
		var seat:int=job.get("seat",-1)
		check(seat in range(2 if place=="浴室" else 5) and seat not in seats and a.p.distance_to(job.goal)<.002 and art.models[i].is_visible_in_tree(),id+" 抵达并独占席位 "+str(i))
		seats.append(seat)
	check(active==expected and waiting==queue and Work.bathing(s,place)==expected.size(),id+" 在泡 "+str(active)+" 候位 "+str(waiting))
	await capture(id)

func bath(spring:bool)->void:
	var place:="温泉" if spring else "浴室"
	var group:=[0,1,2,3,4] if spring else [0,1]
	start("后院" if spring else "游戏室",5 if spring else 3)
	app.ui.bath(spring)
	for i in group:
		var a:Dictionary=s.people[i]
		if not check(a.tasks.size()==1 and a.p.distance_to(a.tasks[0].goal)>1.,place+" 需步行 "+str(i)):return
	for j in 300:
		if Work.bathing(s,place)==group.size():break
		step()
	step(70)
	await bath_frame("G-0" if spring else "F-0",place,group,[])
	if not spring:
		s.select(2)
		app.ui.bath(false)
		check("排队" in s.message and s.actor().tasks.size()==1 and s.people[3].tasks.is_empty(),"第三只单独候位")
		for j in 220:
			if s.actor().bath_wait:break
			step()
		check(s.current(2)=="等浴缸" and s.actor().busy=="","等候不占席")
		await bath_frame("F-1",place,group,[2])
		s.select(0)
	Work.leave_bath(app.ui,Work.bath_job(s.actor(),place))
	check("已上岸" in app.ui.notice_text and s.actor().tasks.is_empty() and Work.bathing(s,place)==group.size()-1,place+" 主动离开只释放自己")
	step(70)
	s.select(1)
	await bath_frame("G-1" if spring else "F-2",place,[1,2,3,4] if spring else [1,2],[])
	step(290)
	check(s.people.all(func(a):return a.tasks.is_empty() and a.busy=="" and not a.bath_wait),place+" 全部上岸")
	await bath_frame("G-2" if spring else "F-3",place,[],[])

# 仅 --chore-edges 无头运行。用同一镜头向手心投线，检查演员和当前道具的原始网格。
# 不含着色器形变、描边或场景中其他物件，不能代替隔离原帧复核。
func clear_hand(m:Node3D,hand:Node3D,prop:Node3D)->bool:
	var eye:Vector3=app.camera.global_position
	var end:=hand.global_position
	if not hand.is_visible_in_tree() or not in_view(end):return false
	for node in [m,prop]:
		var tested:=0
		for part:MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
			if not part.is_visible_in_tree() or hand.is_ancestor_of(part) or not part.mesh:continue
			if not surfaces.has(part.mesh):surfaces[part.mesh]=part.mesh.generate_triangle_mesh()
			var shape:TriangleMesh=surfaces[part.mesh]
			if not shape:continue
			tested+=1
			if not shape.intersect_segment(part.to_local(eye),part.to_local(end)).is_empty():
				print("BLOCK ",part.get_path()," -> ",hand.get_path()," ",end)
				return false
		if tested==0:return false
	return true

func begin_job(i:int,kind:String)->bool:
	s.select(i)
	app.ui.task("厨房" if kind=="洗碗" else "客厅" if kind=="扫地" else "卧室",kind,4. if kind=="扫地" else 3.)
	for j in 450:
		if s.actor().busy==kind or s.actor().tasks.is_empty():break
		step()
	return check(s.actor().busy==kind and Work.owner(s,kind)==s.HEROES[i],s.HEROES[i]+" 到岗 "+kind)

func camera_override(kind:String)->void:
	var eye:Vector3=Work.camera_for(kind)[1]
	check(app.camera.position.is_equal_approx(eye),kind+" 默认工作镜头")
	app.yaw=1.2
	paint()
	check(not app.camera.position.is_equal_approx(eye) and is_equal_approx(app.yaw,1.2),kind+" 手动转镜优先")
	app.yaw=0.
	app.oblique=true
	paint()
	check(app.camera.projection==Camera3D.PROJECTION_ORTHOGONAL,kind+" 俯视优先")
	app.oblique=false
	paint()

func quilt_edges(i:int,kind:String)->void:
	var old:bool=s.done.folded
	var before:=s.book.size()
	var title:String=s.HEROES[i]+kind
	if not begin_job(i,kind):return
	var m:Node3D=art.models[i]
	var widths:=[]
	var linen:Node3D=art.rooms.get_node("Bundle" if old else "Together")
	step(41)
	paint()
	var pressed:Vector3=m.parts.right_hand.global_position
	s.select(4-i)
	app.ui.task("卧室",kind,3.)
	check(s.actor().tasks.is_empty() and s.people[i].busy==kind,title+" 切人不抢被子")
	s.select(i)
	s.cancel(false)
	paint()
	check(s.done.folded==old and s.book.size()==before and linen.is_visible_in_tree() and Work.owner(s,kind)=="" and pressed.distance_to(m.parts.right_hand.global_position)>.15,title+" 按到被沿时取消，收手保留原层")
	if not begin_job(i,kind):return
	for n in [18,23]:
		step(n)
		paint()
		if n==18:camera_override(kind)
		check(s.done.folded==old and linen.is_visible_in_tree(),title+" 整理中保留原床品")
		for hand:Node3D in [m.parts.right_hand,m.parts.left_hand]:
			check(clear_hand(m,hand,linen),title+" 手心视线 "+str(hand.name)+" "+str(n))
			if n==23:
				var p:=hand.global_position
				check(Vector2(p.y,p.z).distance_to(Vector2(4.52,4.01))<.10,title+" 手贴被沿 "+str(p))
		widths.append(m.parts.right_hand.global_position.distance_to(m.parts.left_hand.global_position))
	check((widths[1]-widths[0])*(1 if old else -1)>.15,title+" 双手开合方向 "+str(widths))
	step(21)
	paint()
	var layers:=LINEN.filter(func(k):return art.rooms.get_node(k).is_visible_in_tree())
	check(s.actor().tasks.is_empty() and s.book.size()==before+1 and s.done.folded!=old and layers==["Together" if old else "Bundle"],title+" 完成只换一次床品")

func wash_edges(i:int)->void:
	var title:String=s.HEROES[i]+" 洗碗"
	var next:=4-i
	var stool:Node3D=art.rooms.get_node("Lounge/KitchenStool3")
	start("冰箱")
	s.dirty_dishes=2
	var before:=s.book.size()
	if not begin_job(i,"洗碗"):return
	step(18)
	paint()
	camera_override("洗碗")
	var bowl:Node3D=art.supper.washing[0]
	var mark:Node3D=bowl.get_node("Liquid")
	var other:Node3D=art.supper.washing[1].get_node("Liquid")
	var m:Node3D=art.models[i]
	check(stool.is_visible_in_tree() and not art.supper.booster.visible and mark.is_visible_in_tree() and mark.scale.x<other.scale.x*.8 and absf(bowl.rotation.z)>.6,title+" 踏凳展开、残汤沿碗边倒出")
	check(clear_hand(m,m.parts.right_hand,bowl),title+" 倒残汤时右手视线")
	check(bowl.rotation.z>1.1 and mark.scale.x<other.scale.x*.35 and bowl.position.z<1.16 and m.position.z-bowl.position.z>.45,title+" 碗在池内，倒至低沿只剩少量残汤")
	step(12)
	paint()
	var grip:Vector3=bowl.to_local(m.parts.right_hand.global_position)
	check(not mark.visible and other.is_visible_in_tree() and grip.length()<.14 and m.parts.left_hand.global_position.distance_to(bowl.global_position)<.20,title+" 扶边擦内壁，仅第一只干净")
	check(clear_hand(m,m.parts.right_hand,bowl) and bowl.global_basis.y.dot(bowl.global_position.direction_to(app.camera.position))>.55,title+" 擦洗时能看进碗口，手在内壁")
	step(11)
	paint()
	var tipped:=bowl.global_transform
	check(absf(bowl.rotation.z)>1.2 and not mark.visible and bowl.global_position.distance_to(m.parts.right_hand.global_position)<.20,title+" 侧翻沥水")
	check(clear_hand(m,m.parts.right_hand,bowl),title+" 沥水时右手视线")
	check(bowl.global_basis.y.y<-.25 and bowl.position.z<1.1 and m.position.z-bowl.position.z>.5,title+" 沥水碗口朝下且远离脸")
	s.select(next)
	app.ui.task("厨房","洗碗",3.)
	check(s.actor().tasks.is_empty() and s.people[i].busy=="洗碗",title+" 换人不能重领")
	s.select(2)
	paint()
	check(not stool.visible and not bowl.visible and mark.visible and mark.transform.is_equal_approx(other.transform),title+" 跨楼收凳复原残汤")
	s.select(i)
	paint()
	check(stool.visible and bowl.is_visible_in_tree() and bowl.global_transform.is_equal_approx(tipped) and not mark.visible,title+" 切回续洗不跳帧")
	s.cancel(false)
	paint()
	check(not stool.visible and s.dirty_dishes==2 and s.book.size()==before and mark.is_visible_in_tree() and mark.transform.is_equal_approx(other.transform) and bowl.basis.is_equal_approx(Basis.IDENTITY),title+" 中途取消，归碗收凳不扣账")
	if not begin_job(next,"洗碗"):return
	step(30)
	paint()
	check(not mark.visible and stool.visible and s.actor().tasks[0].wash_count==2,title+" 另一个人接手两只")
	step(32)
	paint()
	check(s.dirty_dishes==0 and s.book.size()==before+1 and not stool.visible and not bowl.visible and mark.visible and mark.transform.is_equal_approx(other.transform),title+" 洗完收凳，只结算一次并还原隐藏碗")

func overlap_meal()->void:
	start("冰箱")
	s.dirty_dishes=1
	if not begin_job(0,"洗碗"):return
	if not check(s.bag.cook(1,"胡萝卜浓汤"),"为另一人备汤"):return
	s.select(1)
	s.actor().zone=1
	s.actor().p=Vector2(7.6,8.15)
	app.ui.task("餐桌","吃饭",2.5,"胡萝卜浓汤")
	step(31)
	paint()
	var serving:Node3D=art.supper.bowls[1]
	var washing:Node3D=art.supper.washing[0]
	check(s.people[0].busy=="洗碗" and s.actor().busy.begins_with("吃饭") and not washing.get_node("Liquid").visible and serving.get_node("Liquid").is_visible_in_tree(),"同层切到喝汤的人，洗净碗不影响餐桌汤面")
	step(22)
	paint()
	check(s.dirty_dishes==2 and s.people[0].tasks[0].wash_count==1 and not serving.visible and art.supper.washing[1].get_node("Liquid").is_visible_in_tree(),"后吃完的一只保留残汤")
	step(10)
	paint()
	check(s.dirty_dishes==1 and washing.get_node("Liquid").is_visible_in_tree() and not art.supper.washing[1].visible and not art.rooms.get_node("Lounge/KitchenStool3").visible,"只洗先到的一只，收凳并复原剩碗")

func visible_past_actor(m:Node3D,p:Vector3)->bool:
	if not in_view(p):return false
	for part:MeshInstance3D in m.find_children("*","MeshInstance3D",true,false):
		if not part.is_visible_in_tree() or not part.mesh:continue
		if not surfaces.has(part.mesh):surfaces[part.mesh]=part.mesh.generate_triangle_mesh()
		var shape:TriangleMesh=surfaces[part.mesh]
		if shape and not shape.intersect_segment(part.to_local(app.camera.global_position),part.to_local(p)).is_empty():
			print("BLOCK ",part.get_path()," -> ",p)
			return false
	return true

func sweep_edges(i:int)->void:
	start("餐桌")
	s.dirt=true
	var title:String=s.HEROES[i]+" 扫地"
	var m:Node3D=art.models[i]
	var broom:Node3D=art.brooms[i]
	var before:=s.book.size()
	paint()
	var scatter:Array=art.crumbs.map(func(c):return c.position)
	if not begin_job(i,"扫地"):return
	var previous:=Vector3.ZERO
	for n in [24,31]:
		step(n)
		paint()
		if n==24:camera_override("扫地")
		var tip:=broom.to_global(Vector3.UP*.935)
		var base:=broom.global_position
		var pixels:float=app.camera.unproject_position(tip).distance_to(app.camera.unproject_position(base))
		check(broom.is_visible_in_tree() and pixels>root.get_visible_rect().size.y*.32 and visible_past_actor(m,tip) and visible_past_actor(m,broom.to_global(Vector3.UP*.74)),title+" 柄梢与上段清楚入镜 "+str(pixels))
		for label in ["Part02","Part12"]:
			var tuft:MeshInstance3D=broom.get_node(label)
			var foot:=Vector3.INF
			for local:Vector3 in tuft.mesh.get_faces():
				var world:=tuft.to_global(local)
				if world.y<foot.y:foot=world
			check(absf(foot.y-.554)<.008 and visible_past_actor(m,foot),title+" 两侧帚毛贴地 "+str(foot))
		for hand:Node3D in [m.parts.right_hand,m.parts.left_hand]:
			var point:=broom.to_local(hand.global_position)
			check(point.y>.20 and point.y<.9 and Vector2(point.x,point.z).length()<.025,title+" 双手握在柄上 "+str(point))
		var count:=0
		for j in art.crumbs.size():
			var c:MeshInstance3D=art.crumbs[j]
			if c.is_visible_in_tree() and in_view(c.global_position) and c.position.z>scatter[j].z+.03:count+=1
		check(count>0 and (n==24 or (count==scatter.size() and base.z-previous.z>.22)),title+" 帚毛向前扫过碎屑 "+str(count))
		previous=base
	step(2)
	paint()
	var left:int=art.crumbs.filter(func(c):return c.is_visible_in_tree()).size()
	check(left>0 and left<scatter.size() and s.dirt,title+" 帚毛扫过堆边，逐粒收起，还剩 "+str(left))
	s.cancel(false)
	paint()
	check(not broom.visible and s.dirt and s.book.size()==before and art.crumbs.all(func(c):return c.is_visible_in_tree()) and art.crumbs.map(func(c):return c.position)==scatter,title+" 取消还原全部落点")
	if not begin_job(i,"扫地"):return
	step(63)
	paint()
	check(s.dirt and broom.is_visible_in_tree() and art.crumbs.all(func(c):return not c.visible) and s.book.size()==before,title+" 收帚近景已净，未提前结算")
	step(19)
	paint()
	check(not s.dirt and s.book.size()==before+1 and not broom.visible and art.crumbs.all(func(c):return not c.visible) and scatter.all(func(p):return in_view(p)),title+" 完成后原落点仍在镜内且干净")

func chore_edges()->void:
	for i in [0,4]:
		wash_edges(i)
		sweep_edges(i)
		start("游戏室")
		for kind in Work.QUILT:quilt_edges(i,kind)
	overlap_meal()
	surfaces.clear()

func run()->void:
	app=Life.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.music.finish()
	app.eve.audio=false
	app.chatter.enabled=false
	app.tale.begin_daily()
	s=app.sim
	art=app.art
	app.ui.hide()
	s.done.shared_bed=true
	s.done.folded=false
	s.dirt=true
	await process_frame
	print("CHORE_VIEWPORT physical=",root.size," logical=",root.get_visible_rect().size," phone=",app.ui.phone," mobile=",app.mobile_budget.active," film=",film)
	if film:check(app.ui.phone and app.mobile_budget.active,"触屏与移动预算")
	await chore("A","洗碗","厨房",1)
	await chore("B","洗碗","厨房",5)
	await chore("C","扫地","客厅")
	await chore("D","叠被子","卧室")
	await chore("E","铺被子","卧室")
	await bath(false)
	await bath(true)
	check(samples.size()==27 and frames==(27 if film else 0),"五组四帧与浴缸四帧、温泉三帧齐全")
	if not film and "--chore-edges" in OS.get_cmdline_user_args():
		var prior:=checks
		var failed:=errors
		chore_edges()
		print("CHORE_EDGES ",checks-prior," checks, ",errors-failed," failures")
	app.queue_free()
	await process_frame
	print("CHORE_VIEWS ",checks," checks, ",errors," failures, ",samples.size()," samples, ",frames," frames")
	quit(int(errors!=0))
