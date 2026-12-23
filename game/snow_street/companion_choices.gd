extends RefCounted
## 只在停下来的时刻选一件小事。随身物品只读，连背包的错误提示都不修改。
const ITEMS:={
	"草莓夹心蛋糕":"cake", "热可可":"cocoa", "木质小火车":"train",
	"雪灯明信片":"card", "明信片套装":"card", "胡萝卜":"carrot",
	"椿花束":"flowers", "花束":"flowers", "胶卷":"portrait",
	"鹿角奶茶":"milk", "珍珠奶茶":"milk", "草莓奶昔":"berry", "栗子糕":"chestnut"
}
const LENGTH:={
	"sneak":8.85, "cake":7.1, "cocoa":5.84, "train":5.3, "card":5.7,
	"portrait":5.82, "carrot":5.16, "flowers":5.3, "milk":5.85, "berry":5.85, "chestnut":6.6,
	"snow":5.22, "shadow":5.11, "wink":4.95, "yawn":5.93, "breath":5.18,
	"waltz":5.5, "read":6.52, "lean":5.54, "look":4.57, "stretch":4.12, "signal":5.25
}

static func free_to_play(a:Dictionary)->bool:
	return not a.moving and not a.waiting and a.stair<0. and a.busy=="" and a.tasks.is_empty() and a.path.is_empty()

static func near(sim,from:int,to:int,limit:=2.85)->bool:
	var l:Dictionary=sim.people[from]
	var r:Dictionary=sim.people[to]
	return l.zone==r.zone and l.p.distance_to(r.p)<=limit and (from==to or sim.nav.clear(l.zone,l.p,r.p))

static func nearby(sim)->Array:
	var friends:=[]
	for i in sim.team(sim.selected):
		if free_to_play(sim.people[i]) and near(sim,sim.selected,i):friends.append(i)
	return friends

static func best_friend(sim,ids:Array,first:int,prefer:int=-1)->int:
	var found:=-1
	var dist:=INF
	for i in ids:
		if first==i or not near(sim,first,i,2.48):continue
		if prefer==i:return i
		var gap:float=sim.people[first].p.distance_to(sim.people[i].p)
		if gap<dist:
			found=i
			dist=gap
	return found

static func add(out:Array,kind:String,first:int,second:int,ids:Array,weight:float,item:="",owner:=-1)->void:
	if not first in ids:return
	out.append({"kind":kind,"lead":first,"friend":second,"ids":ids.duplicate(),"weight":weight,
		"item":item,"owner":owner,"length":LENGTH[kind]})

static func list(game,run_left:float)->Array:
	var sim=game.sim
	var ids:=nearby(sim)
	var me:int=sim.selected
	var out:=[]
	if me not in ids:return out
	var other:=best_friend(sim,ids,me)
	var zone:int=sim.actor().zone
	var night:bool=sim.minutes>=21.*60. or sim.minutes<6.*60.
	if run_left>0.:add(out,"breath",me,other,ids,8.)
	if night:add(out,"yawn",me,other,ids,3.)
	if zone in [0,3] and game.flurries>.29:
		var helper:int=1 if 1 in ids and ids.size()>1 else me
		add(out,"snow",helper,best_friend(sim,ids,helper,0),ids,2.7)
	if zone in [4,5]:
		var dancer:int=3 if 3 in ids else me
		add(out,"waltz",dancer,best_friend(sim,ids,dancer),ids,4.6)
	if zone in [1,2] and 2 in ids:add(out,"read",2,best_friend(sim,ids,2),ids,3.1)
	if zone==0 and 3 in ids and (sim.actor().p.y< -40. or sim.actor().p.x>36.):
		var subject:=best_friend(sim,ids,3,2)
		if subject>=0:add(out,"portrait",3,subject,ids,3.1)
	if 0 in ids and 1 in ids and near(sim,0,1,1.87):
		add(out,"lean",0,1,ids,1.4)
	if ids.size()>1:
		for who in ids:
			var f:=best_friend(sim,ids,who,[1,0,3,2,-1][who])
			if f<0:continue
			add(out,["shadow","look","wink","shadow","signal"][who],who,f,ids,.88)
	else:
		add(out,"stretch",me,-1,ids,1.6)
		add(out,"look",me,-1,ids,1.)
		add(out,"waltz",me,-1,ids,.64)
	# 同一件东西即使多人都有也只算一次。道具持有人必须仍在身边。
	var seen:={}
	for owner in ids:
		for item in ITEMS:
			var kind:String=ITEMS[item]
			if seen.has(kind) or sim.bag.quantity(owner,item)<1:continue
			seen[kind]=true
			var star:int={"cake":1,"chestnut":1,"cocoa":1,"train":4,"card":4,"carrot":4,"flowers":2,"portrait":3}.get(kind,owner)
			if star not in ids or not near(sim,star,owner):star=owner
			var f:=best_friend(sim,ids,star,2 if kind=="portrait" else 0)
			if kind=="cake" and star==1 and f==0 and near(sim,1,0,1.98):
				add(out,"sneak",1,0,ids,6.,item,owner)
			if kind!="portrait" or (star==3 and f>=0):add(out,kind,star,f,ids,4.,item,owner)
	return out

## 拍照成功后，由 Banban 领一次现有 portrait 回应。只读背包与站位，不扣物品。
static func photo_reply(game)->Dictionary:
	var sim=game.sim
	var ids:=nearby(sim)
	if 3 not in ids:return {}
	var f:=best_friend(sim,ids,3,2)
	if f<0:return {}
	var film:bool=sim.bag.quantity(3,"胶卷")>=1
	var out:Array=[]
	add(out,"portrait",3,f,ids,4.,"胶卷" if film else "",3 if film else -1)
	return {} if out.is_empty() else out[0]

## 拍照后的挂起回应只在快照仍成立时开演：不换人、不换区、不离队、不走远或忙碌。
static func photo_valid(game,shot:Dictionary)->bool:
	var sim=game.sim
	if shot.is_empty() or int(shot.get("hero",-1))!=sim.selected:return false
	var here:int=int(shot.get("zone",-1))
	if sim.actor().zone!=here or not free_to_play(sim.actor()):return false
	if shot.item!="" and sim.bag.quantity(int(shot.owner),shot.item)<=0:return false
	var group:Array=sim.team(sim.selected)
	for raw in shot.ids:
		var i:int=int(raw)
		if i not in group or sim.people[i].zone!=here or not free_to_play(sim.people[i]):return false
		if i!=sim.selected and not near(sim,sim.selected,i):return false
	var lead:int=int(shot.lead)
	if lead not in shot.ids or (lead!=sim.selected and not near(sim,sim.selected,lead)):return false
	var friend:int=int(shot.friend)
	if friend<0 or friend not in shot.ids or not near(sim,lead,friend,2.48):return false
	return true

# 加权抽取前先排除刚才做过的事。种类少时只放宽最早的那一项。
static func choose(pool:Array,recent:Array,star:int,rng:RandomNumberGenerator)->Dictionary:
	if pool.is_empty():return {}
	var options:=pool
	for k in recent:
		var rest:=options.filter(func(x):return x.kind!=k)
		if not rest.is_empty():options=rest
	var total:=0.
	for x in options:total+=x.weight*(.48 if x.lead==star else 1.)
	var draw:=rng.randf()*total
	for x in options:
		draw-=x.weight*(.48 if x.lead==star else 1.)
		if draw<=0.:return x
	return options.back()
