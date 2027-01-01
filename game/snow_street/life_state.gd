extends RefCounted
const Housework=preload("res://snow_street/family_housework.gd")
const Spacing=preload("res://snow_street/party_spacing.gd")
const Plan=preload("res://snow_street/home_plan.gd")
const Pantry=preload("res://snow_street/pantry.gd")
const Days=preload("res://snow_street/winter_days.gd")
const Overnight=preload("res://snow_street/family_overnight.gd")
const Swim=preload("res://snow_street/river_swim.gd")
var swim:=Swim.new()
const Autonomous=preload("res://snow_street/autonomous_daily.gd")
const SaveStore=preload("res://snow_street/save_store.gd")
var days:=Days.new()
var month:=12
var year:=2026
const Cast=preload("res://nobi_study/friend_models.gd")
const HEROES=Cast.HEROES
const AREAS=["街坊","一楼","二楼","后院","游乐厅","音乐厅"]+Plan.Shops.NAMES
const AUTO=["去看圣诞树","摆餐具","看绘本","玩小火车","整理草莓"]
const DEST=["圣诞树","餐桌","沙发","游戏室","冰箱"]
const HOURS=Pantry.Catalog.LEGACY_HOURS
const LINE=[Vector2.ZERO,Vector2(-1.27,.05),Vector2(1.27,.01),Vector2(-2.38,.35),Vector2(2.35,.35)]
const OFFSET=[Vector2.ZERO,Vector2(-1.27,-.24),Vector2(1.27,-.24),Vector2(-.9,1.02),Vector2(.82,1.09)]
const PARTY=[Vector2(5.61,5.06),Vector2(4.32,4.78),Vector2(6.93,4.6),Vector2(5.4,6.09),Vector2(6.17,6.12)]
const STAIRS=[Vector3(17,.46,8.85),Vector3(17,2.25,12.7),Vector3(19,2.25,12.7),Vector3(18.8,4.10,8.85)]
## 电玩城楼梯：一层 (26.5,14.1) 上到 (26.5,7.1) 平台高 2.56，横穿到 (28.6,7.1)，再上到 (28.6,14.1) 高 5.06。
const STAIRS_ARCADE=[Vector3(-37.5,.06,-58.9),Vector3(-37.5,2.56,-65.9),Vector3(-35.4,2.56,-65.9),Vector3(-35.4,5.06,-58.9)]
## 走过最后一级再停下来，让后面的朋友也能落脚。
const ARCADE_STAIR_GAP:=1.65
const ARCADE_CLEAR:=Vector2(0.,1.45)
## 旧地名与旧委托名迁移到 07 街区，保持原轮次和 token。
const OLD_JOBS={"帮大熊猫把信分进邮筒":["兑换台","帮大熊猫整理兑换台的奖券"],
	"帮三花猫把绘本摆回书架":["静雪花园","帮三花猫摆好静雪花园的陈列品"],
	"给大熊猫送茶叶":["街角歇脚处","给大熊猫送茶叶到街角歇脚处"]}
## 旧外景地名沿用原停靠点，换成现在的地块名字；只改目的地名称，不改玩法。
const OLD_PLACES={"绘本馆":"静雪花园","邮局":"街角歇脚处"}
var nav:Plan
var arcade:Dictionary={}
var bag:=Pantry.new(days.purse)
var people:Array=[]
var teams:Array=[[0,1,2,3,4]]
var saved_teams:Array=[]
var selected:=0
var minutes:=18.*60.
var pace:=1.
var time:=0.
var message:=""
var flash_until:=0.
var manual:=false
var restore_arrival:=false
var history:Array=[]
# 每行只留当时显示的场名、角色与原文，重看小演出时也保留实际走过的分支。
const LOG_LIMIT:=1024
const LOG_TITLES:={"menu":"再来一碗 · 买菜单","lunch":"再来一碗 · 午饭"}
var story_log:Array=[]
var done:Dictionary={}
var story:=0.
var story_seen:=false
var midnight_settled:=false
var transition:=0.
var book:Array=[]
var meeting:=false
var tree_on:=true
var dirt:=true
var dirty_dishes:=0
var greetings:=0
var date:=24
var last_save_result:=SaveStore.Result.OK
## 同一份生活对象复用锁服务，使 350ms 手动重试能累计单调宽限；不跨对象共享。
var _save_store:=SaveStore.new()

func waiting_for_supper()->Array[String]:
	var waiting:Array[String]=[]
	for i in people.size():
		var a:Dictionary=people[i]
		if a.zone!=1 or a.p.distance_to(Vector2(5.75,5.02))>=2. or a.stair>=0. or (not a.tasks.is_empty() and a.p.distance_to(PARTY[i])>.3):
			waiting.append(HEROES[i])
	return waiting

func leave_supper()->void:
	if not meeting:return
	meeting=false
	# 只撤回本次叫饭。途中另排的采买、送信和其他队伍的任务要继续。
	for i in people.size():
		var a:Dictionary=people[i]
		if a.tasks.is_empty() or a.tasks[0].kind!="围炉":continue
		var rest:Array=a.tasks.slice(1)
		clear(i)
		a.tasks=rest

func _init(rects:Array)->void:
	nav=Plan.new(rects)
	for i in 5:
		people.append({"p":Vector2(10.,22.75)+LINE[i],"zone":0,"face":0.,"moving":false,"stride":0.,"auto":false,
			"look":Cast.HOLIDAY[i],"tasks":[],"path":PackedVector2Array(),"busy":"","remaining":0.,"waiting":false,
			"next_idle":7.+3.*i,"stair":-1.,"intent":"","trail":false,"bath_wait":false})

func say(text:String)->void:
	message=text
	flash_until=Time.get_ticks_msec()*.001+3.2

func team(i:int)->Array:
	for t in teams:
		if i in t:return t
	return []

func actor()->Dictionary:return people[selected]

static func area_name(zone:int)->String:
	return Plan.Shops.TAILOR_NAME if zone==Plan.Shops.TAILOR else AREAS[zone]

func clear(i:int)->void:
	var a:Dictionary=people[i]
	if i==days.stamps%5:days.release_pose()
	if days.night.active>=0 and i in days.night.pair():days.night.cancel(self)
	a.tasks=[]
	a.path=PackedVector2Array()
	a.waiting=false
	a.remaining=0.
	a.busy=""
	a.intent=""
	a.stair=-1.
	a.moving=false
	a.trail=false
	a.bath_wait=false
	a.next_idle=time+14.

func cancel(all_members:=true)->void:
	for i in team(selected) if all_members else [selected]:clear(i)
	history.clear()
	manual=false

func select(i:int)->void:
	if i!=selected:days.games.tent.stop()
	if selected!=i:days.release_pose()
	selected=i
	manual=false
	history.clear()

func detach(i:int)->void:
	var t:=team(i)
	if t.size()==1:return
	t.erase(i)
	teams.append([i])
	clear(i)
	manual=false
	history.clear()

func join(i:int)->void:
	if i==selected:return
	var to:=team(selected)
	var old:=team(i)
	if old==to:return
	old.erase(i)
	if old.is_empty():teams.erase(old)
	to.append(i)
	clear(i)
	gather_one(i,actor().zone,actor().p,to.size()-1)

func lead(i:int)->void:
	var t:=team(i)
	t.erase(i)
	t.push_front(i)
	select(i)

func position_for(zone:int,goal:Vector2,rank:int)->Vector2:
	# 按相同顺序预留前面几只的落脚点，避免在狭窄的门口选中同一空位。
	var taken:=[goal]
	# 岸钓时让同队伙伴在身后沿砂地站开，给鱼竿和浮漂留出正前方。
	var offsets:Array=OFFSET
	if zone==0 and goal.y>=7. and goal.y<=11. and goal.x>=75.:
		offsets=Days.River.ANGLERS
	elif zone==0 and goal.x>=53. and goal.y<7.:
		# 只有两侧各半米的余地时，沿路排队，端头的队伍朝来路站。
		if goal.x>=68. and absf(goal.x-Plan.Walk.River.path_x(goal.y))<=.5 and goal.y<=-49.:
			offsets=[Vector2.ZERO]
			for k in range(1,5):
				var z:=goal.y+1.13*k
				offsets.append(Vector2(Plan.Walk.River.path_x(z),z)-goal)
		elif absf(goal.y-Plan.Walk.River.GARDEN_Z)<=.5 or absf(goal.y-Plan.Walk.River.STAIR_Z)<=.8:
			offsets=LINE
	for j in range(1,rank+1):
		var best:=goal
		var score:=-INF
		# 成排的机器围住拐角时，队伍往过道方向多找几排，不挤在机门前。
		var rings:=10 if zone==0 and goal.x>=53. else 7 if zone==Plan.Shops.LAUNDRY else 3
		for n in 1+16*rings:
			var r:float=1.17+floorf((n-1)/16.)*.38
			var offset:Vector2=offsets[j] if n==0 else Vector2.RIGHT.rotated((n+j*4)*TAU/16.)*r
			var q:=goal+offset
			if not nav.allows(zone,q) or not nav.clear(zone,goal,q):continue
			var gap:=INF
			for point in taken:gap=minf(gap,q.distance_to(point))
			var value:=minf(gap,1.14)-.04*offset.distance_to(offsets[j])
			if value>score:
				score=value
				best=q
			if n==0 and gap>1.08:break
			if n>=48 and value>=1.06:break
		taken.append(best)
	return taken.back()

func gather_one(i:int,zone:int,p:Vector2,rank:int)->void:
	queue(i,zone,position_for(zone,p,rank),"集合")

func gather()->void:
	var zone:int=actor().zone
	var p:Vector2=actor().p
	teams=[[selected]]
	for i in 5:
		clear(i)
		if i!=selected:
			teams[0].append(i)
			gather_one(i,zone,p,teams[0].size()-1)
	say("大家正在赶来")

func choose_preset(which:int)->void:
	for i in 5:clear(i)
	manual=false
	history.clear()
	match which:
		0:teams=[[0],[1],[2],[3],[4]]
		1:teams=[[0,1],[2,3],[4]]
		2:teams=saved_teams.duplicate(true)
	for t in teams:
		var a:Dictionary=people[t[0]]
		for j in range(1,t.size()):gather_one(t[j],a.zone,a.p,j)

const TASK_LIMIT:=24

func room_for_tasks(group:Array,count:=1)->bool:
	for i in group:
		if people[i].tasks.size()+count>TASK_LIMIT:
			say(HEROES[i]+" 的待办已满，先完成或移走一件吧")
			return false
	return true

func has_route(group:Array)->bool:
	for i in group:
		var a:Dictionary=people[i]
		if not a.tasks.is_empty() or a.busy!="" or a.stair>=0.:return true
	return false

func queue(i:int,zone:int,goal:Vector2,what:String,kind:="",item:="",duration:=0.)->bool:
	var a:Dictionary=people[i]
	if not room_for_tasks([i]):return false
	if zone==1 and days.games.tent.built() and Days.Games.Tent.covers(goal):return false
	if days.games.tent.holds(i):days.games.tent.stop()
	if story>0.:
		story=0.
		days.night.ending=false
	a.tasks.append({"z":zone,"goal":goal,"label":what,"kind":kind,"item":item,"duration":duration})
	a.trail=false
	if a.tasks.size()==1:a.bath_wait=false
	a.next_idle=time+14.
	return true

func order(zone:int,goal:Vector2,label:String,append:=false,kind:="",item:="",duration:=0.,solo:=false)->bool:
	if not nav.allows(zone,goal):
		say("这里没有落脚处")
		return false
	var t:=[selected] if solo else team(selected).duplicate()
	# 先查全组，再改动任何人的任务、路线或手动跟随状态。
	if append and not room_for_tasks(t):return false
	t.erase(selected)
	t.push_front(selected)
	manual=false
	history.clear()
	for j in t.size():
		if not append:clear(t[j])
		var together:=kind in ["泡澡","合影","围炉"]
		if j==0 or together:
			queue(t[j],zone,position_for(zone,goal,j),label,kind,item,duration)
		else:queue(t[j],zone,position_for(zone,goal,j),"同行 · "+label)
	return true

func is_bedtime()->bool:
	return people.any(func(a):return a.tasks.any(func(t):return t.kind=="睡觉"))

func sleep_together(wake_day:=-1)->bool:
	var overnight:=wake_day!=-1
	if overnight or days.daily_home():
		var why:=Overnight.reason(self,overnight)
		if why=="" and overnight and wake_day!=Overnight.tomorrow(self):why="日期变了，请重新确认起床时间。"
		if why!="":
			say(why)
			return false
	elif is_bedtime() or not room_for_tasks(range(5)):return false
	# 不合并分队，不覆盖在途委托。五个站位都在原有床尾通道。
	var label:="小憩" if days.daily_home() else "睡觉"
	for i in 5:
		queue(i,2,Vector2(3.+1.5*i,4.98),"一起过夜" if overnight else label,"睡觉","",18.)
		# 随原任务存读，撤掉任务或提前起床就不再跳时。
		if overnight:people[i].tasks.back().wake_day=wake_day
	manual=false
	history.clear()
	if overnight:say("各自忙完再上床，睡到%s 09:00。"%Overnight.Diary.calendar(wake_day))
	elif days.daily_home():say("一起小憩一会儿，时钟照常走。")
	else:say("等大家到齐，一起钻进大被窝")
	return true

func settle_beds()->void:
	if not people.any(func(a):return a.busy=="等伙伴上床"):return
	if not people.all(func(a):return a.tasks.any(func(t):return t.kind=="睡觉")):
		# 有人换了行程，取消这次集合，保留其他待办。
		for a in people:
			if a.busy=="等伙伴上床":a.busy=""
			if a.tasks.size() and a.tasks[0].kind=="睡觉":
				a.path=PackedVector2Array()
				a.stair=-1.
			a.tasks=a.tasks.filter(func(t):return t.kind!="睡觉")
		return
	if not people.all(func(a):return a.busy=="等伙伴上床"):return
	done.shared_bed=true
	done.folded=false
	for a in people:
		a.busy="睡觉"
		a.remaining=a.tasks[0].duration
		a.face=0.
	days.bonds.bedtime(self)

func visit(place:String,append:=false,kind:="",item:="",duration:=0.,solo:=false)->bool:
	if kind=="洗碗" or (append and kind in Housework.CHORES):
		var reason:=Housework.blocked(self,kind)
		if reason!="":
			say(reason)
			return false
	var loc:Array=Plan.PLACES[place]
	if place in ["一楼电梯","二楼电梯"] and not append and has_route([selected] if solo else team(selected)):
		say("本队还有行程，先确认换乘或排到待办最后")
		return false
	if kind=="烹饪" and item=="胡萝卜浓汤":
		loc=[1,14.21,3.12]
	var text:=place if kind=="" else kind+(" · "+item if item!="" else "")
	# 上楼、下楼走到另一层平台内侧，正常寻路仍以梯口为交接点。
	if not append and place=="上楼":
		return order(5,Plan.DOORS[5][0]+ARCADE_CLEAR,text,append,kind,item,duration,solo)
	if not append and place=="下楼":
		return order(4,Plan.DOORS[5][1]+ARCADE_CLEAR,text,append,kind,item,duration,solo)
	if lift(place,append,kind,item,duration,solo):return true
	return order(loc[0],Vector2(loc[1],loc[2]),text,append,kind,item,duration,solo)

## 电梯直接换层：站在电玩城一层点了二楼电梯，或站在二层点了一楼电梯，本队当层的人随电梯过去。
func lift(place:String,append:bool,kind:String,item:String,duration:float,solo:bool)->bool:
	var dest:int=-1
	if place=="二楼电梯":dest=5
	elif place=="一楼电梯":dest=4
	if dest<0 or append:return false
	var a:Dictionary=actor()
	if a.zone not in [4,5] or a.zone==dest:return false
	var loc:Array=Plan.PLACES[place]
	var goal:=Vector2(loc[1],loc[2])
	if kind=="烹饪" and item=="胡萝卜浓汤":
		loc=[1,14.21,3.12]
	var text:=place if kind=="" else kind+(" · "+item if item!="" else "")
	var t:Array=[selected] if solo else team(selected).duplicate()
	if has_route(t):return false
	t.erase(selected)
	t.push_front(selected)
	manual=false
	history.clear()
	for j in t.size():
		var b:Dictionary=people[t[j]]
		clear(t[j])
		if b.zone in [4,5] and b.zone!=dest:
			b.zone=dest
			b.p=goal
		var together:=kind in ["泡澡","合影","围炉"]
		if j==0 or together:queue(t[j],dest,position_for(dest,goal,j),text,kind,item,duration)
		else:queue(t[j],dest,position_for(dest,goal,j),"同行 · "+text)
	return true

func relocate(index:int,dir:int)->void:
	var a:Dictionary=actor()
	if index<0 or index>=a.tasks.size():return
	if dir!=0 and (index+dir<0 or index+dir>=a.tasks.size()):return
	if days.night.active>=0 and selected in days.night.pair():
		if index==0 and dir==0:days.night.cancel(self)
		else:say("赴约途中请先取消邀约，再调整顺序")
		return
	var keep:Array=a.tasks.duplicate(true)
	var task:Dictionary=keep.pop_at(index)
	if dir!=0:
		keep.insert(index+dir,task)
		var previous:={}
		for step in keep:
			if step.has("supper"):
				if step.kind!="购物":previous[step.supper]=true
				elif previous.has(step.supper):
					say("要先买齐材料才能备餐哦")
					return
			if step.kind=="街坊委托":previous[step.item]=true
			if previous.has(step.get("delivery","")):
				say("先买好东西，再去送货吧")
				return
	elif task.has("supper"):
		keep=keep.filter(func(step):return step.get("supper","")!=task.supper)
	elif task.kind=="街坊委托":
		keep=keep.filter(func(step):return step.get("delivery","")!=task.item)
	elif task.has("delivery"):
		keep=keep.filter(func(step):return step.kind!="街坊委托" or step.item!=task.delivery)
	clear(selected)
	a.tasks=keep

func current(i:int)->String:
	var a:Dictionary=people[i]
	if a.waiting:return "等绿灯"
	if a.get("bath_wait",false):return "等浴缸"
	if a.stair>=0:return "走楼梯"
	if a.tasks.size() and a.tasks[0].kind=="街坊委托":
		return Days.Ledger.caption(a.busy if a.busy!="" else a.tasks[0].label)
	if a.busy!="":return a.busy
	if a.tasks.size():return a.tasks[0].label
	if a.moving:return "走路"
	return "自由活动" if a.auto else "休息"

func plan_next(i:int)->void:
	var a:Dictionary=people[i]
	var job:Dictionary=a.tasks[0]
	var target:Vector2=job.goal
	if a.zone!=job.z:
		var to:int=Plan.next_zone(a.zone,job.z)
		var edge:int=Plan.door_edge(a.zone,to)
		target=Plan.door(edge,a.zone)
	a.path=nav.solve(a.zone,a.p,target)
	if a.path.is_empty():
		say(HEROES[i]+" 去不了这里，已停下")
		clear(i)

func next_room(i:int)->void:
	var a:Dictionary=people[i]
	var to:int=Plan.next_zone(a.zone,a.tasks[0].z)
	if a.zone==2 or to==2 or (a.zone==4 or a.zone==5) and (to==4 or to==5):
		a.stair=0.
		return
	var edge:int=Plan.door_edge(a.zone,to)
	a.zone=to
	a.p=Plan.door(edge,to)
	a.face=PI if edge==3 and to==3 or edge==0 and to==1 or to>=Plan.Shops.FIRST else 0.

func at(i:int)->Vector3:
	var a:Dictionary=people[i]
	if a.stair>=0.:
		if a.zone==4 or a.zone==5:
			var arc:float=3.-a.stair if a.zone==5 else a.stair
			var aj:=clampi(floori(arc),0,2)
			return STAIRS_ARCADE[aj].lerp(STAIRS_ARCADE[aj+1],arc-aj)
		var t:float=3.-a.stair if a.zone==2 else a.stair
		var j:=clampi(floori(t),0,2)
		var pos:Vector3=STAIRS[j].lerp(STAIRS[j+1],t-j)
		# 一户建的九级木踏板从 z=9.785 开始，每级深 .285。两端都有平地，
		# 从门口开始匀速升降会提前悬空，最后又陷入平台。经过踏板中心时贴住表面。
		var rise:=clampf((pos.z-9.5)/.285,0.,10.)
		if j==0:
			# 下段每级的前缘木条比踏板中心早 .19 米出现。迈过木条前抬脚，
			# 到下一块踏板中心放平，平台和入口保持原高。上段的木条在下坡一侧。
			var toe:=smoothstep(9.41,9.54,pos.z)*(.017+.023*sin(TAU*rise))
			pos.y=minf(2.25,.46+rise*.18+toe)
		if j==2:pos.y=maxf(2.25,4.10-rise*.18-.05*minf(1.,rise))
		return pos
	return Vector3(a.p.x,nav.ground(a.zone,a.p),a.p.y)

## 保留旧档的三段进度值。每段按实际距离走，折返平台比两侧坡段短。
static func arcade_step(progress:float,distance:float)->float:
	for leg in range(floori(progress),3):
		var length:float=STAIRS_ARCADE[leg].distance_to(STAIRS_ARCADE[leg+1])
		var left:float=(leg+1.-progress)*length
		if distance<left:return progress+distance/length
		distance-=left
		progress=leg+1.
	return 3.

static func going_up_or_down(a:Dictionary)->bool:
	if a.tasks.is_empty() or a.remaining>0.:return false
	# 音乐厅通往其它区域必经游乐厅，游乐厅去街上则走正门。
	return (a.zone==4 and a.tasks[0].z==5) or (a.zone==5 and a.tasks[0].z!=5)

## 最后一段按到入口的距离排队，已上梯的人要先走出一个身位。
func arcade_hold(i:int,a:Dictionary,door:Vector2,step:Vector2)->bool:
	var here:float=a.p.distance_to(door)
	var left:=step.distance_to(door)
	if left>here+.001:return false
	for j in 5:
		if j==i:continue
		var other:Dictionary=people[j]
		if other.zone!=a.zone:continue
		if other.stair>=0.:
			var lead:float=other.stair*STAIRS_ARCADE[0].distance_to(STAIRS_ARCADE[1])
			if lead+left<ARCADE_STAIR_GAP:return true
		elif going_up_or_down(other):
			var gap:float=other.p.distance_to(door)
			if gap<here-.001 or (absf(gap-here)<=.001 and j<i):
				if left<gap+ARCADE_STAIR_GAP:return true
	return false

func open(shop:String)->bool:
	var hours:=Pantry.Catalog.hours(shop)
	if hours.is_empty():return false
	return minutes>=hours[0]*60 and minutes<hours[1]*60

func note(s:String)->void:
	book.push_front(clock_text()+"  "+s)
	if book.size()>28:book.pop_back()
	say(s)

# 两只分别完成，先结束的一只只在对方同一次任务上留个标记。旧档没有配对信息，不猜搭档。
func _clap_done(i:int,task:Dictionary)->void:
	var parts:PackedStringArray=task.item.split(":")
	if parts.size()!=3 or parts[0] not in ["0","1","2","3","4"] or parts[1] not in ["0","1","2","3","4"]:return
	var pair:=[int(parts[0]),int(parts[1])]
	if pair[0]==pair[1] or i not in pair or not days.bonds.enabled(self):return
	var j:int=pair[1] if i==pair[0] else pair[0]
	var peer:Dictionary=people[j]
	if not nearby(i,j) or people[i].p.distance_to(peer.p)>1.1 or not nav.clear(peer.zone,people[i].p,peer.p):return
	if task.get("met",-1)==j:
		days.diary.record(self,"击掌",pair,"面对面伸出手，啪地击了个掌。")
	elif peer.busy=="击掌" and not peer.tasks.is_empty() and peer.tasks[0].kind=="击掌" and peer.tasks[0].item==task.item:
		peer.tasks[0].met=i

func complete(i:int)->void:
	var a:Dictionary=people[i]
	var task:Dictionary=a.tasks.pop_front()
	if task.kind=="":days.finish_walk(self,i,task)
	var result:String=task.label
	var ok:=true
	match task.kind:
		"街坊委托","摆热可可","家居":
			match task.kind:
				"街坊委托":ok=days.finish(self,i,task.item)
				"摆热可可":ok=days.serve(self,i)
				"家居":ok=days.use(self,task.item,i)
			if ok:
				done[task.kind]=true
				if task.kind=="街坊委托":days.diary.record(self,"街坊",[i],result)
				if task.kind=="摆热可可":days.diary.record(self,"来客",[i],"在家里摆好了热可可。")
			a.busy=""
			a.remaining=0.
			a.next_idle=time+10.+i*2.
			return
		"购物":
			var shop:="便利店" if task.goal.x< -45 and task.goal.y>29 else "商店街" if task.goal.x<0 else "奶茶店"
			if task.z>=Plan.Shops.FIRST:shop=Plan.Shops.cashier(task.z)
			if shop=="" or not open(shop):
				say(shop+"已打烊，没扣萝卜币")
				ok=false
			elif a.zone!=task.z or not bag.buy(i,task.item,shop):
				ok=false
				say(bag.error)
			else:
				days.tea.bought(self,i,shop,task.item)
				result=shop+" · "+task.item+" 已装进背包"
			if not ok and task.has("supper"):
				a.tasks=a.tasks.filter(func(step):return step.get("supper","")!=task.supper)
			if not ok and task.has("delivery"):
				a.tasks=a.tasks.filter(func(step):return step.kind!="街坊委托" or step.item!=task.delivery)
		"烹饪":
			var receipt:={}
			ok=bag.cook(i,task.item,receipt)
			if not ok:say(bag.error)
			else:
				result="做了"+task.item+"，放上餐桌"
				if not receipt.is_empty():result+="，用上了"+Pantry.harvest_note(receipt)
		"吃饭":
			ok=bag.eat(7,task.item)
			if ok:
				dirty_dishes+=1
				preload("res://snow_street/breakfast.gd").ate(self,task.item)
			else:say(bag.error)
		"备餐":
			if i==1:tree_on=true
		"扫地","洗碗","叠被子","铺被子":
			result=Housework.finish(self,task)
			ok=result!=""
			if not ok:say("碗都洗干净了")
		"泡澡":
			result="泡完温泉，上岸了" if task.z==3 else "洗好澡，离开浴缸了"
		"点树灯":tree_on=not tree_on
		"拉铃":done["bell"]=time
		"送礼":
			var recipient:=int(task.item)
			var gift:String=task.get("gift","")
			# 旧版没记礼物名。仅当包内只有一种物品时才有唯一答案。
			if not task.has("gift"):
				var options:=bag.items(i)
				if options.size()==1:gift=options.keys()[0]
			if recipient not in range(5) or recipient==i or not nearby(i,recipient):
				ok=false
				say("伙伴走远了，礼物还在随身包里")
			elif gift=="" or bag.quantity(i,gift)<1:
				ok=false
				say("找不到选好的礼物，请重新选一件")
			else:
				ok=bag.transfer(i,recipient,gift)
				if not ok:say(bag.error)
				result="把"+gift+"送给了"+HEROES[recipient]
	if ok and task.kind!="" and (task.kind!="睡觉" or i==selected):
		done[task.kind]=true
		match task.kind:
			"烹饪":days.diary.record(self,"厨房",[i],result+"。")
			"送礼":days.diary.record(self,"送礼",[i,int(task.item)],result+"。")
			"拉铃":days.diary.record(self,"散步",[i],"在听雪亭摇响了铃铛。")
			"击掌":_clap_done(i,task)
		note(HEROES[i]+" · "+result)
	a.busy=""
	a.remaining=0.
	a.next_idle=time+10.+i*2.

func nearby(a:int,b:int)->bool:
	return people[a].zone==people[b].zone and at(a).distance_to(at(b))<2.8

func clock_text()->String:return "%02d:%02d"%[int(minutes/60.)%24,int(minutes)%60]

# 仅在本次街面 update 内有效，手动任务仍由 advance 优先处理。
var tracks_occupant:=-1
func schedule(i:int)->void:
	if i==tracks_occupant or days.games.tent.holds(i):return
	var a:Dictionary=people[i]
	if not a.auto or i==selected or team(i).size()>1 or time<a.next_idle:return
	if i in days.river.party or i==days.river.fisher:return
	if days.habits.idle.speaking(self,i):return
	a.next_idle=time+25.
	if days.habits.schedule(self,i):return
	var k:=int(a.get("round",0))
	a.round=k+1
	if k%3==1 and not days.placed.is_empty():
		var key:String=days.placed[(i+k)%days.placed.size()]
		var action:Array=Days.USE[key]
		var here:Array=Plan.PLACES[action[0]]
		queue(i,here[0],Vector2(here[1],here[2]),action[1],"家居",key,3.)
		return
	var place:String=DEST[i] if k%2==0 else ["沙发","圣诞树","卧室","餐桌","游戏室"][i]
	var loc:Array=Plan.PLACES[place]
	queue(i,loc[0],Vector2(loc[1],loc[2]),AUTO[i] if k%2==0 else "休息一下","日常","",5.+i)

var north_light:Variant=null
func crossing(a:Dictionary,p:Vector2,green:bool)->bool:
	if a.zone!=0:return false
	if Plan.Walk.entering_north_road(a.p,p):return not (green if north_light==null else north_light)
	return not green and p.y>24.53 and p.y<29.07 and (a.p.y<=24.53 or a.p.y>=29.07)

## 按余下路径长短排先后；等长时按编号，避免拐角互相让成死锁。
func story_path_left(a:Dictionary)->float:
	if a.path.is_empty():return INF
	var total:float=a.p.distance_to(a.path[0])
	for k in range(1,a.path.size()):
		total+=a.path[k-1].distance_to(a.path[k])
	return total

## 故事转场里，后方同向经过的实际前一只先走；对向、转角和近终点仍各自通行。
func story_follow_yield(i:int,a:Dictionary,step:Vector2)->bool:
	var mv:Vector2=step-a.p
	if mv.length_squared()<.000001:return false
	var route:Dictionary=a.tasks[0]
	if route.z==a.zone and step.distance_to(route.goal)<1.:return false
	var heading:Vector2=mv.normalized()
	var mine:float=story_path_left(a)
	for j in 5:
		if j==i:continue
		var other:Dictionary=people[j]
		if other.zone!=a.zone or other.tasks.is_empty() or other.remaining>0. or other.stair>=0.:continue
		if not other.tasks[0].has("tale_route") or other.path.is_empty():continue
		var lead:Vector2=other.path[0]-other.p
		if lead.length_squared()<.000001 or heading.dot(lead.normalized())<=.5:continue
		var delta:Vector2=other.p-a.p
		if delta.dot(heading)<=.0001:continue
		var theirs:float=story_path_left(other)
		if theirs>mine+.001 or (absf(theirs-mine)<=.001 and j>i):continue
		if step.distance_to(other.p)<1.04 and step.distance_to(other.p)<a.p.distance_to(other.p):return true
	return false

func move(a:Dictionary,p:Vector2)->void:
	var change:Vector2=p-a.p
	if change.length()>.0001:
		a.face=atan2(change.x,change.y)
		a.stride+=change.length()
		a.moving=true
		a.p=p

func advance(i:int,dt:float,green:bool)->void:
	var a:Dictionary=people[i]
	a.moving=false
	a.waiting=false
	if a.stair>=0.:
		a.stair=arcade_step(a.stair,dt*3.35) if a.zone==4 or a.zone==5 else a.stair+dt*1.35
		a.moving=true
		a.stride+=dt*3.
		if a.stair>=3.:
			a.stair=-1.
			if a.zone==4 or a.zone==5:
				a.zone=5 if a.zone==4 else 4
				a.p=Plan.door(5,a.zone)
			else:
				a.zone=1 if a.zone==2 else 2
				a.p=Plan.DOORS[2][a.zone%2]
		else:
			var j:=floori(a.stair)
			if a.zone==4 or a.zone==5:
				var arcade_faces:Array=[PI,PI/2,0.] if a.zone==4 else [PI,-PI/2,0.]
				a.face=arcade_faces[j]
			else:
				a.face=[0.,PI/2,PI][j] if a.zone==1 else [0.,-PI/2,PI][j]
		return
	if a.busy in ["等伙伴上床",Days.Visits.WAIT]:return
	if a.remaining>0:
		a.remaining-=dt
		# 只留住故事叫来的这次合浴或大通铺。自由活动、离开故事和日常任务照常计时。
		if not a.tasks.is_empty() and not days.tale.away and a.tasks[0].get("tale_pose","")==days.tale.key and days.tale.key in ["spring","quilt"]:
			a.remaining=maxf(a.remaining,4.18 if days.tale.key=="spring" else 1.08)
		if a.remaining<=0:complete(i)
		return
	if a.tasks.is_empty():
		if not meeting and story<=0:schedule(i)
		return
	if a.path.is_empty():plan_next(i)
	if a.path.is_empty():return
	var step:Vector2=a.p.move_toward(a.path[0],dt*3.35*Swim.speed(a))
	# 街角的旧存档路点和跟随时留下的折线也要按实际帧位移避障。
	# 先沿墙滑出这一步，再从落脚点规划，避免反复撞向旧目标。
	var reroute:bool=a.zone==0 and not nav.clear(0,a.p,step)
	if reroute:
		step=nav.step(0,a.p,step-a.p)
		if step==a.p:
			a.path=PackedVector2Array()
			return
	if crossing(a,step,green):
		a.waiting=true
		return
	# 平台转角只容得下一只。排队者在梯口前留出一步，不让前后两只在拐角重叠。
	if a.zone in [1,2] and a.tasks[0].z!=a.zone and (a.zone==2 or a.tasks[0].z==2):
		var to_stairs:=step.distance_to(Plan.door(2,a.zone))
		if to_stairs<1.28:
			for other in people:
				if other.zone==a.zone and other.stair>=0. and other.stair+to_stairs*(1.35/3.35)<.51:
					return
	# 同行者经过相同的拐角时依序让行，接近终点再散开。故事转场改用实际路径进度，
	# 不与按编号的旧规则叠加，避免两套判断互相顶住。
	var tale:bool=a.tasks[0].has("tale_route")
	var near_arcade_stairs:=going_up_or_down(a) and step.distance_to(Plan.door(5,a.zone))<2.*ARCADE_STAIR_GAP
	if near_arcade_stairs:
		if arcade_hold(i,a,Plan.door(5,a.zone),step):return
	elif not tale:
		for j in team(i):
			if j==i:break
			var front:Dictionary=people[j]
			if front.zone!=a.zone or front.tasks.is_empty() or front.remaining>0 or front.stair>=0.:continue
			if a.tasks[0].z==a.zone and step.distance_to(a.tasks[0].goal)<1.:continue
			if step.distance_to(front.p)<1.04 and step.distance_to(front.p)<a.p.distance_to(front.p) and not front.path.is_empty():
				if (front.path[0]-front.p).dot(step-a.p)>=0:return
	# 故事转场按实际前后和行进方向排队，不按队员编号决定谁让路。
	elif story_follow_yield(i,a,step):return
	move(a,step)
	if reroute:
		a.path=PackedVector2Array()
		return
	if a.p.distance_to(a.path[0])>.001:return
	a.path.remove_at(0)
	if a.path.size():return
	if a.zone!=a.tasks[0].z:
		next_room(i)
		return
	if a.tasks[0].kind=="泡澡":
		var spots:=[0,1] if a.zone==2 else [0,1,2,3,4]
		for other in people:
			if other.zone==a.zone and other.busy.begins_with("泡澡") and other.tasks.size():
				spots.erase(other.tasks[0].get("seat",0))
		a.bath_wait=spots.is_empty()
		if a.bath_wait:return
		var aim:int=a.tasks[0].get("seat",0)
		a.tasks[0].seat=aim if aim in spots else spots.front()
		a.moving=false
	var task:Dictionary=a.tasks[0]
	if task.kind=="洗碗":
		task.wash_count=dirty_dishes
		if dirty_dishes<=0:
			complete(i)
			return
	if task.kind=="烹饪" and task.item=="胡萝卜浓汤":
		for other in people:
			if other.busy=="烹饪 · 胡萝卜浓汤":return
	if task.kind==Days.Visits.JOB:
		a.busy=Days.Visits.WAIT
		a.moving=false
		return
	if task.kind=="睡觉":
		a.busy="等伙伴上床"
		a.face=PI
		a.moving=false
		return
	a.remaining=task.duration
	a.busy=task.label
	if a.remaining==0.:complete(i)
func follow(dt:float,move_dir:Vector2,green:bool)->Array:
	# 返回本帧已由跟随直接接管的成员，避免随后再 advance 造成同帧二次位移。
	var followed:Array=[]
	var a:=actor()
	if not manual:
		lead(selected)
		cancel()
		manual=true
		history=[a.p]
	var before:Vector2=a.p
	var step:=nav.step(a.zone,a.p,move_dir*dt*Swim.speed(a))
	a.moving=false
	a.waiting=crossing(a,step,green)
	if not a.waiting:move(a,step)
	if a.p.distance_to(history[0])>.14:history.push_front(a.p)
	if history.size()>42:history.pop_back()
	var group:=team(selected)
	for index in range(1,group.size()):
		var id:int=group[index]
		var f:Dictionary=people[id]
		var lookback:=index*7
		var slack:=1.5
		if a.zone==0 or a.zone>=Plan.Shops.FIRST:
			# 不同帧率、步速下按路径长度排队，转角不会把队尾甩在门口。
			slack=1.1
			lookback=0
			var distance:=0.
			while lookback+1<history.size() and distance<index*1.03:
				distance+=history[lookback].distance_to(history[lookback+1])
				lookback+=1
			if distance<index*1.03:lookback=history.size()+1
		var goal:Vector2=history[mini(lookback,history.size()-1)]
		var yield_space:bool=a.zone==0 or Plan.Shops.walkable_room(a.zone)
		var wait_close:bool=history.size()<lookback and a.p.distance_to(f.p)<slack*index and a.zone==f.zone
		if wait_close:
			if not yield_space or not f.tasks.is_empty():continue
			goal=f.p
		if f.zone==a.zone and (goal==f.p or nav.clear(a.zone,f.p,goal)):
			clear(id)
			followed.append(id)
			var limit:=dt*(move_dir.length()+.54)*Swim.speed(f)
			var pos:Vector2=Spacing.step(self,group,id,goal,a.p-before,limit) if yield_space else f.p.move_toward(goal,limit)
			f.waiting=crossing(f,pos,green)
			if not f.waiting:move(f,pos)
		elif f.tasks.is_empty():queue(id,a.zone,goal,"跟上队伍")
	return followed

## 窄货架拐角常有一只仍在追上一个路点。松开方向时再校准一次，
## 各自步行到空位，避免队尾永远留在过道另一端。保留非跟随任务。
func settle_aisle()->void:
	var a:=actor()
	var tent_room:bool=a.zone==1 and days.games.tent.built()
	if not tent_room and a.zone!=0 and not Plan.Shops.walkable_room(a.zone):return
	var group:=team(selected)
	var behind:=[]
	for i in group:
		var f:Dictionary=people[i]
		if i==selected or f.zone!=a.zone or f.stair>=0. or f.busy!="":continue
		if not f.tasks.is_empty() and (f.tasks.size()!=1 or f.tasks[0].label!="跟上队伍"):continue
		var tail:Vector2=f.p if f.tasks.is_empty() else f.tasks[0].goal
		# 帘两侧直线虽近，停步后仍需沿可走路径绕回。其余住宅跟随不变。
		if tent_room:
			if nav.tent_between(a.p,tail):behind.append(i)
		elif tail.distance_to(a.p)>4.68:behind.append(i)
	if behind.is_empty():return
	var occupied:=[a.p]
	for i in group:
		if i in behind or i==selected:continue
		var f:Dictionary=people[i]
		if f.zone==a.zone:occupied.append(f.p if f.tasks.is_empty() else f.tasks[0].goal)
	for i in behind:
		var goal:Vector2=a.p
		var best:=-INF
		for rank in range(1,5):
			var p:=position_for(a.zone,a.p,rank)
			var gap:=INF
			for other in occupied:gap=minf(gap,p.distance_to(other))
			var score:float=minf(1.11,gap)-people[i].p.distance_to(p)*.018
			if score>best:
				best=score
				goal=p
		if goal==a.p:continue
		occupied.append(goal)
		clear(i)
		queue(i,a.zone,goal,"跟上队伍")

func update(dt:float,direction:Vector2,green:bool)->void:
	if pace<=0:return
	dt=minf(.12,dt*pace)
	time+=dt
	# 故事里等玩家看纸条、逛店会用掉真实时间，日历由场景转换推进。
	if not days.tale.active() or days.tale.away:
		var wake:=-1.
		if people[0].busy=="睡觉" and people[0].remaining<=dt and direction.length()<=.001:
			wake=Overnight.wake_minutes(self,dt)
		minutes=wake if wake>=0. else minutes+dt
	if minutes>=1440.:
		var old:=Time.get_unix_time_from_datetime_dict({"year":year,"month":month,"day":date})
		var tomorrow:=Time.get_date_dict_from_unix_time(old+86400)
		year=tomorrow.year
		month=tomorrow.month
		date=tomorrow.day
		minutes-=1440.
		dirt=true
		if month==12 and date==25 and not story_seen and not days.daily_home():
			note("圣诞快乐！在时光里可以重温平安夜")
			story_seen=true
	if story>0.:
		var previous_story:=story
		story=maxf(0.,story-dt)
		if story==0. and not days.night.ending and not days.daily_home() and not days.tale.active() and people.all(func(a):return a.zone==1 and a.tasks.is_empty()):
			days.night.ending=true
			story=16.
			midnight_settled=false
		if days.night.ending and not midnight_settled and ((previous_story>3.5 and story<=3.5) or (previous_story>0. and story<=0.)):
			_settle_eve_midnight()
		if story==0.:days.night.ending=false
	# follow() 会接管并取消整队任务，集合期间只接受明确的暂离。
	var motion:bool=not meeting and story<=0. and direction.length()>.001 and actor().stair<0.
	var followed:Array=[]
	if motion:
		days.games.tent.stop()
		followed=follow(dt,direction,green)
	else:
		if manual:
			settle_aisle()
			if actor().zone==0 or Plan.Shops.walkable_room(actor().zone):Spacing.settle(self)
		manual=false
	for i in 5:
		if (not motion or i!=selected) and i not in followed:advance(i,dt,green)
	settle_beds()
	days.night.tick(self,dt)
	days.duet.update(self,dt)
	days.habits.update(self,dt)
	days.bonds.update(self,dt)
	days.furniture.update(self,dt)
	days.market.update(self,dt)
	days.kitchen.update(self,dt)
	swim.update(self,dt)
	days.river.update(self,dt)
	days.games.update(self,dt)
	days.calendar.update(self,dt)
	days.tea.update(self,dt)

func _settle_eve_midnight()->void:
	if midnight_settled or days.daily_home():return
	midnight_settled=true
	if days.eve.remember("midnight","hug" if days.night.closer else "cheek"):
		days.wave+=1

func remember_line(title:String,who:String,words:String,new_round:=false)->void:
	if words.is_empty() or who.is_empty():return
	if not new_round and not story_log.is_empty():
		var last:Array=story_log.back()
		if last[0]==title and last[1]==who and last[2]==words:return
	if story_log.size()>=LOG_LIMIT:story_log.pop_front()
	story_log.append([title,who,words])

# 旧回顾两场都叫「再来一碗」。只为存下的原句辨认场名，找不到的仍按原样显示。
static func _old_title(words:String)->String:
	const Book=preload("res://snow_street/tale_script.gd")
	for key in LOG_TITLES:
		for row in Book.Pages[key].lines:
			if row[1]==words:return LOG_TITLES[key]
	for stamp in Book.CUES:
		if Book.CUES[stamp][2]==words:return LOG_TITLES.get(stamp.get_slice(":",0),"再来一碗")
	return "再来一碗"

func _restore_log(data:Variant)->void:
	story_log.clear()
	if not data is Array:return
	for i in range(maxi(0,data.size()-LOG_LIMIT),data.size()):
		var row:Variant=data[i]
		if not row is Array or row.size()!=3:continue
		if not row[0] is String or not row[1] is String or not row[2] is String:continue
		if row[0].length()>64 or row[2].length()>512 or (row[1] not in HEROES and row[1] not in ["大家","旁白"]):continue
		var title:String=_old_title(row[2]) if row[0]=="再来一碗" else row[0]
		# 已落盘的顺序包含不同轮次中相同的开场白，读回时不二次合并。
		remember_line(title,row[1],row[2],true)

# 两种存档共用同一份生活进度，不带玩家 ID、分享选项和本机音量。
func snapshot()->ConfigFile:
	var cfg:=ConfigFile.new()
	cfg.set_value("life","version",2)
	cfg.set_value("life","shop_plan",2)
	cfg.set_value("life","month",month)
	cfg.set_value("life","year",year)
	cfg.set_value("life","days",days.save())
	if not story_log.is_empty():cfg.set_value("life","story_log",story_log.duplicate(true))
	for k in ["teams","saved_teams","selected","people","minutes","date","time","done","book","tree_on","dirt","dirty_dishes","story_seen","greetings","meeting","story"]:
		cfg.set_value("life",k,Autonomous.saved_people(people,time) if k=="people" else get(k))
	cfg.set_value("life","bag",bag.dump(true))
	cfg.set_value("life","arcade",arcade.duplicate(true))
	return cfg

func save_at(path:String,stamp:int=0,arriving:=false,expect:Variant=null,wait_ms:=350,prepare:Callable=Callable())->bool:
	# 没有文件名时不能先拼接 ".part"，否则会在工作目录留下临时存档。
	if path.get_file().strip_edges().is_empty():
		last_save_result=SaveStore.Result.INVALID_PATH
		return false
	var cfg:=snapshot()
	if stamp>0:cfg.set_value("life","saved_ms",stamp)
	if arriving:cfg.set_value("life","arriving",true)
	last_save_result=_save_store.write_config(path,cfg,expect,wait_ms,Callable(),"",prepare)
	return last_save_result==SaveStore.Result.OK

func valid_groups(groups:Variant)->bool:
	if not groups is Array:return false
	var seen:=[]
	for group in groups:
		if not group is Array or group.is_empty():return false
		for id in group:
			if not id is int or id<0 or id>=5 or id in seen:return false
			seen.append(id)
	return seen.size()==5

## 读档前把在途旧委托迁移到新地点。轮次 token 仍有效时以新任务表为准，旧名只作兜底。
func migrate(list:Array,jobs:Days)->void:
	for a in list:
		if not a is Dictionary:continue
		if a.get("zone")==0 and a.get("p") is Vector2:
			a.p=nav.street.restore_point(a.p)
		elif a.get("zone")==2 and a.get("p") is Vector2:
			a.p=Plan.before_mirror(a.p)
		elif a.get("zone")==3 and a.get("p") is Vector2:
			a.p=Plan.before_bench(a.p)
		var tasks:Variant=a.get("tasks",[])
		if not tasks is Array:continue
		for task in tasks:
			if not task is Dictionary:continue
			if task.get("z")==0 and task.get("goal") is Vector2:
				task.goal=nav.street.restore_point(task.goal)
			elif task.get("z") is int and task.z==2 and task.get("goal") is Vector2:
				task.goal=Plan.before_mirror(task.goal)
			elif task.get("z") is int and task.z==3 and task.get("goal") is Vector2:
				task.goal=Plan.before_bench(task.goal)
			if task.get("kind","")=="街坊委托":
				var token:Variant=task.get("item","")
				var old:Variant=task.get("label","")
				var place:=""
				var label:=""
				var job:Dictionary={}
				if token is String:job=jobs.offer(token)
				if not job.is_empty():
					place=job.place
					label=job.label
				elif old is String and OLD_JOBS.has(old):
					place=OLD_JOBS[old][0]
					label=OLD_JOBS[old][1]
				if place=="" or not Plan.PLACES.has(place):continue
				var loc:Array=Plan.PLACES[place]
				var dest:=Vector2(loc[1],loc[2])
				# 分信改到室内后，不能留在原址倒计时。把剩下的工作放回队首，到台前再继续。
				var left:Variant=a.get("remaining")
				if is_same(task,tasks[0]) and left is float and left>0. and old is String and OLD_JOBS.has(old):
					if a.get("zone")!=loc[0] or (a.get("p") is Vector2 and a.p.distance_to(dest)>.25):
						task["duration"]=left
						a["remaining"]=0.
						a["busy"]=""
					else:
						a["busy"]=label
				task["z"]=loc[0]
				task["goal"]=dest
				task["label"]=label
				continue
			var here:Variant=task.get("label","")
			if here is String and here.begins_with("同行 · "):
				var target:String=here.trim_prefix("同行 · ")
				# 保留同行时指定的编队偏移。
				if OLD_PLACES.has(target):task["label"]="同行 · "+OLD_PLACES[target]
			elif here is String and OLD_PLACES.has(here):
				var name:String=OLD_PLACES[here]
				var spot:Array=Plan.PLACES[name]
				task["z"]=spot[0]
				task["goal"]=Vector2(spot[1],spot[2])
				task["label"]=name

# 只在整档边界合账。新档两处版本和余额必须相符，防止残损的标记导致重复入账。
# v1 通常只有背包，早期 v2 也可能还没有衣橱。
func _restore_bag(data:Dictionary,coming:Days)->bool:
	var amount:Variant=data.get("money")
	if not amount is int or amount<0 or not data.get("version") is int:return false
	var wallet:=coming.purse
	var shared:=wallet.uses_shared_balance()
	if (data.version==Pantry.SHARED_VERSION)!=shared:return false
	if shared:
		if amount!=wallet.coins:return false
	else:
		if not Days.Purse.can_credit(amount,wallet.coins):return false
		data=data.duplicate()
		data.money=int(amount)+wallet.coins
	return bag.restore(data,wallet)

func read_at(path:String)->bool:
	var cfg:=ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path)!=OK:return false
	return read_config(cfg)

## 本地读档和外部进度预览共用迁移及状态校验。调用者提供独立解析得到的配置。
func read_config(cfg:ConfigFile)->bool:
	var version:Variant=cfg.get_value("life","version",0)
	if not version is int or version not in [1,2]:return false
	var coming:=Days.new()
	var has_days:=cfg.has_section_key("life","days")
	if version==2 or has_days:
		var section:Variant=cfg.get_value("life","days",{})
		if not section is Dictionary or section.is_empty() or not coming.restore(section):return false
	var m:Variant=cfg.get_value("life","month",12)
	var y:Variant=cfg.get_value("life","year",2026)
	if not m is int or m not in range(1,13) or not y is int or y<2026 or y>9999:return false
	var v:={}
	for k in ["teams","saved_teams","selected","people","minutes","date","time","done","book","tree_on","dirt","dirty_dishes","story_seen","greetings","meeting","story","bag"]:
		if not cfg.has_section_key("life",k):return false
		v[k]=cfg.get_value("life",k)
		if k!="bag" and typeof(v[k])!=typeof(get(k)):return false
	var new_arcade:Dictionary={}
	if cfg.has_section_key("life","arcade"):
		var arc:Variant=cfg.get_value("life","arcade",{})
		if not arc is Dictionary:return false
		new_arcade=arc
	if not valid_groups(v.teams) or not (v.saved_teams.is_empty() or valid_groups(v.saved_teams)):return false
	if v.selected not in range(5) or v.people.size()!=5 or not v.bag is Dictionary:return false
	if v.date<1 or v.date>31:return false
	if v.minutes<0 or v.minutes>=1440 or not is_finite(v.minutes) or not is_finite(v.time):return false
	if not is_finite(v.story) or v.story<0. or (coming.night.ending and v.story<=0.):return false
	var furniture:Variant=cfg.get_value("life","shop_plan",0)
	if not furniture is int or furniture not in [0,1,2]:return false
	for a in v.people:
		if not a is Dictionary:return false
		for k in people[0]:
			if k!="round" and (not a.has(k) or typeof(a[k])!=typeof(people[0][k])):return false
		if not a.p.is_finite() or not is_finite(a.stair) or not is_finite(a.remaining):return false
	if furniture==0 and not preload("res://snow_street/shop_restore.gd").apply(self,v.people):return false
	if furniture==1 and not preload("res://snow_street/shop_restore.gd").white_whale(self,v.people):return false
	migrate(v.people,coming)
	# 旧档的泡澡任务没有位置编号。仅给已入水的伙伴补号，在途任务到达再分。
	var tent_layout:=coming.games.tent.block()
	var occupied:={2:[],3:[]}
	var person_index:=-1
	for a in v.people:
		person_index+=1
		if not nav.allows(a.zone,a.p,tent_layout) or not coming.has_look(a.look,person_index) or a.stair>3:return false
		if a.tasks.is_empty() and (a.stair>=0 or a.remaining>0):return false
		for task in a.tasks:
			if not task is Dictionary or not task.has_all(["z","goal","kind","item","label","duration"]):return false
			if not task.z is int or not task.goal is Vector2 or not nav.allows(task.z,task.goal,tent_layout):return false
			if not task.item is String or not task.label is String or not task.kind is String or not task.duration is float or not is_finite(task.duration):return false
			if task.kind=="送礼" and (task.item not in ["0","1","2","3","4"] or int(task.item)==person_index):return false
			if task.has("gift") and (task.kind!="送礼" or not task.gift is String or task.gift.is_empty()):return false
			if task.has("wash_count") and (task.kind!="洗碗" or not task.wash_count is int or task.wash_count<=0):return false
			if task.has("met"):
				if task.kind!="击掌" or not task.met is int or task.met not in range(5) or task.met==person_index:return false
				var pair:PackedStringArray=task.item.split(":")
				if pair.size()!=3 or not pair[2].is_valid_float():return false
				if [pair[0],pair[1]] not in [[str(task.met),str(person_index)],[str(person_index),str(task.met)]]:return false
			if task.has("seat") and (task.kind!="泡澡" or not task.seat is int or task.seat<0 or task.seat>=(2 if task.z==2 else 5)):return false
		if a.busy.begins_with("泡澡"):
			if a.zone not in occupied or a.tasks.is_empty() or a.tasks[0].kind!="泡澡":return false
			var used:Array=occupied[a.zone]
			var seat:int=a.tasks[0].get("seat",0)
			while seat in used:seat+=1
			if seat>=(2 if a.zone==2 else 5):return false
			a.tasks[0].seat=seat
			used.append(seat)
		a.path=PackedVector2Array()
	for i in 5:
		var invites:Array=v.people[i].tasks.filter(func(task):return task.kind==Days.Visits.JOB)
		var attending:bool=coming.night.active>=0 and i in coming.night.pair()
		if invites.size()!=(1 if attending else 0):return false
		if attending:
			if v.people[i].tasks[0].kind!=Days.Visits.JOB or invites[0].item!=str(coming.night.active):return false
			if coming.night.playing() and v.people[i].busy!=Days.Visits.WAIT:return false
		if v.people[i].busy==Days.Visits.WAIT and not attending:return false
	if coming.games.tent.built_on>y*10000+m*100+v.date or not coming.games.tent.intact(v.people,v.selected):return false
	if not _restore_bag(v.bag,coming):return false
	nav.set_tent(tent_layout)
	days=coming
	_restore_log(cfg.get_value("life","story_log",[]))
	swim=Swim.new()
	month=m
	year=y
	v.erase("bag")
	for k in v:set(k,v[k])
	# 603 日常待客可能误入零点。只结束这段自动演出，已得到的回礼、对白和收藏不动。
	if days.daily_home() and days.night.ending:
		story=0.
		days.night.ending=false
		days.night.closer=false
	arcade=new_arcade
	restore_arrival=is_same(cfg.get_value("life","arriving",false),true)
	manual=false
	history.clear()
	midnight_settled=days.night.ending and story<=3.5 and days.eve.seen("midnight","hug" if days.night.closer else "cheek")
	return true
