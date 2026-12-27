extends RefCounted
## 五人站位按角色存放，跟谁出门、分成几队不影响同行。只接管自己排的路。
const Shops=preload("res://snow_street/shop_plan.gd")
const Book=preload("res://snow_street/tale_script.gd")
const Front=preload("res://snow_street/front_yard.gd")
## 便利店里先到的往货架深处走。壁炉到树旁一路按到达次序落位，回餐桌时沿桌子两侧分开。
const POS:={
	"paper":[1,"客厅",[[3.35,4.65],[14.8,2.15],[6.,8.45],[9.35,8.45],[17.75,3.]]],
	"menu":[1,"餐桌",[[5.89,7.46],[9.95,6.2],[9.05,8.6],[5.12,6.1],[9.69,7.45]]],
	"scarf":[1,"玄关",[[14.78,11.45],[14.21,12.47],[13.44,12.22],[13.93,11.32],[14.97,12.76]]],
	"market":[16,"田野集",[[9.58,2.78],[10.56,2.92],[8.55,2.8],[7.5,2.9],[6.55,2.78]]],
	"milk":[24,"雪灯便利店",[[8.42,2.75],[7.42,2.72],[9.52,2.78],[10.55,2.78],[6.48,2.47]]],
	"kitchen":[1,"厨房",[[13.2,3.05],[12.56,2.03],[16.03,2.27],[17.12,3.33],[14.64,2.96]]],
	"meal":[1,"客厅",[[5.61,5.06],[4.32,4.78],[6.93,4.6],[5.4,6.09],[6.17,6.12]]],
	"frame":[1,"圣诞树",[[6.55,4.32],[9.91,4.28],[8.01,4.1],[5.35,4.28],[8.95,4.12]]],
	"hearth":[1,"壁炉",[[9.56,4.99],[9.56,6.89],[9.56,5.94],[9.56,8.79],[9.56,7.84]]],
	"night":[0,"大灯笼",[[-39.88,-40.75],[-40.96,-40.48],[-38.72,-40.58],[-37.7,-40.92],[-39.3,-41.43]]],
	"front_yard":[0,"前院",Front.LANDING],
	"spring":[3,"后院温泉",[[13.36,-6.14],[12.25,-6.01],[13.4,-4.9],[13.12,-3.65],[12.2,-4.6]]],
	"quilt":[2,"卧室",[[3.,4.98],[4.5,4.98],[6.,4.98],[7.5,4.98],[9.,4.98]]],
	"street":[0,"抱鼓熊",[[-59.75,-40.44],[-60.87,-40.34],[-58.11,-40.53],[-57.18,-40.12],[-58.78,-41.03]]],
	"answer":[5,"二楼大鼓",[[-48.69,-63.62],[-47.46,-63.59],[-50.09,-63.46],[-51.34,-65.36],[-47.02,-65.36]]],
	"walk":[0,"灯下大排档",[[-2.01,-45.59],[-3.15,-45.31],[-1.,-45.60],[.06,-45.31],[.92,-45.38]]],
}
const ALIAS:={"poster":"milk","cook":"kitchen","pot":"kitchen","bowl":"meal","star":"meal","photo":"frame","pages":"meal","book":"meal","clock":"meal","midnight":"meal","morning":"quilt","encore":"answer","lunch":"walk"}
const CART:={"octopus":-16.65,"sweet":-9.2,"fish":-6.55,"candy":31.9}
const CART_NAMES:={"octopus":"丸吉烧","sweet":"栗栗薯","fish":"金鲷屋","candy":"林檎糖"}

static func spot(key:String)->String:
	return ALIAS.get(key,Book.LOCATION.get(key,key))

static func target(key:String)->Array:
	var place:=spot(key)
	if CART.has(place):return [0,Vector2(CART[place],-45.),CART_NAMES[place]]
	if not POS.has(place):return []
	var s:Array=POS[place]
	if place=="front_yard":return [0,Front.LANDING[2],s[1]]
	var at:Array=s[2][Book.CAST.get(key,Book.CAST.get(place,0))]
	return [s[0],Vector2(at[0],at[1]),s[1]]

static func travelling(sim)->bool:
	return sim.people.any(func(a):return a.tasks.size()>0 and a.tasks[0].has("tale_route"))

static func cancel(sim)->void:
	for i in 5:
		var a:Dictionary=sim.people[i]
		if a.tasks.is_empty() or not a.tasks[0].has("tale_route"):continue
		var rest:Array=a.tasks.filter(func(job):return not job.has("tale_route"))
		sim.clear(i)
		a.tasks=rest

static func arrived(sim,key:String)->bool:
	var goal:=target(key)
	if goal.is_empty():return false
	for i in 5:
		var a:Dictionary=sim.people[i]
		if a.zone!=goal[0] or a.stair>=0. or a.busy!="" or not a.tasks.is_empty():return false
		if a.p.distance_to(foot(sim,key,i))>.17:return false
	return true

static func foot(sim,key:String,i:int)->Vector2:
	var loc:=spot(key)
	if loc=="front_yard":return Front.LANDING[i]
	if CART.has(loc):
		var shift:Vector2=[Vector2.ZERO,Vector2(-.98,.17),Vector2(-1.87,.85),Vector2(1.02,.19),Vector2(.26,.92)][i]
		# 从灯笼广场斜着跑来时，给先停在摊前的 Bibi 留一条过道。
		if loc=="octopus" and i==4:shift.y+=.4
		return sim.nav.point(0,Vector2(CART[loc],-45.)+shift,.64)
	var s:Array=POS[loc]
	return sim.nav.point(s[0],Vector2(s[2][i][0],s[2][i][1]),.65)

static func go(sim,key:String,instant:bool)->bool:
	var dest:=target(key)
	if dest.is_empty() or sim.meeting or sim.story>0. or sim.days.night.active>=0:return false
	var points:=[]
	for i in 5:
		var a:Dictionary=sim.people[i]
		if a.tasks.any(func(job):return not job.has("tale_route")):return false
		if a.busy!="" or (a.stair>=0. and a.tasks.is_empty()):return false
		var p:=foot(sim,key,i)
		if not p.is_finite() or not sim.nav.allows(dest[0],p):return false
		points.append(p)
	cancel(sim)
	sim.manual=false
	sim.history.clear()
	for i in 5:
		var a:Dictionary=sim.people[i]
		if instant:
			a.zone=dest[0]
			a.p=points[i]
			a.face=[.25,.61,-.25,-.46,-.09][i]+(PI if spot(key) in ["street","night"] else 0.)
			if key=="front_yard":a.face=atan2(Front.CENTER.x-a.p.x,Front.CENTER.y-a.p.y)
			a.moving=false
			a.path=PackedVector2Array()
			a.waiting=false
			a.trail=false
			a.next_idle=sim.time+15.
		elif a.zone!=dest[0] or a.p.distance_to(points[i])>.06:
			sim.queue(i,dest[0],points[i],"一起去"+dest[2])
			a.tasks.back().tale_route=key
	return true
