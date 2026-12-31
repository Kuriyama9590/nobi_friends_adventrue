extends RefCounted
## 邀约只占两位伙伴各一个待办。先到的会等，玩家可以随时改行程。
const Diary=preload("res://snow_street/family_diary.gd")
const CARDS=[
	[0,1,"听雪亭","小银铃","我们一人拉一下，看谁的回声长！","你拉太快啦，把我的那声都盖过去了。","一起拉铃"],
	[1,0,"雪灯桥","桥上的星","走我后面，这边风小一点。","你步子迈小一点嘛，我都要跳着追啦！","并肩走"],
	[2,3,"静雪花园","梅花信","别晃啦，梅花枝上的雪都要震掉了。","我真没动！是尾巴自己拍了一下柱子。","扮个鬼脸"],
	[3,4,"灯笼广场","橘子灯","灯一亮就跳，看谁先摸到流苏！","等一下，明明是我的叶子先碰到的！","一起跳"],
	[4,2,"圣诞树","树尖糖","把最小那颗星留给我，我够不着树尖！","给你。嗯？你怎么往我耳朵上别呀？","送出星星"],
	[0,2,"沙发","半块饼干","让我靠一下嘛，外面吹得耳朵冰冰的。","嗯，靠过来吧。饼干分我半块哦。","靠近些"],
	[1,4,"观景窗","小小车灯","猜猜看，下一辆车是什么颜色？","我选白色！下雪了，每辆都算。","指给它看"],
	[2,0,"游戏室","纸火车","下一站，今天最想去的地方。","那我坐到厨房。你要吃什么？","挥手发车"],
	[3,1,"合影亭","歪歪照片","这次你负责扮鬼脸，我保证不笑。","那你先把嘴角放下来。","一起扮鬼脸"],
	[4,3,"后院","第一朵雪","你蹲低一点，我要量量雪有多厚。","哎？尾巴好冰！怎么拿我尾巴量雪呀！","比个高度"]
]
const COLORS=["ee6569","709ee6","f0b646","b68ae2","7fbe85"]
const WAIT="等伙伴赴约"
const JOB="冬日邀约"
const LENGTH=7.5
var cursor:=0
var active:=-1
var elapsed:=-1.
var answer:=false
var counts:=[0,0,0,0,0,0,0,0,0,0]
var slots:=[-1,-1,-1,-1,-1]
var settings:={"globe":0,"tea":0,"lamps":0}
var mute_until:=0.
var last:=-1
var show_card:=true
var ending:=false
var closer:=false

func collected()->int:return counts.size()-counts.count(0)
func card()->Array:return CARDS[active if active>=0 else cursor]
func pair()->Array:return card().slice(0,2)
func playing()->bool:return active>=0 and elapsed>=0.

func next_offer(sim)->void:
	if active>=0:return
	cursor=(cursor+1)%CARDS.size()
	mute_until=sim.time+4.
	sim.days.wave+=1

func join(sim)->bool:
	if active>=0 or sim.meeting or sim.story>0.:return false
	var actors:=pair()
	for id in actors:
		if not sim.people[id].tasks.is_empty() or sim.people[id].stair>=0.:
			sim.say(sim.HEROES[id]+" 还在忙，忙完再约吧")
			return false
	var loc:Array=sim.Plan.PLACES[card()[2]]
	var goal:=Vector2(loc[1],loc[2])
	var other:Vector2=sim.position_for(loc[0],goal,1)
	if cursor==5:
		goal=Vector2(3.28,4.3)
		other=Vector2(3.28,5.54)
	if other.distance_to(goal)<.85 or not sim.nav.allows(loc[0],goal):
		sim.say("这里站不下，换个地点吧")
		return false
	active=cursor
	elapsed=-1.
	answer=false
	sim.manual=false
	sim.history.clear()
	for j in 2:
		sim.queue(actors[j],loc[0],goal if j==0 else other,"赴约 · "+card()[2],JOB,str(active),LENGTH)
	sim.days.wave+=1
	return true

func camera_side(sim)->Vector3:
	if active in [0,2,8,9]:return Vector3.FORWARD
	if active==5:return Vector3.RIGHT
	var side:Vector3=sim.at(card()[0])-sim.at(card()[1])
	return Vector3(-side.z,0.,side.x).normalized()*(1. if side.x>=0 else -1.)

func cancel(sim)->void:
	if active<0:return
	for id in pair():
		var a:Dictionary=sim.people[id]
		for j in range(a.tasks.size()-1,-1,-1):
			if a.tasks[j].kind!=JOB:continue
			if j==0:
				a.busy=""
				a.remaining=0.
				a.stair=-1.
				a.moving=false
				a.path=PackedVector2Array()
				a.waiting=false
			a.tasks.remove_at(j)
	active=-1
	elapsed=-1.
	answer=false
	mute_until=sim.time+18.
	sim.days.wave+=1

func respond(sim)->void:
	if not playing() or answer:return
	answer=true
	if active==0:sim.done.bell=sim.time
	sim.days.wave+=1

func tick(sim,dt:float)->void:
	if active<0:return
	var actors:=pair()
	for id in actors:
		var a:Dictionary=sim.people[id]
		if a.tasks.is_empty() or a.tasks[0].kind!=JOB or a.tasks[0].item!=str(active):
			cancel(sim)
			return
	for id in actors:
		if sim.people[id].busy!=WAIT:return
	if elapsed<0.:
		elapsed=0.
		sim.days.wave+=1
	elapsed+=dt
	if elapsed<LENGTH:return
	last=active
	counts[last]+=1
	var free:=slots.find(-1)
	if free>=0 and not slots.has(last) and counts[last]==1:slots[free]=last
	var label:String=card()[3]
	sim.days.diary.record(sim,"冬日邀约",actors,memory_line(last))
	cursor=(last+1)%CARDS.size()
	if collected()<CARDS.size():
		while counts[cursor]>0:cursor=(cursor+1)%CARDS.size()
	cancel(sim)
	sim.note(("收到了「"+label+"」 · 手帐里可以摆出来" if counts[last]==1 else "又见面了 · "+label+"  ×"+str(counts[last])))

static func memory_line(id:int)->String:
	return "在"+CARDS[id][2]+"一起度过了「"+CARDS[id][3]+"」这段时光。"

static func memory_on(leaf:Dictionary,id:int)->Dictionary:
	var detail:=memory_line(id)
	var actors:Array=CARDS[id].slice(0,2)
	for line:Dictionary in leaf.get("lines",[]):
		if line.kind=="冬日邀约" and line.who==actors and line.detail==detail:return line
	return {}

# 赴约次数与留下日记的天数不同。一次没有写进日记时，不从相邻照片猜日期。
func dates_for(sim,id:int)->Array[int]:
	var dates:Array[int]=[]
	if id not in range(CARDS.size()) or counts[id]<=0:return dates
	var diary:Diary=sim.days.diary
	var today:=Diary.day(sim)
	for date:int in diary.dates():
		if date>today:continue
		if not memory_on(diary.pages[date],id).is_empty():
			dates.append(date)
			if dates.size()>=counts[id]:break
	return dates

func arrange(id:int,spot:int)->void:
	if id not in range(CARDS.size()) or counts[id]<=0 or spot not in range(-1,5):return
	var old:=slots.find(id)
	if old>=0:slots[old]=slots[spot] if spot>=0 else -1
	if spot>=0:slots[spot]=id

# 仅查询展示时窗。其他条件仍由 suggest 在当前帧核对。
func in_offer_window(at:float)->bool:
	var start:=maxf(8.,mute_until)
	return at>=start and fmod(at-start,55.)<11.

func suggest(sim)->bool:
	if not show_card or not sim.days.wishes or active>=0 or sim.meeting or sim.story>0. or not in_offer_window(sim.time):return false
	if not sim.actor().tasks.is_empty() or sim.actor().moving:return false
	for id in pair():
		if not sim.people[id].tasks.is_empty():return false
	return true

func prepare(sim,phone:=false)->bool:
	if sim.meeting or sim.story>0. or active>=0 or sim.people.any(func(a):return a.tasks.size()>0 or a.stair>=0.):
		sim.say("等大家都有空再分工，原来的行程会保留")
		return false
	for item in sim.Pantry.RECIPES["胡萝卜浓汤"]:
		var amount:=0
		for box in [4,5,6]:amount+=int(sim.bag.items(box).get(item,0))
		if amount<sim.Pantry.RECIPES["胡萝卜浓汤"][item]:
			sim.say("Yesbi 还缺"+item+"，请先补给冰箱或公共包")
			return false
	sim.manual=false
	sim.history.clear()
	for i in 4:
		var loc:Array=sim.Plan.PLACES["圣诞树" if i<2 else "餐桌"]
		sim.queue(i,1,sim.position_for(loc[0],Vector2(loc[1],loc[2]),i%2),["挂上星星","扶住树枝","摆好五只碗","排好小勺子"][i],"备餐","",4.+i*.25)
	sim.queue(4,1,Vector2(14.21,3.12),"烹饪 · 胡萝卜浓汤","烹饪","胡萝卜浓汤",5.)
	sim.say("分头准备吧！点头像看看大家，汤好了就翻开手帐。" if phone else "分头准备吧！按 1–5 看看大家，汤好了按 J")
	return true

func save()->Dictionary:
	return {"cursor":cursor,"active":active,"elapsed":elapsed,"answer":answer,"counts":counts.duplicate(),
		"slots":slots.duplicate(),"settings":settings.duplicate(),"last":last,"show_card":show_card,
		"ending":ending,"closer":closer}

func restore(d:Variant)->bool:
	if not d is Dictionary:return false
	var base:=save()
	for key in base:
		if not d.has(key) or typeof(d[key])!=typeof(base[key]):return false
	if d.cursor not in range(10) or d.active not in range(-1,10) or d.last not in range(-1,10):return false
	if not is_finite(d.elapsed) or d.elapsed< -1. or d.elapsed>=LENGTH:return false
	if d.active<0 and d.elapsed!= -1.:return false
	if d.elapsed<0. and (d.elapsed!= -1. or d.answer):return false
	if d.counts.size()!=CARDS.size() or d.slots.size()!=5 or d.settings.size()!=settings.size():return false
	for n in d.counts:
		if not n is int or n<0:return false
	for n in d.slots:
		if not n is int or n not in range(-1,10):return false
		if n>=0 and (d.counts[n]==0 or d.slots.count(n)>1):return false
	for key in settings:
		if not d.settings.get(key) is int or d.settings[key] not in range(3):return false
	for key in base:set(key,d[key])
	return true
