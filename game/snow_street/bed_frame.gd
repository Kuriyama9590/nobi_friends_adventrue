extends RefCounted
## 床的五个收藏位保留各自的物品。通铺用一整块背板、一圈床沿和原来的连续床褥。
const Room=preload("res://snow_street/fitting_room.gd")
const Ornament=preload("res://snow_street/sleigh_box.gd")

static func joined(sim)->bool:
	if sim.days.tale.key in ["quilt","morning"] and not sim.days.tale.away:return true
	return sim.done.get("shared_bed",true)

static func open_quilt(sim)->bool:
	return (sim.days.tale.key in ["quilt","morning"] and not sim.days.tale.away) or not sim.done.get("folded",false)

static func build(parent:Node3D)->Node3D:
	var root:=Ornament.at(parent,"SharedBedFrame",Vector3(6,4.05,0))
	Room.Display.mount(root,"五人通铺床架",Room._make_mats(.72))
	return root

# 和 snow_linen.gd 同一床褥的铺开高度。表面有接缝、绗缝和枕头，不能统一垫高。
# 域外先查 tailor.blend 中的床褥挡圈：窄环按挡圈顶 4.239 接住床褥边，再往外回落地面 4.05，
# 边界一圈不再出现突兀台阶或床缝悬空。
static func top(x:float,z:float)->float:
	var a:=x-6.
	if absf(a)>3.8785 or z<1.4155 or z>4.0645:return 4.05
	if absf(a)>3.86 or z<1.44 or z>4.035:return 4.239
	var y:=4.355
	if z<2.305:
		var dx:=a-roundf(a/1.5)*1.5
		if absf(dx)<.557:
			var p:=z-1.91
			var hem:=.395-absf(p)
			var pleat:=sin(42.*dx+5.*p)*sin(24.*dx+4.)*exp(-hem*11.)
			var t:=minf(.556-absf(dx),hem)
			y=maxf(y,4.485+.283*(.13+.37*round_edge(t,.15))+.024*pleat-.048*exp(-13.*(dx*dx+p*p)))
	if z>=2.2375:
		var b:=z-3.125
		var tuff:=absf(cos(PI*a*20./7.734)*cos(PI*b*5./1.775))
		var end:=.8875-absf(b)
		var k:=round_edge(minf(end,3.867-absf(a)),.15)
		y=maxf(y,4.484+.235*(.13+.37*k)+creases(a,b,end)+k*(.054*sqrt(tuff)-.03))
	if absf(z-2.397)<.167:
		var b:=z-2.397
		var end:=.167-absf(b)
		y=maxf(y,4.618+.127*(.13+.37*round_edge(minf(end,3.8585-absf(a)),.127))+creases(a,b,end))
	return y

static func round_edge(d:float,r:float)->float:
	return sqrt(maxf(0.,1.-pow(maxf(0.,1.-d/r),2.)))

static func creases(a:float,b:float,end:float)->float:
	return sin(18.*a+b*4.)*.008+sin(8.*a+3.*b)*.013+.014*sin(39.*a-6.*b)*sin(13.*a+7.*b)*exp(-end*6.)

static func plant(s,i:int,seat:=0.)->void:
	var actor:Node3D=s.art.models[i]
	var floor_y:=-INF
	# 按已摆好的双脚取落点，不让抬起的脚把整只也抬起来。
	for key in ["left_foot","right_foot"]:
		var paw:Node3D=actor.parts[key]
		var p:=paw.global_position
		var above:float=maxf(0.,paw.position.y-11.)*actor.scale.y
		floor_y=maxf(floor_y,top(p.x,p.z)-above)
	actor.position.y=floor_y-.013-seat
	s.art.shadows[i].position=Vector3(actor.position.x,floor_y+.013,actor.position.z)
	s.art.shadows[i].visible=seat<.02
