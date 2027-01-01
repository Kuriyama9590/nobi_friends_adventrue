extends RefCounted
## 只在营业时挂到北口原车上。无碰撞、无输入区域，不改原摊主、近景或点单。
const Market=preload("res://snow_street/weekend_market.gd")
const Face=preload("res://snow_street/diary/MaokenAssortedSans-Lite.res")
const Library=preload("res://snow_street/winter_library.gd")
const Assets=preload("res://snow_street/library/market.res")
const FILLING:={"可可夹心蛋糕":"955231","草莓奶油蛋糕":"f09393","苹果夹心蛋糕":"f4c359","胡萝卜蛋糕":"e89141"}
const CLOTH:=["bc4550","327c69","db8c32"]
const CHECK:=["de7871","62ad93","f4b559"]
var root:Node3D
var display:Node3D
var customer:Node3D
var _signature:=""
var _book_id:=-1
var _rev:=-1
var _at:=-1.
var _waiting:=Vector2.INF

func install(game)->void:
	if is_instance_valid(root):return
	root=Node3D.new()
	root.name="WeekendMarket"
	game.outdoors.add_child(root)
	root.hide()

func _label(text:String,mount:Node3D,pixels:float,tint:String)->void:
	var tag:=Label3D.new()
	tag.text=text
	tag.font=Face
	tag.font_size=64
	tag.outline_size=5
	tag.outline_modulate=Color("512f29")
	tag.pixel_size=pixels
	tag.modulate=Color(tint)
	# 主镜头的 depth.gdshader 会重放不透明场景，透明字可能整层被盖掉。
	# 同试衣间铭牌一样用裁剪材质写深度，保留木牌和角色间的正常遮挡。
	tag.alpha_cut=Label3D.ALPHA_CUT_DISCARD
	tag.alpha_scissor_threshold=.31
	tag.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tag.shaded=false
	tag.no_depth_test=false
	tag.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tag.double_sided=false
	mount.add_child(tag)

# 网格和文字挂点来自 artwork/winter/library/market.blend。
# 只对有变化的材质复制实例批次。保留共享网格、摆位与原街景材质号。
func _tint(branch:Node3D,colors:Dictionary)->void:
	for part:MultiMeshInstance3D in branch.find_children("*","MultiMeshInstance3D",true,false):
		var source:=part.multimesh
		if not source.use_custom_data:continue
		# Dummy 的逐实例 getter 读回黑色。沿用库中的实例缓冲，只替换纹样 RGB。
		var data:=source.buffer
		var stride:=16+4*int(source.use_colors)
		var changed:=false
		for i in source.instance_count:
			var offset:=(i+1)*stride-4
			var code:=Color(data[offset],data[offset+1],data[offset+2]).to_html(false)
			if not colors.has(code):continue
			var color:=Color(colors[code])
			data[offset]=color.r
			data[offset+1]=color.g
			data[offset+2]=color.b
			changed=true
		if changed:
			var copy:=source.duplicate() as MultiMesh
			copy.buffer=data
			part.multimesh=copy

func _item_name(item:Dictionary)->String:
	match item.kind:
		"蛋糕":return "WholeCake" if item.whole else "CakeSlice"
		"蔬果":return "Carrot" if item.flavor=="胡萝卜" else "Strawberry"
		"手作":return "Craft"
	return "Meal"

func _rebuild(game,m:Market,shown:Array)->void:
	if is_instance_valid(display):
		display.hide()
		display.queue_free()
	customer=null
	_waiting=Vector2.INF
	var materials:={ "town":game.surface }
	display=Library.make(Assets,"Stall",materials)
	if display==null:
		push_error("周末集市缺少摊车陈设")
		return
	display.name="DayShop"
	root.add_child(display)
	if m.cloth!=0:_tint(display,{CLOTH[0]:CLOTH[m.cloth],CHECK[0]:CHECK[m.cloth]})
	_label(Market.SIGNS[m.sign_id],display.get_node("SignText"),.0046,"fff3cc")
	_label("摊主  "+game.sim.HEROES[m.owner],display.get_node("OwnerText"),.0026,"ffedb2")
	for i in shown.size():
		var item:Dictionary=shown[i].item
		var name:=_item_name(item)
		var dish:Node3D=Library.make(Assets,name,materials)
		if dish==null:
			push_error("周末集市缺少商品 "+name)
			continue
		dish.name="Stock%d"%i
		dish.position.x=(i-(shown.size()-1)*.5)*.691
		display.add_child(dish)
		if item.kind=="蛋糕" and FILLING.has(item.flavor):_tint(dish,{"fef6dd":FILLING[item.flavor]})
		_label("%d枚"%shown[i].price,dish.get_node("PriceText"),.0021,"6d3223")
	var person:=m.customer()
	if not person.is_empty() and not shown.is_empty() and not game.strollers.is_empty():
		var model:Node3D=game.strollers[person.index%game.strollers.size()]
		customer=model.duplicate() as Node3D
		customer.name="WeekendCustomer"
		customer.scale*=.96
		display.add_child(customer)
		customer.show()

func _gap(sim,at:Vector2)->float:
	var gap:=INF
	for actor in sim.people:
		if actor.zone==0:gap=minf(gap,at.distance_to(actor.p))
	return gap

func _place_customer(sim,m:Market)->void:
	var front:=Market.landing(m.cart)
	# 侧身排在队伍外沿。手帐占右半屏，左侧有空位时优先站左边。
	# 只在伙伴靠近时换位，避免走动时顾客随摊主反复左右跳。
	if not _waiting.is_finite() or _gap(sim,_waiting)<.91:
		var best:=-INF
		for offset in [Vector2(-1.17,.26),Vector2(-2.27,.44),Vector2(1.17,.26),Vector2(2.27,.44),Vector2(-1.98,1.02),Vector2(1.98,1.02)]:
			var candidate:Vector2=front+offset
			if not sim.nav.allows(0,candidate):continue
			var gap:=_gap(sim,candidate)
			if gap>best:
				_waiting=candidate
				best=gap
			if gap>=1.1:break
	if not _waiting.is_finite():
		customer.hide()
		return
	customer.show()
	var local:=_waiting-front
	customer.position=Vector3(local.x,.019,local.y+2.66)
	# 转头朝招呼他的摊主，等待时看向货架。
	var greeter:int=m.breakfast.greeter() if m.breakfast.active else m.owner
	var aim:Vector2=sim.people[greeter].p if m.greeted and Market._near(sim.people[greeter])==m.cart else front-Vector2(0,1.)
	customer.rotation.y=atan2(aim.x-_waiting.x,aim.y-_waiting.y)+.045*sin(sim.time*1.7)

func update(game)->void:
	if not is_instance_valid(root):install(game)
	var sim=game.sim
	var m:Market=sim.days.market
	if m.cart<0 or sim.actor().zone!=0 or game.north.active!="" or not Market.daytime(sim) \
			or (not m.breakfast.active and m.day!=Market.date(sim)):
		root.hide()
		return
	root.position=Vector3(Market.X[m.cart],0,-47.66)
	root.show()
	if _book_id!=m.get_instance_id() or m.revision!=_rev or sim.time<_at or sim.time-_at>.5:
		_book_id=m.get_instance_id()
		_rev=m.revision
		_at=sim.time
		var stock:=m.goods(sim)
		var shown:=[]
		var sig:=str([_book_id,m.day,m.cart,m.cloth,m.sign_id,m.owner,m.turn,
			m.breakfast.active,m.breakfast.turn,m.breakfast.helper])
		for offer in m.shelf:
			var item:=Market.find_row(stock,offer.key)
			if not item.is_empty() and item.label==offer.label:
				shown.append({"item":item,"price":offer.price})
				sig+=str(offer)
		if sig!=_signature:
			_signature=sig
			_rebuild(game,m,shown)
	if is_instance_valid(customer):
		_place_customer(sim,m)
