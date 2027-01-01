extends SceneTree
## N14 河畔野餐交换盒专属验收：规则、真实生活菜单、磁盘重读、窄屏触控与可见交换盒。
const Life=preload("res://snow_street/life.tscn")
const Sim=preload("res://snow_street/life_state.gd")
const Exchange=preload("res://snow_street/river_exchange.gd")
const Rules=preload("res://snow_street/river_days.gd")
const Recipes=preload("res://snow_street/kitchen_recipes.gd")
const Catalog=Sim.Pantry.Catalog
const PENDING_FILE:="user://nt14-exchange-pending.cfg"
const CONFIRMED_FILE:="user://nt14-exchange-confirmed.cfg"
const MAX_SWAPS:=2147483647
const SEATS:=[Vector2(0.,0.),Vector2(.38,.08),Vector2(-.38,.08),Vector2(.18,.38),Vector2(-.18,.38)]

var checks:=0
var failures:=0
var game
var sim
var ui
var shot_dir:=""
var render_tag:=""
var render_mode:=false

func _initialize()->void:
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path()
	var work:=project.trim_suffix("/game")
	var evidence_root:=work.trim_suffix("/_run")
	var args:=OS.get_cmdline_user_args()
	var safe:=AudioServer.get_driver_name()=="Dummy" and "--touch-preview" in args \
		and work.ends_with("/12-exchange/repair/_run")
	for key in ["APPDATA","LOCALAPPDATA","TEMP","TMP"]:
		safe=safe and OS.get_environment(key).replace("\\","/").simplify_path().begins_with(work)
	safe=safe and OS.get_user_data_dir().replace("\\","/").simplify_path().begins_with(work)
	render_mode="--render-probe" in args
	if render_mode:
		if "--shot-dir" in args:
			var at:=args.find("--shot-dir")
			if at>=0 and at+1<args.size():shot_dir=args[at+1].replace("\\","/").simplify_path()
		if "--render-tag" in args:
			var tag_at:=args.find("--render-tag")
			if tag_at>=0 and tag_at+1<args.size():render_tag=args[tag_at+1]
		safe=safe and DisplayServer.get_name()!="headless" \
			and OS.get_environment("NOBI_ISOLATED_DESKTOP")=="1" \
			and shot_dir.begins_with(evidence_root+"/evidence/") and render_tag!=""
	else:
		safe=safe and DisplayServer.get_name()=="headless"
	if not safe:
		printerr("N14 需要静音、--touch-preview 及 12-exchange/repair/_run 独立目录；真实渲染仅由隔离桌面启动器带 --render-probe 运行")
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,label:String,detail:Variant="")->bool:
	checks+=1
	if not ok:
		failures+=1
		if failures<=80:
			printerr("FAIL ",label,("  "+str(detail)) if str(detail)!="" else "")
	return ok

func settle(frames:=3)->void:
	for i in frames:
		await process_frame

func _home(sim:Sim)->void:
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=1
		a.p=Vector2(14.55+.31*i,2.05)
		a.stair=-1.
		a.busy=""
		a.tasks.clear()
		a.moving=false
		a.remaining=0.

func _pavilion(sim:Sim)->void:
	for i in 5:
		var a:Dictionary=sim.people[i]
		a.zone=0
		a.p=Rules.PAVILION+SEATS[i]
		a.stair=-1.
		a.busy=""
		a.tasks.clear()
		a.moving=false
		a.remaining=0.

func _stock(sim:Sim,who:int,plan:Dictionary)->bool:
	var ok:=true
	for item in Recipes.needs(plan):
		for n in int(Recipes.needs(plan)[item]):
			var made:=false
			if Catalog.KITCHEN_ORDER.has(item):
				made=sim.days.kitchen.order(sim,item)
			else:
				for shop in Catalog.SHOPS:
					if Catalog.sells(shop,item):
						made=sim.bag.buy(who,item,shop)
						if made:break
			if not made:
				ok=false
				break
		if not ok:break
	return ok

func _cook(sim:Sim,who:int,dish:String)->int:
	_home(sim)
	sim.selected=who
	var plan:Dictionary=Recipes.recipe(dish)
	if not _stock(sim,who,plan):
		check(false,"备料 "+dish)
		return -1
	var id:int=sim.days.kitchen.cook(sim,plan)
	check(id>=0,"制作 "+dish,sim.days.kitchen.error)
	return id

func _portable_parcel(sim:Sim,id:int)->Dictionary:
	for p:Dictionary in sim.days.kitchen.packs:
		if p.id==id and p.box!="留饭":return p
	return {}

func _fixture(extra_counter:=false)->Dictionary:
	var s:=Sim.new([])
	s.days.tale.key="end"
	s.days.night.active=-1
	s.story=0.
	s.minutes=770.
	s.date=25
	_home(s)
	var ids:Array[int]=[]
	ids.append(_cook(s,0,"胡萝卜花"))
	ids.append(_cook(s,0,"苹果兔子"))
	ids.append(_cook(s,0,"煎蛋"))
	ids.append(_cook(s,1,"胡萝卜浓汤"))
	ids.append(_cook(s,1,"胡萝卜花"))
	ids.append(_cook(s,1,"番茄炒蛋"))
	s.selected=0
	_home(s)
	check(s.days.kitchen.pack(s,ids[0],0,"竹编盒",0),"玩家主格装盒",s.days.kitchen.error)
	check(s.days.kitchen.pack(s,ids[1],0,"竹编盒",1),"玩家左格装盒",s.days.kitchen.error)
	check(s.days.kitchen.pack(s,ids[2],0,"竹编盒",2),"玩家右格装盒",s.days.kitchen.error)
	s.selected=1
	check(s.days.kitchen.pack(s,ids[3],1,"兔耳盒",0),"伙伴主格装盒",s.days.kitchen.error)
	check(s.days.kitchen.pack(s,ids[4],1,"兔耳盒",1),"伙伴左格装盒",s.days.kitchen.error)
	check(s.days.kitchen.pack(s,ids[5],1,"兔耳盒",2),"伙伴右格装盒",s.days.kitchen.error)
	var lunch_id:=_cook(s,1,"胡萝卜花")
	ids.append(lunch_id)
	s.selected=1
	_home(s)
	check(s.days.kitchen.pack(s,lunch_id,1,"留饭",0),"留饭同配方不同来源",s.days.kitchen.error)
	if extra_counter:
		var extra_id:=_cook(s,0,"苹果兔子")
		ids.append(extra_id)
	s.selected=0
	_pavilion(s)
	check(s.days.river.set_out(s,0,0),"铺开野餐布",s.days.river.error)
	return {"sim":s,"ids":ids}

func _packet_state(kitchen)->Array:
	var out:Array=[]
	for p:Dictionary in kitchen.packs:
		out.append({"id":p.id,"who":p.who,"box":p.box,"slot":p.slot,"sender":p.sender})
	return out

func _rule_core()->void:
	var f:=_fixture()
	var s:Sim=f.sim
	var ids:Array=f.ids
	var k=s.days.kitchen
	var river:Rules=s.days.river
	var ex:Exchange=river.exchange
	var blank:=Exchange.new()
	check(blank.save()=={},"空交换史保存为空",blank.save())
	check(blank.restore({}),"空交换史原样恢复",blank.error)
	check(ex.save()=={},"新局无历史",ex.save())
	check(river.exchange_partners(s)==[1],"只列出带随身盒的入席伙伴",river.exchange_partners(s))
	var before:Array=_packet_state(k)
	var before_entries:Array=k.entries.duplicate(true)
	check(ex.preview(s,river,k,1,0),"选择伙伴与自己的主格",ex.error)
	var token:int=int(ex.session.get("token",-1))
	check(int(ex.session.get("left",{}).get("id",-1))==ids[0],"预览左格是玩家主格",ex.session)
	check(int(ex.session.get("right",{}).get("id",-1))==ids[4],"伙伴按既有规则亮出左格",ex.session)
	check(int(ex.session.get("right",{}).get("packet",{}).get("slot",-1))==1,"伙伴亮格是左格")
	ex.cancel()
	check(_packet_state(k)==before,"取消不动便当",_packet_state(k))
	check(ex.session.is_empty(),"取消清会话")
	check(not ex.confirm(s,river,k,token),"取消后的旧确认无效")
	check(ex.preview(s,river,k,1,0),"重新预览",ex.error)
	token=int(ex.session.get("token",-1))
	var left_ref:Dictionary=ex.session._left
	var right_ref:Dictionary=ex.session._right
	var left_index:int=k.packs.find(left_ref)
	var right_index:int=k.packs.find(right_ref)
	check(ex.confirm(s,river,k,token),"双方确认仅换一格",ex.error)
	var after:Array=_packet_state(k)
	check(left_index>=0 and right_index>=0 and k.packs[left_index].id==ids[0] and k.packs[right_index].id==ids[4],"包裹数组位置保留")
	check(k.packs[left_index].who==1 and k.packs[left_index].box=="兔耳盒" and k.packs[left_index].slot==1,"玩家菜换到伙伴左格",k.packs[left_index])
	check(k.packs[right_index].who==0 and k.packs[right_index].box=="竹编盒" and k.packs[right_index].slot==0,"伙伴菜换到玩家主格",k.packs[right_index])
	check(k.packs[left_index].sender==before[left_index].sender and k.packs[right_index].sender==before[right_index].sender,"装盒来源不变")
	check(k.entries==before_entries,"配方份数切片与口味记录不变",before_entries)
	check(ex.session.is_empty(),"确认后会话只结算一次")
	check(ex.history.size()==1 and int(ex.history["0:1"].swaps)==1,"交换纪念保存一次",ex.history)
	check(int(ex.history["0:1"].low_gave.id)==ids[0] and int(ex.history["0:1"].high_gave.id)==ids[4],"纪念区分同菜来源",ex.history)
	check(ex.receipt.get("again",true)==false and ex.receipt.get("line","")==Exchange.REACTIONS[1].picnic,"首次回应沿用现有稿",ex.receipt)
	check(not ex.confirm(s,river,k,token),"重复点击旧确认不二次交换")
	check(_packet_state(k)==after and int(ex.history["0:1"].swaps)==1,"重复确认无副作用")
	var player_source:Dictionary={"id":ids[0],"dish":"胡萝卜花","plan":k.entries[ids[0]].plan}
	var partner_source:Dictionary={"id":ids[4],"dish":"胡萝卜花","plan":k.entries[ids[4]].plan}
	var other_source:Dictionary={"id":ids[6],"dish":"胡萝卜花","plan":k.entries[ids[6]].plan}
	check(ex.recognized(0,1,player_source).size()==1 and ex.recognized(0,1,partner_source).size()==1,"能认出同一伙伴与同一来源菜",[ex.recognized(0,1,player_source),ex.recognized(0,1,partner_source)])
	check(ex.recognized(0,1,other_source).is_empty(),"同菜不同来源不误认",ex.recognized(0,1,other_source))
	check(ex.recognized(0,1,k.entries[ids[6]].plan).is_empty() and ex.recognized(0,1,k.entries[ids[0]]).is_empty(),"仅配方或未带来源编号不能证明同一来源",[ex.recognized(0,1,k.entries[ids[6]].plan),ex.recognized(0,1,k.entries[ids[0]])])
	check(ex.preview(s,river,k,1,1),"同对伙伴再换一格",ex.error)
	token=int(ex.session.get("token",-1))
	check(ex.confirm(s,river,k,token),"第二回合同样只换一格",ex.error)
	check(int(ex.history["0:1"].swaps)==2 and ex.receipt.get("again",false) and ex.receipt.get("line","")==Exchange.REACTIONS[1].again,"再次交换沿用现有回应",ex.receipt)
	var row:Dictionary=ex.history["0:1"].duplicate(true)
	row.swaps=MAX_SWAPS
	check(ex.restore({"version":1,"history":{"0:1":row}}),"允许读回最大次数旧档",ex.error)
	var capped_before:Array=_packet_state(k)
	check(ex.preview(s,river,k,1,2),"上限前仍能预览",ex.error)
	token=int(ex.session.get("token",-1))
	check(not ex.confirm(s,river,k,token),"极端重复到上限安全拒绝",ex.error)
	check(ex.session.is_empty() and int(ex.history["0:1"].swaps)==MAX_SWAPS and _packet_state(k)==capped_before,"上限拒绝不改次数与便当")
	check(ex.save().history["0:1"].swaps==MAX_SWAPS,"上限档仍可保存")

func _cake_slices()->void:
	var s:=Sim.new([])
	s.days.tale.key="end"
	s.days.night.active=-1
	s.story=0.
	s.minutes=770.
	_home(s)
	var cake_id:=_cook(s,0,"草莓奶油蛋糕")
	var k=s.days.kitchen
	check(k.cut(cake_id),"切蛋糕",k.error)
	s.selected=0
	check(k.pack(s,cake_id,0,"竹编盒",0),"玩家装一块",k.error)
	check(k.pack(s,cake_id,1,"兔耳盒",1),"伙伴装另一块",k.error)
	var ex:=Exchange.new()
	var entry_before:Dictionary=k.entries[cake_id].duplicate(true)
	var piece_player:int=int(k.box_pieces(0,"竹编盒").get(0,-1))
	var piece_partner:int=int(k.box_pieces(1,"兔耳盒").get(1,-1))
	check(piece_player>=0 and piece_partner>=0 and piece_player!=piece_partner,"两块切片身份不同",[piece_player,piece_partner])
	s.selected=0
	_pavilion(s)
	var river:Rules=s.days.river
	check(river.set_out(s,0,0),"蛋糕野餐入席",river.error)
	check(ex.preview(s,river,k,1,0),"交换切片预览",ex.error)
	var token:int=int(ex.session.get("token",-1))
	check(ex.confirm(s,river,k,token),"交换切片确认",ex.error)
	check(int(k.box_pieces(0,"竹编盒").get(0,-1))==piece_partner,"伙伴切的实体到玩家主格")
	check(int(k.box_pieces(1,"兔耳盒").get(1,-1))==piece_player,"玩家切的实体到伙伴左格")
	check(k.entries[cake_id]==entry_before and k.entries[cake_id].used==0 and k.left(cake_id)==3,"切片来源份数与手记原样守恒",k.entries[cake_id])
	var leaked:bool=false
	for p:Dictionary in k.packs:
		if p.box=="留饭" and p.id==cake_id:leaked=true
	check(not leaked,"切片交换不生产留饭")

func _taste_after_exchange()->void:
	var f:=_fixture()
	var s:Sim=f.sim
	var ids:Array=f.ids
	var k=s.days.kitchen
	var river:Rules=s.days.river
	var ex:Exchange=river.exchange
	check(not k.entries[ids[4]].tasted.has(0), "交换前收到的菜尚未被玩家尝过")
	check(ex.preview(s,river,k,1,0) and ex.confirm(s,river,k,int(ex.session.get("token",-1))),"口味夹具完成交换",ex.error)
	check(k.entries[ids[4]].tasted.is_empty() and k.entries[ids[0]].tasted.is_empty(),"装盒和交换不提前记口味")
	var received:Dictionary=_portable_parcel(s,ids[4])
	check(not received.is_empty() and received.who==s.selected,"收到的菜归当前玩家",received)
	check(river.eat(s,received,s.selected),"实际吃掉收到的便当",river.error)
	check(k.entries[ids[4]].tasted==[s.selected],"吃下后才记实际食用者的口味",k.entries[ids[4]].tasted)
	check(not k.entries[ids[4]].tasted.has(1) and k.entries[ids[0]].tasted.is_empty(),"未吃的人与未被吃的同菜来源不记口味")

func _invalidations()->void:
	var f:=_fixture(true)
	var s:Sim=f.sim
	var k=s.days.kitchen
	var river:Rules=s.days.river
	var ex:Exchange=river.exchange
	var before:Array=_packet_state(k)
	check(ex.preview(s,river,k,1,0),"离席前预览",ex.error)
	s.people[1].busy="睡觉"
	var token:int=int(ex.session.get("token",-1))
	check(not ex.confirm(s,river,k,token),"伙伴离席拒绝确认",ex.error)
	check(_packet_state(k)==before and ex.session.is_empty(),"离席失败不改便当")

	f=_fixture(false)
	s=f.sim; k=s.days.kitchen; river=s.days.river; ex=river.exchange
	before=_packet_state(k)
	check(ex.preview(s,river,k,1,0),"其他格变化前预览",ex.error)
	var other_a:Dictionary=_portable_parcel(s,f.ids[1])
	var other_b:Dictionary=_portable_parcel(s,f.ids[2])
	var sa:int=other_a.slot
	other_a.slot=other_b.slot
	other_b.slot=sa
	var tampered:Array=_packet_state(k)
	token=int(ex.session.get("token",-1))
	check(not ex.confirm(s,river,k,token),"同盒其他格换位拒绝确认",ex.error)
	check(ex.session.is_empty(),"其他格变化清会话")
	check(_packet_state(k)==tampered and other_a.slot!=sa,"拒绝后不再改其他格，也不擅自回滚外部变化",_packet_state(k))

	f=_fixture(true)
	s=f.sim; k=s.days.kitchen; river=s.days.river; ex=river.exchange
	check(ex.preview(s,river,k,1,0),"备餐交叉前预览",ex.error)
	var extra_entry:Dictionary=k.entries[f.ids[6]].duplicate(true)
	k.entries.append(extra_entry)
	before=_packet_state(k)
	token=int(ex.session.get("token",-1))
	check(not ex.confirm(s,river,k,token),"备餐新增成品拒绝确认",ex.error)
	check(_packet_state(k)==before and ex.session.is_empty(),"备餐交叉不动原有便当")

	f=_fixture(true)
	s=f.sim; k=s.days.kitchen; river=s.days.river; ex=river.exchange
	check(ex.preview(s,river,k,1,0),"备餐装盒前预览",ex.error)
	k.packs.append({"id":f.ids[6],"who":2,"box":"竹编盒","slot":0,"sender":0})
	before=_packet_state(k)
	token=int(ex.session.get("token",-1))
	check(not ex.confirm(s,river,k,token),"备餐新增盒格拒绝确认",ex.error)
	check(_packet_state(k)==before and ex.session.is_empty(),"新增盒格不触发交换")

	f=_fixture(false)
	s=f.sim; k=s.days.kitchen; river=s.days.river; ex=river.exchange
	check(ex.preview(s,river,k,1,0),"菜单变化前预览",ex.error)
	s.people[1].p=Rules.PAVILION+Vector2(8.,0.)
	river.update(s,0.)
	check(ex.session.is_empty() and ex.receipt.is_empty(),"河畔离席清会话与回执")
	before=_packet_state(k)
	token=int(ex.session.get("token",-99))
	check(not river.exchange_confirm(s,token),"离席后接口确认失败",river.error)
	check(_packet_state(k)==before,"离席接口失败不改便当")

func _restore_rules()->void:
	var f:=_fixture()
	var s:Sim=f.sim
	var ids:Array=f.ids
	var k=s.days.kitchen
	var river:Rules=s.days.river
	var ex:Exchange=river.exchange
	var good:Dictionary={"version":1,"history":{}}
	check(ex.restore(good),"空 history 版本档可恢复",ex.error)
	var row:Dictionary={"day":20261225,"low":0,"high":1,"swaps":3,
		"low_gave":{"id":ids[0],"dish":"胡萝卜花","plan":k.entries[ids[0]].plan.duplicate(true)},
		"high_gave":{"id":ids[4],"dish":"胡萝卜花","plan":k.entries[ids[4]].plan.duplicate(true)}}
	good={"version":1,"history":{"0:1":row.duplicate(true)}}
	var restored:=Exchange.new()
	check(restored.restore(good),"合法交换纪念可读回",restored.error)
	check(restored.save()==good,"合法纪念保存原样",restored.save())
	var invalid:Array=[]
	invalid.append([])
	invalid.append({"version":1})
	invalid.append({"version":2,"history":{}})
	invalid.append({"version":1,"history":[],"x":1})
	var many:Dictionary={}
	for a in 5:
		for b in range(a+1,5):
			var pair="%d:%d"%[a,b]
			many[pair]=row.duplicate(true)
			many[pair].low=a
			many[pair].high=b
	many["0:1"]=row.duplicate(true)
	invalid.append({"version":1,"history":many.merged({"0:5":row.duplicate(true)},true)})
	for mutate in [
		func(d):d.history["0:1"].swaps=0,
		func(d):d.history["0:1"].swaps=MAX_SWAPS+1,
		func(d):d.history["0:1"].day=20270229,
		func(d):d.history["0:1"].low=1,
		func(d):d.history.erase("0:1");d.history["9:1"]=d.history.get("x",row),
		func(d):d.history["0:1"].low_gave.id=-1,
		func(d):d.history["0:1"].high_gave.dish="煎蛋",
		func(d):d.history["0:1"].low_gave.plan={},
		func(d):d.history["0:1"]["x"]=1,
		func(d):d["x"]=1,
	]:
		var bad:Dictionary={"version":1,"history":{"0:1":row.duplicate(true)}}
		mutate.call(bad)
		invalid.append(bad)
	for i in invalid.size():
		var held:=Exchange.new()
		check(held.restore(good),"坏档前有合法记录")
		var prior:=held.save()
		check(not held.restore(invalid[i]),"拒绝损坏的交换档 %d"%i,invalid[i])
		check(held.save()==prior and not held.error.is_empty(),"坏档保留原纪念 %d"%i)
	var old:Dictionary=river.save()
	old.erase("exchange")
	var legacy:=Rules.new()
	check(legacy.restore(old),"旧河畔档缺字段可读",legacy.error)
	old["exchange"]={}
	var empty_legacy:=Rules.new()
	check(empty_legacy.restore(old),"旧档空交换字典可读",empty_legacy.error)
	check(empty_legacy.exchange.save()=={},"空交换字典读后仍空")
	var bad_river:Dictionary=river.save()
	bad_river["exchange"]={"version":1,"history":{"0:1":row.duplicate(true)}}
	bad_river.exchange.history["0:1"].swaps=MAX_SWAPS+1
	var keep:=Rules.new()
	check(keep.restore(river.save()),"准备有效河畔档",keep.error)
	var keep_before:=keep.save()
	check(not keep.restore(bad_river),"整档拒绝损坏交换记录")
	check(keep.save()==keep_before,"整档失败保持原状态")
	check(ex.preview(s,river,k,1,0),"未确认存档前预览",ex.error)
	var pending:Dictionary=river.save()
	check(not pending.has("exchange") and not pending.has("session") and not pending.has("receipt"),"未确认交换只留纪念不带会话或交换字段",pending)
	var reloaded:=Rules.new()
	check(reloaded.restore(pending),"未确认档可读",reloaded.error)
	check(reloaded.exchange.session.is_empty() and reloaded.exchange.receipt.is_empty(),"重读不复演未确认交换")
	check(not ex.confirm(s,river,k,int(ex.session.get("token",-1)),func()->bool:return false),"界面守卫拒绝后不交换",ex.error)
	check(ex.session.is_empty(),"守卫拒绝清会话")

func _camera_snapshot(game)->Dictionary:
	var cam:Camera3D=game.camera
	return {"yaw":game.yaw,"height":game.height_m,"distance":game.distance,"tilt":game.tilt,
		"checkpoint":game.checkpoint.duplicate(),"pitch":game.map_pitch,"bird":game.bird_distance,
		"transform":cam.transform,"fov":cam.fov,"size":cam.size,"shift":cam.h_offset}

func _camera_same(a:Dictionary,b:Dictionary)->bool:
	if not is_equal_approx(a.yaw,b.yaw) or not is_equal_approx(a.height,b.height) \
			or not is_equal_approx(a.distance,b.distance) or not is_equal_approx(a.tilt,b.tilt) \
			or not is_equal_approx(a.pitch,b.pitch) or not is_equal_approx(a.bird,b.bird):return false
	if not is_equal_approx(a.fov,b.fov) or not is_equal_approx(a.size,b.size) or not is_equal_approx(a.shift,b.shift):return false
	if not a.transform.is_equal_approx(b.transform):return false
	if a.checkpoint.size()!=b.checkpoint.size():return false
	for i in a.checkpoint.size():
		if not is_equal_approx(a.checkpoint[i],b.checkpoint[i]):return false
	return true

func _camera_report(label:String,baseline:Dictionary)->bool:
	var now:=_camera_snapshot(game)
	var same:=_camera_same(baseline,now)
	print("CAMERA ",(render_tag if render_mode else "headless")," ",label," same=",same," yaw=",now.yaw," height=",now.height," distance=",now.distance," origin=",now.transform.origin," fov=",now.fov)
	return same

func _boot()->void:
	game=Life.instantiate()
	game.music.enabled=false
	game.eve.audio=false
	game.chatter.enabled=false
	root.add_child(game)
	await settle(3)
	game.set_process(false)
	sim=game.sim
	ui=game.ui
	ui.motion_off=true

func _configure()->void:
	sim.days.tale.key="end"
	sim.date=25
	sim.minutes=770.
	sim.story=0.
	sim.days.night.active=-1
	game.tale.complete()
	for i in 5:
		sim.clear(i)
		sim.people[i].auto=false
	_home(sim)
	game._update_view()
	ui.render()

func walk(place:String)->void:
	ui.travel(place)
	for i in 2100:
		sim.update(.075,Vector2.ZERO,true)
		if sim.people.all(func(a):return a.tasks.is_empty()):break
	for i in 3:sim.update(.05,Vector2.ZERO,true)
	game._update_view()
	ui.render()
	var goal:Array=sim.Plan.PLACES[place]
	check(sim.actor().zone==goal[0] and sim.actor().p.distance_to(Vector2(goal[1],goal[2]))<.18,"实走到 "+place,sim.actor().p)

func _button(part:String, exact:=false)->Button:
	for b:Button in ui.content.find_children("*","Button",true,false):
		if is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled and not b.is_queued_for_deletion():
			if (b.text==part if exact else part in b.text):return b
	return null

func press(part:String, exact:=false)->bool:
	var b:=_button(part,exact)
	if not check(b!=null,"找到按钮 "+part,ui.page):return false
	b.pressed.emit()
	await settle(2)
	return true

func _labels()->Array[String]:
	var out:Array[String]=[]
	for n in ui.content.find_children("*","Label",true,false):
		if is_instance_valid(n) and n.is_visible_in_tree():out.append(n.text)
	return out

func _has_text(fragment:String)->bool:
	for text in _labels():
		if fragment in text:return true
	return false

func _view()->Control:
	return ui.content.find_child("RiverExchangeView",true,false) as Control

func _canvas(c:Control)->Rect2:
	return c.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,c.size)

func _shot(tag:String)->void:
	if not render_mode:return
	await settle(3)
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	if not check(image!=null and not image.is_empty(),"渲染图非空 "+tag):return
	var path:=shot_dir.path_join(render_tag+"-"+tag+".png")
	check(image.save_png(path)==OK,"渲染图落盘 "+tag,path)
	print("SHOT ",render_tag," ",tag," ",image.get_size()," ",path)

func _find_label(fragment:String,exact:=false)->Label:
	for node in ui.content.find_children("*","Label",true,false):
		var label:=node as Label
		if label==null or not is_instance_valid(label) or not label.is_visible_in_tree() or label.is_queued_for_deletion():continue
		if (label.text==fragment if exact else fragment in label.text):return label
	return null

func _check_text_layout(label:String)->void:
	var labels:Array[Label]=[]
	for node in ui.content.find_children("*","Label",true,false):
		var item:=node as Label
		if item!=null and is_instance_valid(item) and item.is_visible_in_tree() and not item.is_queued_for_deletion() and item.text!="":labels.append(item)
	var overlap:Array=[]
	for i in labels.size():
		var left:=_canvas(labels[i])
		for j in range(i+1,labels.size()):
			var hit:=left.intersection(_canvas(labels[j]))
			if hit.size.x>0.05 and hit.size.y>0.05:
				overlap.append([labels[i].text,labels[j].text,hit])
	check(overlap.is_empty(),label+" 可见文字矩形无交叠",overlap.slice(0,6))
	var cut:Array=[]
	for item in labels:
		if item.get_visible_line_count()<item.get_line_count():
			cut.append([item.text,item.get_visible_line_count(),item.get_line_count()])
		if item.autowrap_mode==TextServer.AUTOWRAP_OFF:
			var font:Font=item.get_theme_font("font")
			var size_px:=int(item.get_theme_font_size("font_size"))
			var natural:=font.get_string_size(item.text,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x
			if natural>item.size.x+0.5:cut.append([item.text,natural,item.size.x])
	check(cut.is_empty(),label+" 可见文字不裁切不省略",cut.slice(0,6))
	if render_mode:
		print("TEXT ",render_tag," ",label," labels=",labels.size()," overlaps=",overlap.size()," clipped=",cut.size())

func _rect_inside(inner:Rect2,outer:Rect2,tolerance:=0.6)->bool:
	return inner.position.x>=outer.position.x-tolerance and inner.position.y>=outer.position.y-tolerance \
		and inner.end.x<=outer.end.x+tolerance and inner.end.y<=outer.end.y+tolerance

func _gesture_error(view:Control,which:String)->float:
	var box:Control=view.get("player_box" if which=="player" else "partner_box")
	var cue:Control=view.find_child("PlayerGesture" if which=="player" else "PartnerGesture",true,false) as Control
	var slot:=int(view.get("player_slot" if which=="player" else "partner_slot"))
	if box==null or cue==null or slot not in range(3):return INF
	var cells:Array=box.get("_cells")
	if slot>=cells.size():return INF
	var cell:Control=cells[slot]
	var target:=box.position+cell.position+cell.size*.5
	return cue.get_rect().get_center().distance_to(target)

func _check_gesture_cycle(label:String,view:Control)->void:
	var pg:Control=view.find_child("PlayerGesture",true,false) as Control
	var og:Control=view.find_child("PartnerGesture",true,false) as Control
	if pg==null or og==null:return
	var was:=view.is_processing()
	view.set_process(false)
	var player_worst:=0.
	var partner_worst:=0.
	for delta in [0.,1./60.,1./24.,.25,.75]:
		view._process(delta)
		if pg.visible:player_worst=maxf(player_worst,_gesture_error(view,"player"))
		if og.visible:partner_worst=maxf(partner_worst,_gesture_error(view,"partner"))
	view.set_process(was)
	if pg.visible:check(player_worst<2.,label+" 玩家手势常规帧慢帧全周期对齐",player_worst)
	if og.visible:check(partner_worst<3.5,label+" 伙伴手势常规帧慢帧全周期对齐",partner_worst)
	if render_mode:
		print("GESTURE ",render_tag," ",label," phases=5 player_err=",player_worst," partner_err=",partner_worst)

func _check_live_slow_frames(label:String,view:Control)->void:
	if not render_mode or not is_instance_valid(view):return
	var pg:Control=view.find_child("PlayerGesture",true,false) as Control
	var og:Control=view.find_child("PartnerGesture",true,false) as Control
	if pg==null or og==null:return
	var normal_player:=_gesture_error(view,"player") if pg.visible else 0.
	var normal_partner:=_gesture_error(view,"partner") if og.visible else 0.
	var previous:=Engine.max_fps
	Engine.max_fps=2
	await settle(3)
	var slow_player:=_gesture_error(view,"player") if pg.visible else 0.
	var slow_partner:=_gesture_error(view,"partner") if og.visible else 0.
	Engine.max_fps=previous
	await settle(1)
	if pg.visible:check(slow_player<2.,label+" 真实慢帧玩家手势对齐",slow_player)
	if og.visible:check(slow_partner<3.5,label+" 真实慢帧伙伴手势对齐",slow_partner)
	print("SLOW_FRAME ",render_tag," ",label," max_fps=2 normal_player=",normal_player," slow_player=",slow_player," normal_partner=",normal_partner," slow_partner=",slow_partner)

func _visible_fraction(control:Control)->float:
	var whole:=_canvas(control)
	if whole.size.x<=0. or whole.size.y<=0.:return 0.
	var shown:=_visible_in_window(control)
	return (shown.size.x*shown.size.y)/(whole.size.x*whole.size.y)

func _check_context(label:String,controls:Array)->void:
	var hidden:Array=[]
	var least:=1.
	for node in controls:
		if not is_instance_valid(node):
			hidden.append("missing")
			continue
		var ratio:=_visible_fraction(node as Control)
		least=minf(least,ratio)
		if ratio<.97:hidden.append([(node as Control).name,ratio,_canvas(node as Control),_visible_in_window(node as Control)])
	check(hidden.is_empty(),label+" 交换上下文完整可见",hidden)
	if render_mode:print("CONTEXT ",render_tag," ",label," min_visible=",least," controls=",controls.size())

func _set_meals()->Array:
	sim.selected=0
	_home(sim)
	var ids:Array[int]=[]
	ids.append(_cook(sim,0,"胡萝卜花"))
	ids.append(_cook(sim,0,"苹果兔子"))
	ids.append(_cook(sim,0,"煎蛋"))
	ids.append(_cook(sim,1,"胡萝卜浓汤"))
	ids.append(_cook(sim,1,"胡萝卜花"))
	ids.append(_cook(sim,1,"番茄炒蛋"))
	sim.selected=0
	_home(sim)
	check(sim.days.kitchen.pack(sim,ids[0],0,"竹编盒",0),"生活场景装玩家主格",sim.days.kitchen.error)
	check(sim.days.kitchen.pack(sim,ids[1],0,"竹编盒",1),"生活场景装玩家左格",sim.days.kitchen.error)
	check(sim.days.kitchen.pack(sim,ids[2],0,"竹编盒",2),"生活场景装玩家右格",sim.days.kitchen.error)
	sim.selected=1
	check(sim.days.kitchen.pack(sim,ids[3],1,"兔耳盒",0),"生活场景装伙伴主格",sim.days.kitchen.error)
	check(sim.days.kitchen.pack(sim,ids[4],1,"兔耳盒",1),"生活场景装伙伴左格",sim.days.kitchen.error)
	check(sim.days.kitchen.pack(sim,ids[5],1,"兔耳盒",2),"生活场景装伙伴右格",sim.days.kitchen.error)
	var lunch_id:=_cook(sim,1,"胡萝卜花")
	ids.append(lunch_id)
	sim.selected=1
	_home(sim)
	check(sim.days.kitchen.pack(sim,lunch_id,1,"留饭",0),"生活场景留饭避开交换",sim.days.kitchen.error)
	sim.selected=0
	return ids

func _check_view_layout(label:String)->Dictionary:
	var view:=_view()
	if not check(view!=null and view.is_visible_in_tree(),label+" 出现两盒视图"):return {}
	var pbox:Node=view.get("player_box")
	var obox:Node=view.get("partner_box")
	if not check(pbox!=null and obox!=null,label+" 两只交换盒都在"):return {}
	var pcells:Array=pbox.get("_cells")
	var ocells:Array=obox.get("_cells")
	check(pcells.size()==3 and ocells.size()==3,label+" 两盒各三格",[pcells.size(),ocells.size()])
	check(pbox.get("_kind")=="竹编盒" and obox.get("_kind")=="兔耳盒",label+" 沿用原便当盒造型")
	var p0:Control=pcells[0] as Control
	var p1:Control=pcells[1] as Control
	var p2:Control=pcells[2] as Control
	check(p1.position.x+p1.size.x<=p0.position.x+.75 and p0.position.x+p0.size.x<=p2.position.x+.75,label+" 盒内左主右三格次序",[p1.position,p0.position,p2.position])
	var vr:=_canvas(view)
	check(vr.size.x>180. and vr.size.y>100.,label+" 视图有实际尺寸",vr)
	for cell in pcells+ocells:
		var ctrl:Control=cell as Control
		check(ctrl.get_parent()!=null and ctrl.is_visible_in_tree() and ctrl.size.x>8. and ctrl.size.y>8.,label+" 每格可见",ctrl.size)
	var pg:Control=view.find_child("PlayerGesture",true,false) as Control
	var og:Control=view.find_child("PartnerGesture",true,false) as Control
	check(pg!=null and og!=null,label+" 双方手势节点存在")
	if pg!=null and og!=null:
		var pg_on:bool=bool(view.get("gesture_player"))
		var og_on:bool=bool(view.get("gesture_partner"))
		check(pg.visible==pg_on and og.visible==og_on,label+" 手势显隐与选格一致",[pg.visible,og.visible])
		check((not pg_on or pg.is_visible_in_tree()) and (not og_on or og.is_visible_in_tree()),label+" 启用的手势实际可见")
		var pg_icon:Control=pg.get_node_or_null("DailyIcon") as Control
		var og_icon:Control=og.get_node_or_null("DailyIcon") as Control
		check(pg_icon!=null and og_icon!=null and pg_icon.size.x>=30. and og_icon.size.x>=30.,label+" 手势复用原图标素材")
		if pg_on and pg_icon!=null:
			var own_index:int=int(view.get("player_slot"))
			var own_cell:Control=pcells[own_index] as Control
			var own_target:Vector2=(pbox as Control).position+own_cell.position+own_cell.size*.5
			check(pg.get_rect().get_center().distance_to(own_target)<2.,label+" 玩家手势落在挑出的格上",[pg.get_rect().get_center(),own_target])
		if og_on and og_icon!=null:
			var staff_index:int=int(view.get("partner_slot"))
			var staff_cell:Control=ocells[staff_index] as Control
			var staff_target:Vector2=(obox as Control).position+staff_cell.position+staff_cell.size*.5
			check(og.get_rect().get_center().distance_to(staff_target)<3.5,label+" 伙伴手势托在亮出的格上",[og.get_rect().get_center(),staff_target])
	var outside:Array=[]
	for box in [pbox,obox]:
		var box_control:=box as Control
		if not box_control.custom_minimum_size.is_equal_approx(Vector2.ZERO):outside.append([box_control.name,"min",box_control.custom_minimum_size])
		var box_rect:=_canvas(box_control)
		if not _rect_inside(box_rect,vr):outside.append([box_control.name,box_rect,vr])
		for node in box_control.get("_labels"):
			var caption:=node as Label
			var cap_rect:=_canvas(caption)
			if not _rect_inside(cap_rect,box_rect) or not _rect_inside(cap_rect,vr):outside.append([box_control.name,caption.text,cap_rect,box_rect,vr])
	check(outside.is_empty(),label+" 两盒与菜名完整收在视图矩形内",outside)
	if render_mode:
		var captions:Array=[]
		for box in [pbox,obox]:
			for node in (box as Control).get("_labels"):captions.append(_canvas(node as Label))
		print("LAYOUT ",render_tag," ",label," view=",vr," player=",_canvas(pbox as Control)," partner=",_canvas(obox as Control)," captions=",captions," overlaps=0")
	_check_text_layout(label)
	_check_gesture_cycle(label,view)
	return {"view":view,"player":pbox,"partner":obox,"rect":vr}

func _flow_main()->Array:
	await _boot()
	_configure()
	check(ui.phone,"触屏预览使用正式触屏界面")
	walk("厨房")
	var ids:=_set_meals()
	walk("河畔野餐亭")
	game.interact()
	check(ui.page=="河畔时光","野餐亭真实互动打开河畔页",ui.page)
	check(await press("铺开"),"真实菜单铺开野餐布")
	check(sim.days.river.party.size()==5,"五只入席",sim.days.river.party)
	check(await press("打开交换盒"),"主动打开交换盒")
	check(await press("和 Bobo 换"),"选伙伴 Bobo")
	var first:=_check_view_layout("首次打开")
	if not first.is_empty():
		check(int(first.view.get("partner_slot"))==1 and int(first.partner.get("_active"))==1,"伙伴先亮出规则选中的左格",[first.view.get("partner_slot"),first.partner.get("_active")])
		check(int(first.view.get("player_slot"))==-1 and int(first.player.get("_active"))==-1,"玩家未选前不亮自己的格")
		check(first.view.get("gesture_partner")==true and first.view.get("gesture_player")==false,"伙伴亮格手势可见")
		_check_context("首次打开",[first.view,_find_label("挑了"),_find_label("你拿哪一格来换？",true)])
	await _shot("first-open")
	check(_has_text("Bobo 挑了 兔耳盒 · 左格"),"界面同步说明伙伴亮格",_labels())
	var camera0:=_camera_snapshot(game)
	var before:Array=_packet_state(sim.days.kitchen)
	var before_entries:Array=sim.days.kitchen.entries.duplicate(true)
	check(await press("用 主格"),"主动挑出自己主格")
	var picked:=_check_view_layout("挑出主格")
	if not picked.is_empty():
		check(int(picked.view.get("player_slot"))==0 and int(picked.player.get("_active"))==0,"玩家挑格有清晰高亮",[picked.view.get("player_slot"),picked.player.get("_active")])
		check(picked.view.get("gesture_player")==true and picked.view.get("gesture_partner")==true,"双方选择指示同时可见")
		_check_context("挑出主格",[picked.view,_find_label("挑了"),_find_label("你拿哪一格来换？",true)])
	await _shot("picked-preview")
	check(_has_text("双方预览"),"显示双方预览")
	check(_camera_report("打开和选择",camera0),"打开和选择不强拉镜头")
	await _check_live_slow_frames("挑出主格",_view())
	var preview_confirm:=_button("确认交换这两格")
	check(preview_confirm!=null,"预览已生成明确确认按钮")
	if preview_confirm!=null:
		await _scroll_button(preview_confirm)
		await _shot("preview-actions")
		check(_visible_fraction(preview_confirm)>=.78,"滚动后确认与取消按钮可触达",[_visible_fraction(preview_confirm),_canvas(preview_confirm)])
		_check_text_layout("预览滚动后")
		await _scroll_view(_view())
		await _shot("preview-returned")
		check(_visible_fraction(_view())>=.8,"滚回后两盒仍在可见区",_visible_fraction(_view()))
		_check_context("滚回后的预览",[_view(),_find_label("挑了"),_find_label("你拿哪一格来换？",true)])
	var token:int=int(sim.days.river.exchange.session.get("token",-1))
	check(sim.save_at(PENDING_FILE),"未确认现场写入磁盘",sim.last_save_result)
	check(FileAccess.file_exists(PENDING_FILE),"未确认磁盘文件存在")
	check(await press("取消交换"),"明确取消按钮可用")
	check(_view()==null,"取消后两盒退场")
	check(sim.days.river.exchange.session.is_empty() and _packet_state(sim.days.kitchen)==before,"取消保持原样")
	check(sim.days.river.exchange.history.is_empty(),"取消不写纪念")
	check(_camera_report("取消",camera0),"取消不强拉镜头")
	check(not sim.days.river.exchange_confirm(sim,token),"取消后旧确认接口无效")
	check(await press("打开交换盒") and await press("和 Bobo 换") and await press("用 主格"),"重新主动选出两格")
	var confirm_button:=_button("确认交换这两格")
	check(confirm_button!=null,"出现明确确认按钮")
	if confirm_button!=null:
		confirm_button.pressed.emit()
		await settle(2)
	check(not sim.days.river.exchange.receipt.is_empty(),"一次确认产生回执")
	check(_has_text("交换好了") and _has_text(Exchange.REACTIONS[1].picnic),"回执沿用获准原稿",_labels())
	check(_has_text("家庭厨房") and _has_text("复做或改良"),"回执说明回家复做路径")
	var done:=_check_view_layout("确认后")
	if not done.is_empty():
		check(done.view.get("phase")=="done" and int(done.view.get("player_slot"))==0 and int(done.view.get("partner_slot"))==1,"确认后原盒亮出换入格",[done.view.get("phase"),done.view.get("player_slot"),done.view.get("partner_slot")])
		check(done.view.get("gesture_player")==true and done.view.get("gesture_partner")==true,"确认回执仍有可见互动结果")
		_check_context("确认回执",[done.view,_find_label("交换好了",true),_find_label("你换给 Bobo："),_find_label("Bobo 换给你："),_find_label(Exchange.REACTIONS[1].picnic)])
	await _shot("receipt")
	var once:Array=_packet_state(sim.days.kitchen)
	var swaps:int=int(sim.days.river.exchange.history["0:1"].swaps)
	if is_instance_valid(confirm_button):confirm_button.pressed.emit()
	await settle(2)
	check(_packet_state(sim.days.kitchen)==once and int(sim.days.river.exchange.history["0:1"].swaps)==swaps,"旧确认按钮重复点击无效")
	check(sim.days.kitchen.entries==before_entries,"真实菜单交换不动配方份数与口味",before_entries)
	check(sim.days.kitchen.packs.any(func(p):return p.id==ids[0] and p.who==1 and p.box=="兔耳盒" and p.slot==1),"玩家菜归属已换")
	check(sim.days.kitchen.packs.any(func(p):return p.id==ids[4] and p.who==0 and p.box=="竹编盒" and p.slot==0),"伙伴菜归属已换")
	check(sim.days.kitchen.packs.any(func(p):return p.id==ids[6] and p.box=="留饭" and p.who==1),"留饭保持原归属")
	check(_camera_report("确认回执",camera0),"确认回执不强拉镜头")
	await _check_live_slow_frames("确认回执",_view())
	check(await press("再换一格",true) and await press("和 Bobo 换") and await press("用 左格"),"回执再换进入新预览")
	check(not sim.days.river.exchange.session.is_empty(),"新预览已有会话")
	var next_preview:=_check_view_layout("回执后换下一格")
	if not next_preview.is_empty():_check_context("回执后换下一格",[next_preview.view,_find_label("挑了"),_find_label("你拿哪一格来换？",true)])
	await _shot("next-slot")
	var close:=ui.book.title_row.get_node("Close") as Button
	close.pressed.emit()
	await settle(3)
	check(ui.page=="" and sim.days.river.exchange.session.is_empty() and _view()==null,"关闭页面清掉未确认会话")
	await _shot("page-closed")
	check(sim.save_at(CONFIRMED_FILE),"已确认交换写入磁盘",sim.last_save_result)
	check(FileAccess.file_exists(CONFIRMED_FILE),"已确认磁盘文件存在")
	close=null
	walk("厨房")
	game.interact()
	check(ui.page=="家庭厨房","回家真实互动打开厨房",ui.page)
	check(await press("手记与饭盒"),"打开厨房手记入口")
	check(await press("手记    ·"),"翻开家庭手记")
	check(await press("胡萝卜花"),"点开交换得到的菜")
	check(await press("取名、画片与复做"),"展开作品与复做")
	var repeat:=_button("复做或改良",true)
	check(repeat!=null,"可见复做或改良路径")
	var before_cook:Array=sim.days.kitchen.entries.duplicate(true)
	if repeat!=null:
		repeat.pressed.emit()
		await settle(2)
	check(ui.kitchen_menu.screen=="料理台" and ui.kitchen_menu.draft==Recipes.recipe("胡萝卜花"),"复做入口带回原配方",[ui.kitchen_menu.screen,ui.kitchen_menu.draft])
	check(sim.days.kitchen.entries==before_cook,"只打开复做路径不扣料不重做")
	game.queue_free()
	await settle(3)
	return ids

func _load_into_new()->void:
	game=Life.instantiate()
	game.music.enabled=false
	game.eve.audio=false
	game.chatter.enabled=false
	root.add_child(game)
	await settle(3)
	game.set_process(false)
	sim=game.sim
	ui=game.ui
	ui.motion_off=true

func _reload_pending(ids:Array)->void:
	await _load_into_new()
	check(sim.read_at(PENDING_FILE),"新场景读回未确认磁盘档",sim.last_save_result)
	var k=sim.days.kitchen
	check(k.packs.any(func(p):return p.id==ids[0] and p.who==0 and p.box=="竹编盒" and p.slot==0),"未确认重读归属不变")
	check(k.packs.any(func(p):return p.id==ids[4] and p.who==1 and p.box=="兔耳盒" and p.slot==1),"未确认重读伙伴格不变")
	check(sim.days.river.exchange.history.is_empty() and sim.days.river.exchange.session.is_empty() and sim.days.river.exchange.receipt.is_empty(),"未确认重读不写历史不复演")
	check(sim.days.river.host==-1,"重读收起旧野餐现场")
	game.queue_free()
	await settle(3)

func _reload_confirmed(ids:Array)->void:
	await _load_into_new()
	check(sim.read_at(CONFIRMED_FILE),"新场景读回已确认磁盘档",sim.last_save_result)
	var k=sim.days.kitchen
	var ex:Exchange=sim.days.river.exchange
	check(k.packs.any(func(p):return p.id==ids[0] and p.who==1 and p.box=="兔耳盒" and p.slot==1),"重读恢复玩家菜新归属")
	check(k.packs.any(func(p):return p.id==ids[4] and p.who==0 and p.box=="竹编盒" and p.slot==0),"重读恢复伙伴菜新归属")
	check(ex.history.size()==1 and int(ex.history["0:1"].swaps)==1 and int(ex.history["0:1"].low_gave.id)==ids[0] and int(ex.history["0:1"].high_gave.id)==ids[4],"重读恢复上次交换纪念",ex.history)
	check(ex.session.is_empty() and ex.receipt.is_empty(),"已确认重读不重复回执")
	check(sim.days.river.set_out(sim,0,0),"重读后重新入席",sim.days.river.error)
	game._update_view()
	ui.render()
	await settle(2)
	game.interact()
	check(ui.page=="河畔时光","重读后从真实入口进入野餐页",ui.page)
	check(await press("打开交换盒") and await press("和 Bobo 换"),"重读后能主动再打开交换盒")
	var all:Array[String]=_labels()
	check(_has_text("上次交换") and _has_text("胡萝卜花"),"界面显示上次交换纪念",all)
	check(_has_text("认出上次换过的菜：胡萝卜花"),"能认出同一伙伴和同一来源的菜",all)
	await press("取消交换")

func _touch(at:Vector2,down:bool,index:=3)->void:
	var e:=InputEventScreenTouch.new()
	e.index=index
	e.position=at
	e.pressed=down
	root.push_input(e,true)

func _visible_in_window(ctrl:Control)->Rect2:
	var sc:=ui.content.get_parent() as ScrollContainer
	return _canvas(ctrl).intersection(_canvas(sc)).intersection(_canvas(ui.panel)).intersection(root.get_visible_rect())

func _scroll_button(b:Button)->Rect2:
	var sc:=ui.content.get_parent() as ScrollContainer
	for i in 8:
		sc.ensure_control_visible(b)
		await settle(3)
		var r:=_canvas(b)
		var vis:=_visible_in_window(b)
		if vis.size.y>=minf(r.size.y*.78,sc.size.y*.75) and vis.size.x>=minf(r.size.x*.7,sc.size.x*.7):return vis
	# 头尾处 ensure 有时停在边缘，按实际差值滚一小段再用真实触控确认。
	var want:=_canvas(b).get_center().y-_canvas(sc).get_center().y
	sc.scroll_vertical=int(sc.scroll_vertical+want)
	await settle(3)
	return _visible_in_window(b)

func touch_button(part:String,exact:=false)->bool:
	var b:=_button(part,exact)
	if not check(b!=null,"窄屏找到 "+part,ui.page):return false
	var vis:Rect2=await _scroll_button(b)
	var point:=vis.get_center()
	if not check(vis.size.x>=minf(b.size.x*.7,_canvas(scroll()).size.x*.7) and root.get_visible_rect().has_point(point),"窄屏按钮可触达 "+part,[vis,_canvas(b),root.get_visible_rect()]):
		return false
	var hit:=[false]
	b.pressed.connect(func():hit[0]=true,CONNECT_ONE_SHOT)
	_touch(point,true)
	await settle(2)
	_touch(point,false)
	await settle(5)
	return check(hit[0],"真实触控点中 "+part)

func scroll()->ScrollContainer:
	return ui.content.get_parent() as ScrollContainer

func _narrow_touch(ids:Array)->void:
	ui.motion_off=true
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(854,480)
	await settle(4)
	ui.rebuild()
	await settle(3)
	check(root.get_visible_rect().size==Vector2(854,480),"窄屏使用 854×480 逻辑画布",root.get_visible_rect().size)
	check(ui.phone,"窄屏保留正式触控布局")
	check(await touch_button("打开交换盒"),"触控打开交换盒")
	check(await touch_button("和 Bobo 换"),"触控选伙伴")
	var first:=_check_view_layout("窄屏打开")
	if not first.is_empty():
		var vr:Rect2=first.rect
		var panel_r:=_canvas(ui.panel)
		check(vr.position.x>=-1. and vr.end.x<=panel_r.end.x+1.,"窄屏两盒不横向溢出",[vr,panel_r])
		var p_rect:=_canvas(first.player as Control)
		var o_rect:=_canvas(first.partner as Control)
		check(p_rect.position.x>=-1. and o_rect.end.x<=vr.end.x+1. and o_rect.position.x>=p_rect.end.x-1.,"窄屏两盒并排清晰可辨",[p_rect,o_rect,vr])
		_check_context("窄屏首次打开",[first.view,_find_label("挑了"),_find_label("你拿哪一格来换？",true)])
	if render_mode and render_tag.ends_with("854x480"):await _shot("narrow-first-open")
	check(await touch_button("用 主格"),"触控挑自己的主格")
	var picked:=_check_view_layout("窄屏挑格")
	if not picked.is_empty():
		_check_context("窄屏挑格",[picked.view,_find_label("挑了"),_find_label("你拿哪一格来换？",true)])
		if render_mode and render_tag.ends_with("854x480"):await _shot("narrow-picked-preview")
		await _scroll_view(picked.view)
		await settle(3)
		var vis:=_visible_in_window(picked.view as Control)
		check(vis.size.x>=minf(picked.rect.size.x*.8,_canvas(scroll()).size.x*.8) and vis.size.y>90.,"滚动后两盒与亮格落在可见区",[vis,picked.rect])
		var narrow_confirm:=_button("确认交换这两格")
		if narrow_confirm!=null:
			await _scroll_button(narrow_confirm)
			_check_text_layout("窄屏预览滚动到操作区")
			if render_mode and render_tag.ends_with("854x480"):await _shot("narrow-preview-actions")
			check(_visible_fraction(narrow_confirm)>=.78,"窄屏滚动后确认按钮完整可触达",[_visible_fraction(narrow_confirm),_canvas(narrow_confirm)])
	check(await touch_button("取消交换"),"触控取消可点")
	check(_view()==null and sim.days.river.exchange.session.is_empty() and int(sim.days.river.exchange.history["0:1"].swaps)==1,"窄屏取消原样退场")
	check(await touch_button("打开交换盒") and await touch_button("和 Bobo 换"),"触控再次打开并选伙伴")
	check(await touch_button("用 左格"),"触控挑左格")
	check(await touch_button("确认交换这两格"),"触控明确确认")
	check(not sim.days.river.exchange.receipt.is_empty() and sim.days.river.exchange.receipt.get("again",false)==true,"触控确认第二回合并沿用再次回应",sim.days.river.exchange.receipt)
	check(int(sim.days.river.exchange.history["0:1"].swaps)==2,"触控确认只记一次",sim.days.river.exchange.history)
	var done:=_check_view_layout("窄屏回执")
	if not done.is_empty():
		check(done.view.get("phase")=="done" and done.view.get("gesture_player")==true,"窄屏回执显示换入结果")
		_check_context("窄屏回执",[done.view,_find_label("交换好了",true),_find_label("你换给 Bobo："),_find_label("Bobo 换给你："),_find_label(Exchange.REACTIONS[1].again)])
	if render_mode and render_tag.ends_with("854x480"):await _shot("narrow-receipt")
	check(await touch_button("收好交换盒"),"触控收好交换盒")
	check(_view()==null and sim.days.river.exchange.receipt.is_empty(),"窄屏收盒退场并清回执")
	if render_mode and render_tag.ends_with("854x480"):await _shot("narrow-dismissed")
	check(sim.days.kitchen.packs.any(func(p):return p.id==ids[1] and p.who==1 and p.box=="兔耳盒" and p.slot==1) \
		and sim.days.kitchen.packs.any(func(p):return p.id==ids[0] and p.who==0 and p.box=="竹编盒" and p.slot==1) \
		and sim.days.kitchen.packs.any(func(p):return p.id==ids[4] and p.who==0 and p.box=="竹编盒" and p.slot==0),"窄屏第二次交换后双方归属正确")
	# 回执上的「再换一格」同样走真实触控，重建后仍能看到新亮格与上下文。
	check(await touch_button("打开交换盒") and await touch_button("和 Bobo 换") and await touch_button("用 右格") and await touch_button("确认交换这两格"),"窄屏第三次真实触控确认")
	check(not sim.days.river.exchange.receipt.is_empty() and int(sim.days.river.exchange.history["0:1"].swaps)==3,"窄屏第三次仅结算一次",sim.days.river.exchange.history)
	if render_mode and render_tag.ends_with("854x480"):await _shot("narrow-receipt-again")
	check(await touch_button("再换一格",true),"触控点中回执的再换一格")
	check(ui.content.find_child("RiverExchangeView",true,false)==null and sim.days.river.exchange.receipt.is_empty(),"再换一格清旧回执等待重选")
	check(await touch_button("和 Bobo 换") and await touch_button("用 主格"),"触控从回执进入下一格预览")
	var following:=_check_view_layout("窄屏回执后换下一格")
	if not following.is_empty():
		_check_context("窄屏回执后换下一格",[following.view,_find_label("挑了"),_find_label("你拿哪一格来换？",true)])
	if render_mode and render_tag.ends_with("854x480"):await _shot("narrow-next-slot")
	check(await touch_button("取消交换"),"触控取消下一格预览")
	check(_view()==null and sim.days.river.exchange.session.is_empty(),"取消下一格预览后退场")

func _scroll_view(view:Control)->void:
	var sc:=ui.content.get_parent() as ScrollContainer
	sc.ensure_control_visible(view)
	await settle(2)

func run()->void:
	_rule_core()
	_cake_slices()
	_taste_after_exchange()
	_invalidations()
	_restore_rules()
	var ids:Array=await _flow_main()
	await _reload_pending(ids)
	await _reload_confirmed(ids)
	await _narrow_touch(ids)
	print("RIVER_EXCHANGE ",checks," checks ",failures," failures")
	if is_instance_valid(game):game.queue_free()
	await settle(2)
	quit(1 if failures>0 else 0)
