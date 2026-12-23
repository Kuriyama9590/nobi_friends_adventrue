extends RefCounted
## 只在旧街坊存档首次载入时执行。旧柜台、货架与楼梯的合法边界在此冻结。
const Shops=preload("res://snow_street/shop_plan.gd")
const RETIRED:=[Shops.DINER,Shops.UPSTAIRS]
const OLD_FRONT:=[[7.05,0.,12.,2.70],[7.52,2.84,11.47,6.02]]
const OLD_DINER:=[[.91,1.29,3.79,3.82],[1.67,3.55,4.55,6.02],[4.89,0.,7.,4.55]]

static func old_point(z:int,p:Vector2)->bool:
	if not p.is_finite() or p.x<.69 or p.x>11.31 or p.y<1.67 or p.y>6.68:return false
	var left:=[[.98,2.18,3.95,4.52]]
	if z in RETIRED:left=OLD_DINER
	elif z in [6,9,16,17,23,25]:left=[[.87,2.19,3.22,4.59]]
	elif z in [7,8,10,11,18,21,28]:left=[[.98,2.18,3.95,4.52],[2.86,4.02,4.12,5.25]]
	for rect in OLD_FRONT+left:
		if p.x>=rect[0] and p.x<=rect[2] and p.y>=rect[1] and p.y<=rect[3]:return false
	return true

static func clear_current(a:Dictionary)->void:
	a.busy=""
	a.remaining=0.
	a.intent=""
	a.stair=-1.
	a.moving=false
	a.trail=false
	a.waiting=false

static func apply(sim,list:Array)->bool:
	for rank in list.size():
		var a:Variant=list[rank]
		if not a is Dictionary or not a.get("zone") is int or not a.get("p") is Vector2 or not a.get("tasks") is Array:return false
		var landing:Vector2=sim.position_for(0,Shops.street(Shops.DINER),rank) if a.zone in RETIRED else Vector2.ZERO
		if a.zone in RETIRED:
			if not old_point(a.zone,a.p):return false
			a.zone=0
			a.p=landing
			if a.get("stair",-1.)>=0.:clear_current(a)
		elif Shops.interior(a.zone) and not sim.nav.allows(a.zone,a.p):
			if not old_point(a.zone,a.p):return false
			a.p=sim.nav.point(a.zone,a.p,3.3)
		var keep:=[]
		for task in a.tasks:
			if not task is Dictionary or not task.get("z") is int or not task.get("goal") is Vector2:return false
			if not task.get("kind") is String or not task.get("label") is String or not task.get("item") is String or not task.get("duration") is float:return false
			var z:int=task.z
			var label:String=task.label.trim_prefix("同行 · ")
			var seated:bool=label=="去窗边坐下" and z>=Shops.FIRST
			if z in RETIRED:
				if not old_point(z,task.goal):return false
				# 没取到的货不结算。去店的意图改为逛摊，不能把室内购物变成旧街口代购。
				if task.kind=="购物" or label in ["上楼","下楼"] or seated:
					if is_same(task,a.tasks[0]):clear_current(a)
					continue
				task.z=0
				task.goal=sim.position_for(0,Shops.street(Shops.DINER),rank)
				if task.kind=="":task.label=Shops.cashier(Shops.DINER)
			elif Shops.interior(z):
				if not sim.nav.allows(z,task.goal) and not old_point(z,task.goal):return false
				if seated:
					if is_same(task,a.tasks[0]):clear_current(a)
					continue
				if task.kind=="购物":
					# 正在收货的计时保留在身边，排队中的订单才改到新柜台。
					task.goal=a.p if is_same(task,a.tasks[0]) and a.zone==z and a.get("remaining",0.)>0. else Shops.checkout(z)
				else:task.goal=sim.nav.point(z,task.goal,3.3)
			keep.append(task)
		a.tasks=keep
	return true

# 第一版有两个日用品柜台。只迁移当时确实能站的点，不借换家具修复损坏的存档。
static func linen_point(sim,p:Vector2)->Vector2:

	if not p.is_finite() or p.x<.69 or p.x>11.31 or p.y<1.67 or p.y>6.68:return Vector2.INF
	if p.x<=5.11 and p.y<=2.52:return Vector2.INF
	for rect in [[3.91,4.66,2.26,1.17],[9.15,4.17,3.96,1.04]]:
		if absf(p.x-rect[0])<=rect[2]*.5+.46 and absf(p.y-rect[1])<=rect[3]*.5+.46:return Vector2.INF
	return sim.nav.point(Shops.LAUNDRY,p,2.5)

static func white_whale(sim,list:Array)->bool:
	for a in list:
		if a.zone==Shops.LAUNDRY:
			a.p=linen_point(sim,a.p)
			if not a.p.is_finite():return false
		for task in a.tasks:
			if not task is Dictionary or not task.get("z") is int or not task.get("goal") is Vector2:return false
			if task.z==Shops.LAUNDRY:
				task.goal=linen_point(sim,task.goal)
				if not task.goal.is_finite():return false
	return true
