extends RefCounted
## 只读现有待办判断谁在做家务。取消、换队、读档后不另留一份预约表。
const CHORES:=["洗碗","扫地","叠被子","铺被子"]
const QUILT:=["叠被子","铺被子"]

# 只在相应工作点播现有动作时用。镜头与落点分开，通行和实际结算位置不变。
static func camera_for(kind:String)->Array[Vector3]:
	match kind:
		"洗碗":return [Vector3(14.29,1.89,1.30),Vector3(12.94,2.93,2.12)]
		"扫地":return [Vector3(5.04,1.01,5.32),Vector3(4.04,1.94,7.04)]
		# 沿床尾从手这侧看过去，避免从背后把手和被沿叠在一起。
		_:return [Vector3(6.,4.55,4.10),Vector3(4.30,5.68,3.48)]

# 复用地毯上的 Blender 碎屑。把散落范围收进帚宽，交错用现有麦秆色与饼干色。
# 仅保留静态摆位，每帧先归位，中断或换层不遗留上一次扫到一半的碎屑。
static func place_crumbs(crumbs:Array,broom:Node3D)->void:
	var straw:MeshInstance3D=broom.get_node("Part02")
	for j in crumbs.size():
		var c:MeshInstance3D=crumbs[j]
		var offset:=c.position-Vector3(4.58,.558,5.23)
		c.position=Vector3(4.84,.558,5.34)+Vector3(.24,1.,.68)*offset
		c.set_meta("scatter",c.position)
		if j%3!=1:c.material_override=straw.material_override

# 先推半程，提帚回收，再把剩下的扫拢。沿帚头宽边转动，十一束帚毛同时贴地。
static func sweep_pose(m:Node3D,broom:Node3D,crumbs:Array,u:float)->void:
	var reach:=smoothstep(.02,.20,u)*(1.-smoothstep(.82,1.,u))
	var first:=smoothstep(.19,.38,u)
	var second:=smoothstep(.53,.76,u)
	var rewind:=smoothstep(.39,.53,u)
	var lift:=sin(PI*rewind)
	var z:=5.01+.33*first*(1.-rewind)+.64*second
	var pitch:=(.46-1.55*(z-5.01))*reach
	# 手跟随木柄，避免反求柄角时把扫头掀离地面。矮个靠近一步，握在更低的位置。
	var small:bool=not m.parts.has("head")
	m.position=m.position.lerp(Vector3(4.84+(.31 if small else .46),m.position.y,5.19+.24*(z-5.32)),reach)
	var right:Node3D=m.parts.right_hand
	var left:Node3D=m.parts.left_hand
	var brush:=right.global_position.lerp(Vector3(4.84,0.,z),reach)
	brush.y=.547+.04*absf(sin(pitch))+.092*lift
	broom.global_transform=Transform3D(Basis(Vector3.RIGHT,pitch),brush)
	var grip:=lerpf(maxf(.18,right.global_position.y-brush.y),.265 if small else .35,reach)
	right.global_position=broom.to_global(Vector3.UP*grip)
	left.global_position=left.global_position.lerp(broom.to_global(Vector3.UP*(.39 if small else .54)),reach)
	# 第二次推到底时，先聚成一小堆，再随帚毛经过各自落点逐粒收起。
	var edge:=5.01+minf(.50,maxf(.33*first,.64*second))
	for c:MeshInstance3D in crumbs:
		if not c.visible:continue
		var rest:Vector3=c.get_meta("scatter")
		c.position.z=maxf(rest.z,edge+.06+.19*(rest.z-5.08))
		c.visible=z+.03<c.position.z

# 在通用骨架解算后对齐床沿。各身高的手部原点不同，尤其 Yesbi 的手随头身共同关节动。
# 手先在被外张开或捏拢，随后贴着床尾收拢或抹平。只改本帧姿势，不改走路落点。
static func quilt_pose(m:Node3D,u:float,unfold:bool)->void:
	var reach:=smoothstep(.12,.28,u)*(1.-smoothstep(.76,.94,u))
	var touch:=smoothstep(.33,.62,u)*(1.-smoothstep(.75,.93,u))
	var spread:=touch if unfold else 1.-touch
	# 大头角色在压平时略收身，避免下巴盖住双手。小个子靠近后只抹到臂展内。
	var rabbit:bool=m.parts.has("head")
	m.position.z+=reach*(lerpf(.04,.085,touch) if rabbit else lerpf(-.085,-.025,touch))
	var half_width:=lerpf(.115,.28 if rabbit else .215,spread)
	var y:=4.46+.056*touch+.067*sin(PI*touch)
	var z:=lerpf(4.26,4.055,touch)
	for side in [-1,1]:
		var hand:Node3D=m.parts.right_hand if side<0 else m.parts.left_hand
		hand.global_position=hand.global_position.lerp(Vector3(6.+side*half_width,y,z),reach)

static func owner(sim,kind:String)->String:
	for i in sim.people.size():
		for job in sim.people[i].tasks:
			if job.kind==kind or (kind in QUILT and job.kind in QUILT):
				return sim.HEROES[i]
	return ""

static func blocked(sim,kind:String)->String:
	if kind=="洗碗" and sim.dirty_dishes<=0:return "碗都洗干净了"
	if kind in QUILT:
		if sim.is_bedtime():return "大家约好上床了，起床后再整理被子吧"
		if (kind=="叠被子")==sim.done.get("folded",false):return "被子已经叠好了" if kind=="叠被子" else "被子已经铺好了"
	var who:=owner(sim,kind)
	if who!="":return who+" 已经接下这件家务了"
	if sim.meeting or sim.story>0.:return "等团聚结束再安排家务吧"
	return ""

# 到水池才数碗。洗到一半又有人吃完饭，新添的碗留给下一轮。
# 旧档中途没有数过碗，按原规则结算。中断任务不会预扣。
static func finish(sim,job:Dictionary)->String:
	match job.kind:
		"洗碗":
			var count:int=clampi(job.get("wash_count",sim.dirty_dishes),0,maxi(0,sim.dirty_dishes))
			if count==0:return ""
			sim.dirty_dishes-=count
			return "洗净了 %d 只碗，%s"%[count,"水池空了" if sim.dirty_dishes==0 else "还剩 %d 只"%sim.dirty_dishes]
		"扫地":
			var crumbs:bool=sim.dirt
			sim.dirt=false
			return "扫净了餐桌旁的碎屑" if crumbs else "又扫了一遍，地上干干净净"
		"叠被子","铺被子":
			sim.done.folded=job.kind=="叠被子"
			return "把被子叠好了" if sim.done.folded else "把被子铺平了"
	return ""

static func bath_job(person:Dictionary,place:String)->Dictionary:
	for job in person.tasks:
		if job.kind=="泡澡" and job.z==(2 if place=="浴室" else 3):return job
	return {}

static func bathing(sim,place:String)->int:
	var count:=0
	for a in sim.people:
		if a.busy.begins_with("泡澡") and a.zone==(2 if place=="浴室" else 3):count+=1
	return count

static func bath_group(sim,group:Array,place:String)->Array:
	# 队首是发起者，保留给下方复核连点。已安排的同伴无需再排一次。
	var fresh:=[group.front()]
	for i in group.slice(1):
		if bath_job(sim.people[i],place).is_empty():fresh.append(i)
	return fresh

static func bath_blocked(sim,group:Array,place:String)->String:
	if sim.meeting or sim.story>0.:return "等团聚结束再泡澡吧"
	for i in group:
		var a:Dictionary=sim.people[i]
		if not bath_job(a,place).is_empty():return sim.HEROES[i]+" 已安排去"+place+"了"
		if a.busy!="" and a.tasks.is_empty():return sim.HEROES[i]+" 正忙，稍后再泡吧"
	if not sim.room_for_tasks(group):return sim.message
	return ""

static func bath_message(sim,group:Array,place:String)->String:
	var positions:=PackedStringArray()
	var names:=PackedStringArray()
	for i in group:
		var n:int=sim.people[i].tasks.size()
		names.append(sim.HEROES[i])
		if n>1:positions.append("%s 第%d项"%[sim.HEROES[i],n])
	var text:="去%s · %d 只"%[place,group.size()]
	if group.size()<=2 and positions.is_empty():text+=" · "+"、".join(names)
	if not positions.is_empty():text+="，忙完再去 · "+"、".join(positions)
	if place=="浴室" and bathing(sim,place)+group.size()>2:text+="，满员时排队"
	return text

static func leave_bath(ui,job:Dictionary)->void:
	var sim=ui.sim
	var a:Dictionary=sim.actor()
	# 只撤所点的那一项。移除普通后续待办不能让正在做的事情从头开始。
	for i in a.tasks.size():
		if not is_same(a.tasks[i],job):continue
		if job.kind!="泡澡" or job.has("tale_pose") or job.has("tale_route"):return
		var state:="已上岸" if a.busy.begins_with("泡澡") and i==0 else "已退出排队" if a.bath_wait and i==0 else "已取消泡澡"
		if i==0:
			var rest:Array=a.tasks.slice(1)
			sim.clear(sim.selected)
			a.tasks=rest
		else:a.tasks.remove_at(i)
		ui.notice(sim.HEROES[sim.selected]+" "+state)
		ui.rebuild()
		return
	ui.notice("泡澡安排已变，看看现在的待办吧")
	ui.rebuild()
