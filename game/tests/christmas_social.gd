extends SceneTree

## 换装、伙伴互动及其存档联动的独立复核。
## 只运行 home.tscn 的真实脚本，经按键、按钮和点击伙伴驱动，再对照存档文件与重开后的状态。
## 不进入行走和通行模块：自由模式不推进帧、不点地面、不在布置里添置或挪动家具、不保存草稿。
## 存档与照片都放在独立的临时路径，结束时删除。

const Home = preload("res://christmas/home.gd")
const Memory = preload("res://christmas/memory.gd")
const Hearth = preload("res://christmas/hearth.gd")
const Tailor = preload("res://christmas/tailor.gd")
const Cast = preload("res://christmas/cast.gd")
const Fun = preload("res://christmas/festivities.gd")
const FOOD = ["星星饼干","草莓"]
const ENDING = ["一样！再来一次？","你赢啦！","这回让你先选点心。"]
const LINES = ["啪！手心也跟着热起来。","这颗心，刚好够两个人捧。","再跳高一点，就能碰到星星。"]
const GARMENT = ["","帽子","围巾","帽子和围巾"]
const FILES = ["-legacy.cfg","-missing.cfg","-broken.cfg","-mixed.cfg"]

var stage := Home.new()
var checks := 0
var failures := 0
var label := ""
var marks: Array[String] = []
var base := ""
var opened := 0
var opened_failures := 0


func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# 依赖的生产脚本若有编译错误，场景会建不出来。这时直接停，不往下堆连锁失败。
	if stage==null or stage.cast==null or stage.house==null or stage.memory==null:
		print("Christmas Social: 场景没有初始化（home.gd 或其依赖脚本未通过编译），本单未执行")
		quit(2)
		return
	base = "user://christmas-social-%d" % OS.get_process_id()
	stage.save_path = base+".cfg"
	stage.photo_path = base+".png"
	root.add_child(stage)
	stage.set_process(false)
	if stage.mode!="free" or stage.cast.hats.size()!=5 or stage.room.fixtures.size()<5:
		print("Christmas Social: 场景初始化不完整（模式 %s，角色 %d，家具 %d），本单未执行"%[str(stage.mode),stage.cast.hats.size(),stage.room.fixtures.size()])
		quit(2)
		return
	await baseline()
	await wishes_first()
	await dress_matrix()
	await wishes_more()
	await next_models()
	await repeat_wear()
	await tinting()
	await accents()
	await invites()
	await boundaries()
	await together()
	await guessing()
	await furniture()
	await cards()
	await reload()
	await editor()
	await evening()
	await legacy()
	print("Christmas Social: %d checks, %d failed" % [checks,failures])
	var seen := {}
	for line in marks: seen[line] = seen.get(line,0)+1
	for line in seen:
		print("  × %s%s"%[line,"（重复 %d 次）"%seen[line] if seen[line]>1 else ""])
	var leftover: Array = [base+".cfg",base+".png",base+"-none.png"]
	for suffix in FILES: leftover.append(base+suffix)
	for name in leftover:
		if FileAccess.file_exists(name): DirAccess.remove_absolute(name)
	quit(1 if failures else 0)


# ───────────── 记录与驱动 ─────────────

func expect(ok: bool, reason: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	var line := "%s ｜ %s" % [label,reason]
	marks.append(line)
	push_error("SOCIAL "+line)

func focus(text: String) -> void:
	label = text

func open(title: String) -> void:
	opened = checks
	opened_failures = failures
	print("◆ ",title)

func close() -> void:
	print("   %d 项，失败 %d" % [checks-opened,failures-opened_failures])

func tick(seconds := 1.) -> void:
	for n in int(seconds*60.): stage._process(1./60.)

func settle() -> void:
	# 只在互动和回位时推进，回到客厅就停，不走进行走的逐帧逻辑。
	var frames := 0
	while stage.mode!="free" and frames<300:
		stage._process(1./60.)
		frames += 1
	expect(stage.mode=="free","离开互动后回到客厅")

func back() -> void:
	stage.leave()
	settle()

func press(code: int) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	stage._input(event)

func android_back() -> void:
	stage._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)

func find_button(text: String) -> Button:
	for bar in [stage.row,stage.strip,stage.rail,stage.tabs,stage.editor.modes,stage.editor.actions,stage.editor.palette]:
		for c in bar.get_children():
			if c is Button and c.text==text: return c
	return null

func push(text: String) -> void:
	var b := find_button(text)
	expect(b!=null,"界面上有「%s」"%text)
	if b: b.pressed.emit()

func gone(text: String) -> void:
	expect(find_button(text)==null,"界面上没有「%s」"%text)

func click_friend(i: int) -> void:
	# 按游戏自己的命中公式点在伙伴身上，进入它自己的分支，不会落到地面拾取。
	var scale_m: float = 1280./stage.camera.size*Cast.RATIO[i]
	var spot: Vector2 = stage.camera.unproject_position(stage.poses[i])-Vector2(0,.386*scale_m)
	var reach: bool = stage.camera.size>0. and Rect2(Vector2.ZERO,Vector2(1280,800)).has_point(spot)
	expect(reach,"%s 在画面里，可以点到"%Home.NAMES[i])
	if not reach: return
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = spot
	event.global_position = spot
	stage._unhandled_input(event)


# ───────────── 状态与存档 ─────────────

func disk() -> String:
	return FileAccess.get_file_as_string(stage.save_path) if FileAccess.file_exists(stage.save_path) else ""

func saved() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(stage.save_path)
	return cfg

func stamp(name: String) -> int:
	return int(stage.house.stamps.get(name,0))

func bits(look: Array) -> int:
	return int(look[0]!=0)+2*int(look[1]!=0)

func snapshot(h) -> Dictionary:
	var wear := []
	for i in 5: wear.append(h.house.wear[i].duplicate())
	return {"clothes":h.memory._clothes.duplicate(),"worn":h.memory._worn.duplicate(),
		"food":h.memory._food.duplicate(),"lit":h.memory.lit,"wear":wear,
		"dyes":h.house.dyes.duplicate(),"accents":h.house.accents.duplicate(true),
		"favorites":h.house.favorites.duplicate(true),"stamps":h.house.stamps.duplicate(true),
		"rooms":h.house.rooms.duplicate(true),"current":h.house.current,
		"music":h.house.music,"sound":h.house.sound}

func same(a: Variant,b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size()!=b.size(): return false
		for k in a:
			if not b.has(k) or not same(a[k],b[k]): return false
		return true
	if a is Array and b is Array:
		if a.size()!=b.size(): return false
		for i in a.size():
			if not same(a[i],b[i]): return false
		return true
	if a is float or b is float: return is_equal_approx(a,b)
	return a==b

func fresh_home(h) -> bool:
	if h.memory.lit!=true or h.house.rooms.size()!=1 or h.house.current!=0 or not h.house.stamps.is_empty(): return false
	if not h.house.favorites.is_empty(): return false
	for i in 5:
		if h.memory.outfit(i)!=0 or h.memory.last_food(i)!=-1 or h.memory._worn[i]!=0: return false
		if h.house.wear[i]!=Hearth.EMPTY.duplicate() or h.house.accents[i]!=Hearth.SAME.duplicate(): return false
	return true

func spawn(path: String = "") -> void:
	stage = Home.new()
	if path!="": stage.save_path = path
	else: stage.save_path = base+".cfg"
	stage.photo_path = base+"-none.png"
	root.add_child(stage)
	stage.set_process(false)

func reopen() -> void:
	var file := disk()
	var path := stage.save_path
	stage.queue_free()
	await process_frame
	spawn(path)
	expect(disk()==file,"重开不改写存档")

func swap(path: String) -> void:
	stage.queue_free()
	await process_frame
	spawn(path)

func write(path: String, rows: Array, lit: Variant, extra: Dictionary = {}) -> void:
	var cfg := ConfigFile.new()
	if lit!=null: cfg.set_value("room","lit",lit)
	for i in rows.size():
		if rows[i]!=null: cfg.set_value("friends",str(i),rows[i])
	for name in extra: cfg.set_value("home",name,extra[name])
	expect(cfg.save(path)==OK,"写出测试存档 "+path.get_file())


# ───────────── 画面与提示 ─────────────

func dressed(i: int, look: Array, dye: int = -1, tones: Array = []) -> void:
	# 原色下帽子和红围巾沿用旧图层，其余款式与配色交给四个饰物图层；-1 表示随套装主色。
	if dye<0: dye = stage.house.dyes[i]
	if tones.is_empty(): tones = stage.house.accents[i]
	var who: String = Home.NAMES[i]
	var cap: int = dye if tones[0]<0 else tones[0]
	var scarf: int = dye if tones[1]<0 else tones[1]
	expect(stage.cast.hats[i].visible==(look[0]==1),who+" 的圣诞帽图层")
	expect(stage.cast.actors[i].neck.get_node("Scarf").visible==(look[1]==1 and scarf==0),who+" 的红围巾图层")
	expect(stage.cast.colors[i]==cap,who+" 的帽子用第 %d 种配色"%cap)
	for k in 4:
		var layer: Node2D = stage.cast.clothes_layers[i][k]
		var tone: int = dye if tones[k]<0 else tones[k]
		var style: int = 0 if look[k]==1 and (k==0 or (k==1 and scarf==0)) else look[k]
		var ok: bool = layer.visible==(style>0) and layer.style==style and (style==0 or layer.dye==tone)
		expect(ok,"%s 的「%s」应为 %d，画面上是 %d"%[who,Tailor.LABELS[k],style,layer.style])

func only_visible(list: Array) -> void:
	for i in 5:
		expect(stage.cast.sprites[i].visible==(i in list),"%s %s"%[Home.NAMES[i],"留在镜头里" if i in list else "让出镜头"])
	expect(stage.cast.reflection.visible==(stage.mode in ["choose","play","shoot"] and stage.station==2),"镜中倒影只在试穿时出现")

func says(text: String, why: String) -> void:
	# 愿望达成时会插播四秒贺词，此时提示栏被它占住属于正常。
	expect(stage.caption.text==text or stage.note_left>0.,why+"（画面提示："+stage.caption.text+"）")

func says_prefix(text: String, why: String) -> void:
	expect(stage.caption.text.begins_with(text) or stage.note_left>0.,why+"（画面提示："+stage.caption.text+"）")

func greet(i: int) -> void:
	# 记不认识只看「穿过」和「分过」两件事，招呼语里带着上次那一样。
	var known: bool = stage.memory._worn[i]!=0 and stage.memory.last_food(i)!=-1
	var hello: String = stage.memory.greeting(i)
	expect(stage.memory.knows(i)==known,Home.NAMES[i]+" 的认识状态")
	if not known:
		expect(hello=="",Home.NAMES[i]+" 还没打过照应，不招呼")
		return
	var outfit: int = stage.memory.outfit(i)
	expect(hello.begins_with("回来啦！") and hello.contains(FOOD[stage.memory.last_food(i)]),Home.NAMES[i]+" 的招呼记得点心")
	expect(hello.contains("试衣服") if outfit==0 else hello.contains(GARMENT[outfit]),Home.NAMES[i]+" 的招呼记得衣饰")


# ───────────── 各段 ─────────────

func baseline() -> void:
	open("启动基线：五个人、空存档")
	focus("新家")
	expect(stage.mode=="free" and stage.selected==0,"开场在客厅，先选中 Nobi")
	expect(not FileAccess.file_exists(stage.save_path),"启动前没有存档文件")
	expect(fresh_home(stage),"默认亮灯，只有客厅，没有穿戴和回忆")
	expect(stage.fun.page_text(5).contains("房间  1 / 6"),"手帐从零开始")
	stage._hints()
	expect(stage.bubble.visible and stage.bubble.text==Home.INVITE[0] and stage.marker.visible,"没有回忆时显示邀请语")
	expect(not FileAccess.file_exists(stage.save_path),"启动不写存档")
	for i in 5:
		press(KEY_1+i)
		focus("按 %d 选 %s"%[i+1,Home.NAMES[i]])
		expect(stage.selected==i,"选中")
		stage._hints()
		expect(stage.bubble.text==Home.INVITE[i] and stage.marker.visible,"气泡是它的邀请")
	press(KEY_TAB)
	expect(stage.selected==0,"Tab 转回 Nobi")
	expect(not FileAccess.file_exists(stage.save_path),"换人不写存档")
	focus("点伙伴")
	click_friend(2)
	expect(stage.mode=="social" and stage.partner==2 and stage.selected==0,"点 Bibi 进入互动")
	back()
	focus("点自己")
	click_friend(0)
	expect(stage.mode=="choose" and stage.station==Home.SUGGEST[0],"点 Nobi 自己是应邀")
	back()
	expect(not FileAccess.file_exists(stage.save_path),"取消互动不写存档")
	close()

func wishes_first() -> void:
	# 空存档时手帐的四项愿望都没做，「去完成」应把人带到试穿间并配好一套。
	open("手帐「去完成」：第一项是穿搭")
	for i in 5:
		focus(Home.NAMES[i]+" 去完成")
		stage.select_friend(i)
		stage.panel("journal")
		stage._hints()
		expect(stage.mode=="journal" and stage.journal.visible,"打开手帐")
		push(Home.NAMES[i])
		stage._hints()
		expect(stage.journal.text.contains("0/4"),"显示 0/4")
		push("去完成")
		expect(stage.mode=="choose" and stage.station==2 and stage.selected==i,"带到试穿间")
		var legal := true
		for k in 4: legal = legal and stage.trial[k]>=0 and stage.trial[k]<Tailor.STYLES[k].size()
		expect(legal and stage.trial!=Hearth.EMPTY.duplicate() and stage.preview==bits(stage.trial),"预先配好一套合法的搭配")
		push("穿好了")
		expect(stage.house.wear[i]==stage.trial and stage.memory.outfit(i)==bits(stage.trial),"确认后保留")
		expect(stage.house.stars(i)==1 and stamp("wear%d"%i)==1,"第一项愿望记上")
		back()
		stage.panel("journal")
		push(Home.NAMES[i])
		stage._hints()
		expect(stage.journal.text.contains("1/4") and find_button("去完成")!=null,"显示 1/4，还能继续去完成")
		push("返回")
		expect(stage.mode=="free","返回客厅")
	close()

func dress_matrix() -> void:
	open("五人四槽换装矩阵：试穿、取消、确认、全脱")
	for i in 5:
		var wear: Array = stage.house.wear[i].duplicate()
		for k in 4:
			for s in range(1,Tailor.STYLES[k].size()):
				var target: Array = wear.duplicate()
				target[k] = s
				focus("%s 试穿「%s」%s 取消"%[Home.NAMES[i],Tailor.LABELS[k],Tailor.STYLES[k][s]])
				var before := snapshot(stage)
				var file := disk()
				stage.select_friend(i)
				stage.start(2)
				expect(stage.mode=="choose" and stage.station==2 and stage.trial==wear,"进试穿间带出保留的搭配")
				push(Tailor.LABELS[k])
				expect(stage.slot==k,"选中槽位")
				push(Tailor.STYLES[k][s])
				tick(.2)
				expect(stage.trial==target and stage.preview==bits(target),"试穿只改草稿")
				dressed(i,target)
				only_visible([i])
				push("取消")
				settle()
				expect(same(before,snapshot(stage)) and disk()==file,"取消不改变穿戴、记忆和存档")
				dressed(i,stage.house.wear[i])
				focus("%s 试穿「%s」%s 确认"%[Home.NAMES[i],Tailor.LABELS[k],Tailor.STYLES[k][s]])
				stage.select_friend(i)
				stage.start(2)
				push(Tailor.LABELS[k])
				push(Tailor.STYLES[k][s])
				push("穿好了")
				expect(stage.mode=="play","确认后进入点头表演")
				expect(stage.house.wear[i]==target and stage.memory.outfit(i)==bits(target),"确认后保留搭配")
				expect(stamp("wear%d"%i)==int(before.stamps.get("wear%d"%i,0))+1,"记一次穿戴")
				var cfg := saved()
				expect(cfg.get_value("home","looks",[])[i]==target,"存档里的搭配同步")
				expect(cfg.get_value("friends",str(i))==[bits(target),stage.memory._worn[i],stage.memory.last_food(i)],"存档里的帽子围巾记忆同步")
				expect(not FileAccess.file_exists(stage.save_path+".tmp"),"存档不留下临时文件")
				tick(.2)
				dressed(i,target)
				back()
				wear = target
			focus("%s 「%s」全脱"%[Home.NAMES[i],Tailor.LABELS[k]])
			var kept: int = stage.memory._worn[i]
			var count := stamp("wear%d"%i)
			stage.select_friend(i)
			stage.start(2)
			push("全脱下")
			expect(stage.trial==Hearth.EMPTY.duplicate() and stage.preview==0,"全脱下清空四个槽位")
			push("穿好了")
			expect(stage.house.wear[i]==Hearth.EMPTY.duplicate() and stage.memory.outfit(i)==0,"确认后身上没有衣饰")
			expect(stage.memory._worn[i]==kept and stamp("wear%d"%i)==count,"回忆保留，脱下不记次")
			back()
			dressed(i,Hearth.EMPTY.duplicate())
			wear = Hearth.EMPTY.duplicate()
		await process_frame
	close()

func wishes_more() -> void:
	# 穿搭已做，下一项是分星星饼干；Yesbi 顺着三次「去完成」集齐四项。
	open("手帐「去完成」：分食、一起玩与四星")
	for i in 5:
		focus(Home.NAMES[i]+" 去完成")
		stage.select_friend((i+1)%5)
		stage.panel("journal")
		push(Home.NAMES[i])
		push("去完成")
		expect(stage.mode=="choose" and stage.station==3 and stage.selected==i,"带到点心台")
		expect(stage.preview==0 and stage.partner==Memory.PAIRS[i][0],"先补星星饼干")
		push("取消")
		settle()
		expect(stage.house.stars(i)==1,"取消不算完成")
	focus("Yesbi 集齐四项")
	var charms: Node3D = stage.room.charms
	for n in 3:
		stage.select_friend(4)
		stage.panel("journal")
		push(Home.NAMES[4])
		push("去完成")
		if n<2:
			expect(stage.mode=="choose" and stage.station==3 and stage.preview==n,"第 %d 次补第 %d 种点心"%[n+1,n+1])
			push("分一口")
			back()
		else:
			expect(stage.mode=="social","最后补一起玩")
			push("击掌")
			back()
		expect(stage.house.stars(4)==n+2,"愿望 %d / 4"%[n+2])
	expect(stage.note.contains(Home.NAMES[4]+" 的愿望都实现啦") and stage.note_left>0.,"四项集齐时插播贺词")
	expect(stage.house.complete_count()==1 and stage.room.charms!=charms and stage.room.charms.get_child_count()>0,"窗边挂上一颗星")
	stage.panel("journal")
	push(Home.NAMES[4])
	stage._hints()
	expect(stage.journal.text.contains("4/4") and find_button("去完成")==null,"四星后不再有去完成")
	var pairs := 0
	for a in 5:
		for b in 2: pairs += int(stage.house.stamps.has("share%d%d"%[a,b]))
	push("全屋记录")
	stage._hints()
	expect(stage.journal.text.contains("★  1") and stage.journal.text.contains("分食  %d / 10"%pairs),"全屋记录同步")
	push("返回")
	close()

func next_models() -> void:
	open("试穿间换人：确认与撤销")
	# 进入前记下每人的搭配、记忆位和穿戴次数，后面只核对相对变化。
	var worn := []
	var recall := []
	var counts := []
	for i in 5:
		worn.append(stage.house.wear[i].duplicate())
		recall.append([stage.memory.outfit(i),stage.memory._worn[i]])
		counts.append(stamp("wear%d"%i))
	stage.select_friend(0)
	stage.start(2)
	stage.try_style(4)
	push("穿好了")
	tick(.2)
	var want0: Array = worn[0].duplicate()
	want0[0] = 4
	expect(stage.house.wear[0]==want0 and stamp("wear0")==counts[0]+1,"Nobi 先戴上冬青冠")
	var origin: Array = stage.origin.duplicate()
	for who in [1,2,3,4,0]:
		focus("下一位 → %s"%Home.NAMES[who])
		push("下一位")
		expect(stage.selected==who and stage.mode=="choose" and stage.station==2,"换到 %s 继续试穿"%Home.NAMES[who])
		expect(stage.trial==stage.house.wear[who] and stage.dye==stage.house.dyes[who] and stage.accents==stage.house.accents[who],"带出它保留的搭配和配色")
		expect(stage.preview==stage.memory.outfit(who),"记忆位跟着换人")
		expect(stage.origin==origin,"退出时仍回到原来的位置")
		tick(.2)
		expect(stage.cast.reflection.visible and stage.cast.reflection.texture==stage.cast.sprites[who].texture,"镜子里是它")
		only_visible([who])
		expect(find_button("穿好了")!=null and find_button("取消")!=null,"可以确认，也可以取消")
		match who:
			1:
				push(Tailor.STYLES[0][2])
				push("穿好了")
				var want: Array = worn[1].duplicate()
				want[0] = 2
				expect(stage.house.wear[1]==want and stage.memory.outfit(1)==bits(want),"Bobo 确认后戴上小鹿角")
				expect(stage.memory._worn[1]==(bits(want) if bits(want) else recall[1][1]) and stamp("wear1")==counts[1]+1,"记忆位和穿戴次数只变这一次")
				tick(.2)
				dressed(1,want)
			2:
				push(Tailor.STYLES[0][7])
				push("取消")
				settle()
				expect(stage.house.wear[2]==worn[2] and stage.memory.outfit(2)==recall[2][0] and stamp("wear2")==counts[2],"Bibi 换人后取消，什么都不留")
				dressed(2,worn[2])
				stage.select_friend(2)
				stage.start(2)
				push("穿好了")
				expect(stamp("wear2")==counts[2]+int(worn[2]!=Hearth.EMPTY.duplicate()),"原样确认只按搭配是否为空记次")
			3:
				push("穿好了")
				expect(stage.mode=="play","原样确认进入表演")
				press(KEY_ENTER)
				settle()
				expect(stage.selected==3 and stage.house.wear[3]==worn[3],"表演时按回车直接回客厅")
				stage.select_friend(3)
				stage.start(2)
				push(Tailor.LABELS[2])
				push(Tailor.STYLES[2][3])
				var c3 := stamp("wear3")
				push("穿好了")
				var want: Array = worn[3].duplicate()
				want[2] = 3
				expect(stage.house.wear[3]==want and stage.memory.outfit(3)==bits(want),"Banban 换上水手服")
				expect(stage.memory._worn[3]==(bits(want) if bits(want) else recall[3][1]) and stamp("wear3")==c3+1,"只换上衣时帽子围巾记忆不动，穿戴次数加一")
			4:
				push(Tailor.LABELS[3])
				push(Tailor.STYLES[3][4])
				push("穿好了")
				var want: Array = worn[4].duplicate()
				want[3] = 4
				expect(stage.house.wear[4]==want and stage.memory.outfit(4)==bits(want) and stamp("wear4")==counts[4]+1,"Yesbi 戴上双叶结")
			0:
				expect(stage.trial==want0,"转回 Nobi 时他确认的搭配还在")
	back()
	var looks: Array = saved().get_value("home","looks",[])
	var w1: Array = worn[1].duplicate()
	w1[0] = 2
	var w3: Array = worn[3].duplicate()
	w3[2] = 3
	var w4: Array = worn[4].duplicate()
	w4[3] = 4
	expect(looks[0]==want0 and looks[1]==w1 and looks[2]==worn[2] and looks[3]==w3 and looks[4]==w4,"换人后的搭配逐个写入存档")
	close()

func repeat_wear() -> void:
	open("重复穿脱")
	focus("先脱干净")
	stage.select_friend(0)
	stage.start(2)
	push("全脱下")
	push("穿好了")
	back()
	expect(stage.house.wear[0]==Hearth.EMPTY.duplicate(),"Nobi 从没有衣饰开始")
	var count := stamp("wear0")
	for round in 3:
		focus("Nobi 第 %d 轮穿上"%[round+1])
		stage.select_friend(0)
		stage.start(2)
		press(KEY_LEFT)
		expect(stage.trial[0]==1 and stage.preview==1,"左方向键戴上圣诞帽")
		press(KEY_RIGHT)
		expect(stage.trial[1]==1 and stage.preview==3,"右方向键围上围巾")
		press(KEY_RIGHT)
		expect(stage.trial[1]==0 and stage.preview==1,"再按一次取下")
		press(KEY_RIGHT)
		expect(stage.trial[1]==1 and stage.preview==3,"第三次又围上")
		push("穿好了")
		expect(stage.mode=="play" and stage.house.wear[0]==[1,1,0,0] and stage.memory.outfit(0)==3 and stage.memory._worn[0]==3,"确认后帽子和围巾都在")
		expect(stamp("wear0")==count+round+1,"每次穿上都记一次")
		back()
		dressed(0,[1,1,0,0])
		focus("Nobi 第 %d 轮脱下"%[round+1])
		stage.select_friend(0)
		stage.start(2)
		expect(stage.trial==[1,1,0,0],"再进来带着上一套")
		push("全脱下")
		expect(stage.trial==Hearth.EMPTY.duplicate() and stage.preview==0,"全脱下清空草稿")
		push("穿好了")
		expect(stage.house.wear[0]==Hearth.EMPTY.duplicate() and stage.memory.outfit(0)==0,"确认后身上没有衣饰")
		expect(stage.memory._worn[0]==3 and stamp("wear0")==count+round+1,"回忆留着，脱下不记次")
		back()
		dressed(0,Hearth.EMPTY.duplicate())
	focus("原样确认")
	stage.select_friend(0)
	stage.start(2)
	press(KEY_LEFT)
	push("穿好了")
	back()
	var before := snapshot(stage)
	stage.select_friend(0)
	stage.start(2)
	push("穿好了")
	expect(stage.house.wear[0]==before.wear[0] and stage.memory._clothes==before.clothes and stage.memory._worn==before.worn,"原样确认不改变穿戴")
	expect(stamp("wear0")==int(before.stamps.get("wear0",0))+1,"只多记一次")
	back()
	focus("搭一套")
	stage.select_friend(3)
	stage.start(2)
	var first: Array = []
	var start_id: int = stage.set_id
	for n in 9:
		push("搭一套")
		var trial: Array = stage.trial.duplicate()
		var legal := true
		for k in 4: legal = legal and trial[k]>=0 and trial[k]<Tailor.STYLES[k].size()
		expect(legal,"第 %d 套预设 %s 在四个槽位的款式范围内"%[n%8+1,str(trial)])
		expect(stage.set_id==start_id+n+1,"预设序号前进")
		if n==0: first = trial
		if n==8: expect(trial==first,"八套之后回到第一套")
		push("穿好了")
		expect(stage.house.wear[3]==trial and stage.memory.outfit(3)==bits(trial),"预设整套保留")
		back()
		if n<8:
			stage.select_friend(3)
			stage.start(2)
	back()
	close()

func tinting() -> void:
	open("换装配色：试穿、取消、确认")
	for i in 5:
		for dye in [1,2,3]:
			focus("%s 配色 %s"%[Home.NAMES[i],Tailor.COLORS[dye]])
			var kept: int = stage.house.dyes[i]
			var count := stamp("wear%d"%i)
			stage.select_friend(i)
			stage.start(2)
			expect(stage.dye==kept,"进试穿间带出保留的配色")
			for n in 4:
				push("配色 · "+Tailor.COLORS[stage.dye])
			expect(stage.dye==kept,"配色按钮转一圈回到原色")
			push("取消")
			settle()
			expect(stage.house.dyes[i]==kept and stage.cast.colors[i]==kept,"取消不保留配色")
			stage.select_friend(i)
			stage.start(2)
			for n in 4:
				if stage.dye==dye: break
				push("配色 · "+Tailor.COLORS[stage.dye])
			expect(stage.dye==dye and find_button("配色 · "+Tailor.COLORS[dye])!=null,"选到"+Tailor.COLORS[dye])
			var target: Array = stage.house.wear[i].duplicate()
			for k in 4:
				push(Tailor.LABELS[k])
				for s in [1,Tailor.STYLES[k].size()-1]:
					push(Tailor.STYLES[k][s])
					target[k] = s
					tick(.1)
					dressed(i,target,dye)
			push("全脱下")
			tick(.1)
			dressed(i,Hearth.EMPTY.duplicate(),dye)
			push("穿好了")
			expect(stage.house.dyes[i]==dye and stage.house.wear[i]==Hearth.EMPTY.duplicate(),"确认后只留下配色")
			expect(stamp("wear%d"%i)==count,"空搭配不记次")
			expect(saved().get_value("home","dyes",[])[i]==dye,"配色写进存档")
			tick(.1)
			dressed(i,Hearth.EMPTY.duplicate(),dye)
			back()
			dressed(i,stage.house.wear[i])
		await process_frame
	close()

func accents() -> void:
	open("单件换色、统一配色与我的衣橱")
	# 单件换色从套装主色的下一位数起，先把 Nobi 的主色定回原色，后面的数值才好写死。
	focus("主色定回原色")
	stage.select_friend(0)
	stage.start(2)
	for n in 4:
		if stage.dye==0: break
		push("配色 · "+Tailor.COLORS[stage.dye])
	expect(stage.dye==0,"选到原色")
	push("穿好了")
	back()
	expect(stage.house.dyes[0]==0 and stage.house.accents[0]==Hearth.SAME.duplicate(),"原色已确认，单件配色仍是随套装")
	focus("单件换色后取消")
	var before := snapshot(stage)
	var file := disk()
	stage.select_friend(0)
	stage.start(2)
	expect(stage.accents==stage.house.accents[0],"进试穿间带出保留的单件配色")
	push(Tailor.LABELS[0])
	push(Tailor.STYLES[0][3])
	push("帽子换色")
	expect(stage.accents==[1,-1,-1,-1],"帽子单独换成海盐色")
	tick(.1)
	dressed(0,[3,0,0,0],0,[1,-1,-1,-1])
	back()
	expect(stage.house.accents[0]==Hearth.SAME.duplicate() and same(snapshot(stage),before) and disk()==file,"取消后单件配色、衣饰和存档都不变")
	dressed(0,stage.house.wear[0])
	focus("空槽位不能换色")
	stage.select_friend(0)
	stage.start(2)
	push(Tailor.LABELS[0])
	push("帽子换色")
	expect(stage.accents==Hearth.SAME.duplicate() and stage.note.contains("先挑一件"),"空槽位换色只给提示")
	focus("换色循环与统一配色")
	push(Tailor.STYLES[0][3])
	for n in 4:
		push("帽子换色")
	expect(stage.accents==Hearth.SAME.duplicate(),"换色四次回到随套装")
	for n in 2:
		push("帽子换色")
	expect(stage.accents==[2,-1,-1,-1],"再换两次到莓果色")
	push(Tailor.LABELS[2])
	push(Tailor.STYLES[2][2])
	push("上衣换色")
	expect(stage.accents==[2,-1,1,-1],"上衣单独换色")
	tick(.1)
	dressed(0,[3,0,2,0],0,[2,-1,1,-1])
	push("统一配色")
	expect(stage.accents==Hearth.SAME.duplicate(),"统一配色清掉单件配色")
	tick(.1)
	dressed(0,[3,0,2,0],0)
	push(Tailor.LABELS[0])
	push("帽子换色")
	push("穿好了")
	expect(stage.house.accents[0]==[1,-1,-1,-1] and saved().get_value("home","accents",[])[0]==[1,-1,-1,-1],"确认后单件配色写入存档")
	back()
	dressed(0,stage.house.wear[0])
	focus("收藏这套")
	var worn0: Array = stage.house.wear[0].duplicate()
	stage.select_friend(0)
	stage.start(2)
	push("全脱下")
	push("收藏这套")
	expect(stage.house.favorites.is_empty() and stage.note.contains("先挑一件"),"空搭配不能收藏")
	push(Tailor.LABELS[0])
	push(Tailor.STYLES[0][5])
	push("帽子换色")
	push(Tailor.LABELS[3])
	push(Tailor.STYLES[3][2])
	var look: Array = stage.trial.duplicate()
	var tones: Array = stage.accents.duplicate()
	var tone_set: int = stage.dye
	push("收藏这套")
	expect(stage.house.favorites.size()==1 and stage.house.favorites[0]==[look,tone_set,tones],"存进衣橱")
	expect(saved().get_value("home","favorites",[])[0]==[look,tone_set,tones],"衣橱写入存档")
	expect(find_button("取消收藏")!=null,"按钮变成取消收藏")
	push("取消")
	settle()
	expect(stage.house.favorites.size()==1 and stage.house.wear[0]==worn0,"取消试穿后衣橱还在，身上不变")
	focus("别的伙伴试穿衣橱里的搭配")
	stage.select_friend(1)
	stage.start(2)
	push("我的衣橱")
	expect(stage.closet and find_button("搭配 1")!=null,"打开衣橱")
	push("搭配 1")
	expect(stage.trial==look and stage.dye==tone_set and stage.accents==tones and not stage.closet,"取出搭配")
	tick(.1)
	dressed(1,look,tone_set,tones)
	push("穿好了")
	expect(stage.house.wear[1]==look and stage.house.accents[1]==tones and stage.house.dyes[1]==tone_set,"Bobo 穿上衣橱里的搭配")
	back()
	dressed(1,stage.house.wear[1])
	focus("取消收藏")
	stage.select_friend(2)
	stage.start(2)
	push("我的衣橱")
	push("搭配 1")
	push("取消收藏")
	expect(stage.house.favorites.is_empty() and stage.trial==look and not stage.closet,"移出衣橱，试穿草稿还在")
	push("穿好了")
	expect(stage.house.wear[2]==look,"身上的衣服保留")
	back()
	stage.select_friend(2)
	stage.start(2)
	push("我的衣橱")
	expect(not stage.closet and stage.note.contains("收藏这套"),"空衣橱打不开")
	push("取消")
	settle()
	focus("衣橱最多六套")
	stage.select_friend(3)
	stage.start(2)
	var plan := [[0,1],[0,2],[0,3],[1,1],[1,2],[2,1],[2,2]]
	for n in plan.size():
		push(Tailor.LABELS[plan[n][0]])
		push(Tailor.STYLES[plan[n][0]][plan[n][1]])
		push("收藏这套")
		if n<6: expect(stage.house.favorites.size()==n+1,"衣橱里第 %d 套"%[n+1])
	expect(stage.house.favorites.size()==6 and stage.note.contains("衣橱已满"),"第七套装不进")
	push("我的衣橱")
	expect(find_button("搭配 6")!=null and find_button("搭配 7")==null,"衣橱只列六套")
	push("收起衣橱")
	expect(not stage.closet,"收起衣橱")
	back()
	close()

func invites() -> void:
	open("邀约与分食")
	for i in 5:
		var place: int = Home.SUGGEST[i]
		focus("%s 应邀去%s"%[Home.NAMES[i],Home.STATIONS[place]])
		var before := snapshot(stage)
		var file := disk()
		stage.select_friend(i)
		stage.invite()
		expect(stage.mode=="choose" and stage.station==place,"应邀落点")
		match i:
			0: expect(stage.trial[1]!=0,"Nobi 的邀请带一条围巾")
			2: expect(not stage.light,"Bibi 的邀请先熄灯")
			4: expect(stage.preview==1,"Yesbi 挑好了草莓")
		back()
		expect(same(before,snapshot(stage)) and disk()==file,"取消不改变任何状态")
		stage.select_friend(i)
		stage.invite()
		tick(.05)
		push(["","就这样","穿好了","分一口","拍照并保存"][place])
		match i:
			0:
				expect(stage.house.wear[0]==stage.trial and stage.memory.outfit(0)==bits(stage.trial),"Nobi 的围巾穿上")
			1,4:
				var food: int = 0 if i==1 else 1
				expect(stage.memory.last_food(i)==food and stage.partner==Memory.PAIRS[i][food],"分食配对")
				tick(.05)
				says(Home.SHARE[i][food],"分食对白")
				expect(stamp("share%d%d"%[i,food])==int(before.stamps.get("share%d%d"%[i,food],0))+1,"记一次分食")
			2:
				expect(not stage.memory.lit and saved().get_value("room","lit",true)==false,"熄灯存档")
			3:
				expect(stage.mode=="shoot","合影进入快门")
		back()
		expect(stage.mode=="free","回到客厅")
	focus("Nobi 两种点心轮着分")
	var s0 := stamp("share00")
	var s1 := stamp("share01")
	for n in 3:
		var food: int = [0,1,1][n]
		var name := "share0%d"%food
		var count := stamp(name)
		stage.select_friend(0)
		stage.start(3)
		tick(.05)
		says(Home.NAMES[0]+" 想和 "+Home.NAMES[Memory.PAIRS[0][stage.preview]]+" 分一份"+FOOD[stage.preview]+"。","分食提示写明伙伴和点心")
		push(FOOD[food])
		push("分一口")
		stage.confirm()
		expect(stage.memory.last_food(0)==food and stage.partner==Memory.PAIRS[0][food],"只记最后一种点心")
		expect(stamp(name)==count+1,"连按两次确认只记一次")
		back()
	expect(stamp("share00")==s0+1 and stamp("share01")==s1+2,"两种点心的次数各自累计（星星 %d→%d，草莓 %d→%d）"%[s0,stamp("share00"),s1,stamp("share01")])
	focus("进门招呼")
	for i in 5:
		greet(i)
		stage.select_friend(i)
		stage._hints()
		var hello: String = stage.memory.greeting(i)
		expect(stage.bubble.text==(hello if hello!="" else Home.INVITE[i]),Home.NAMES[i]+" 的气泡")
	stage.select_friend(2)
	stage.start(1)
	expect(not stage.light,"再开树灯时带出上次的熄灯")
	push("亮灯")
	tick(.05)
	expect(stage.light,"亮灯只是草稿")
	says("喜欢哪一种灯光？","灯光提示")
	push("取消")
	settle()
	expect(not stage.memory.lit,"取消亮灯后仍然熄着")
	close()

func boundaries() -> void:
	open("入口守卫、沙发换伙伴、出门回家")
	focus("非自由模式的入口不生效")
	stage.select_friend(0)
	stage.start(3)
	expect(stage.mode=="choose" and stage.station==3 and stage.preview==0,"进点心台先选星星饼干")
	stage.start(2)
	expect(stage.station==3 and stage.mode=="choose","点心台前不能再开试穿间")
	stage.select_friend(4)
	expect(stage.selected==0,"互动中不能换人")
	stage.social()
	expect(stage.mode=="choose" and stage.partner==Memory.PAIRS[0][0],"互动中不能再找伙伴")
	stage.visit(0)
	expect(stage.station==3,"互动中不能点家具")
	var count := stamp("share00")
	stage.confirm()
	expect(stamp("share00")==count+1 and stage.mode=="play","确认生效一次")
	stage.confirm()
	expect(stamp("share00")==count+1 and stage.mode=="play","再按确认不重复记次")
	press(KEY_ESCAPE)
	stage.select_friend(2)
	expect(stage.selected==0,"回位途中不能换人")
	stage.confirm()
	expect(stage.mode=="return" and stamp("share00")==count+1,"回位途中确认无效")
	settle()
	focus("沙发换伙伴")
	stage.select_friend(0)
	stage.start(0)
	var seen := []
	for n in 4:
		push("换个伙伴")
		seen.append(stage.partner)
	expect(seen==[2,3,4,1] and stage.partner==1,"沙发前按顺序换四个人，不和自己配对")
	var sofa := stamp("sofa")
	push("靠在一起")
	tick(.05)
	expect(stage.mode=="play" and stamp("sofa")==sofa+1,"靠在一起")
	says(Home.SOFA[0],"沙发对白")
	back()
	focus("出门与回家")
	press(KEY_ESCAPE)
	expect(stage.mode=="choose" and stage.station==5,"自由模式按返回键是出门确认")
	press(KEY_ESCAPE)
	settle()
	expect(stage.mode=="free","取消出门留在客厅")
	android_back()
	expect(stage.mode=="choose" and stage.station==5,"安卓返回键同样是出门确认")
	push("回到门外")
	expect(stage.mode=="title","到门外")
	press(KEY_ESCAPE)
	expect(stage.mode=="title","门外按返回键不关游戏")
	push("再回家")
	expect(stage.mode=="free" and stage.points[stage.selected]==stage.house.entry(stage.house.area()),"回家站在门口")
	press(KEY_ENTER)
	expect(stage.mode=="free","回客厅后按确认键没有副作用")
	press(KEY_ESCAPE)
	press(KEY_ENTER)
	expect(stage.mode=="title","出门确认时按确认键是出门")
	press(KEY_ENTER)
	expect(stage.mode=="free","门外按确认键回家")
	close()

func together() -> void:
	open("伙伴互动：击掌、送颗心、一起跳")
	for i in 5:
		var other: int = (i+1)%5
		focus("%s 找 %s"%[Home.NAMES[i],Home.NAMES[other]])
		var count := stamp("pal%d"%i)
		stage.select_friend(i)
		stage.social()
		expect(stage.mode=="social" and stage.partner==other and stage.fun.kind==-1 and stage.fun.act==-1,"进入互动")
		expect(stage.poses[i].x<stage.poses[other].x and is_equal_approx(stage.poses[i].z,stage.poses[other].z),"两人面对面")
		tick(.5)
		only_visible([i,other])
		says("%s 和 %s   ·   想一起做什么？"%[Home.NAMES[i],Home.NAMES[other]],"提示语")
		expect(find_button("换成 "+Home.NAMES[other]+" 操作")!=null and find_button("换个伙伴")!=null,"可以换操作的人，也可以换伙伴")
		for act in 3:
			push(Fun.SOCIAL[act])
			tick(.3)
			expect(stage.fun.act==act and stage.fun.step==0 and stage.fun.result==LINES[act],"选择"+Fun.SOCIAL[act])
			says(LINES[act],"结果提示")
			expect(stage.fun.clip(i)==["clap","heart","cheer"][act] and stage.fun.clip(other)==stage.fun.clip(i),"两个人的动作")
			expect(stamp("pal%d"%i)==count+act+1,"记一次一起玩")
			expect(int(saved().get_value("home","moments",{}).get("pal%d"%i,0))==count+act+1,"存档同步")
			if act==0: expect(stage.poses[i].x>stage.fun.center.x-.37 and stage.poses[other].x<stage.fun.center.x+.37,"击掌时靠近")
			if act==2: expect(stage.poses[i].y>.1 and stage.poses[other].y>.1,"一起跳时离地")
		push("猜拳")
		expect(stage.fun.step==1 and stage.fun.result=="一、二、三，一起出！" and stamp("pal%d"%i)==count+3,"猜拳先不出手，不记次")
		for m in Fun.MOVES: expect(find_button(m)!=null,"可以出"+m)
		expect(find_button("其他动作")!=null,"可以先不出")
		push("其他动作")
		expect(stage.fun.step==0 and stage.fun.act==-1 and stage.fun.result=="" and stamp("pal%d"%i)==count+3,"出拳前可以收回")
		var seen := []
		for n in 4:
			push("换个伙伴")
			seen.append(stage.partner)
			expect(stage.partner!=i and not seen.slice(0,-1).has(stage.partner),"换个伙伴不重复也不选自己")
			expect(is_equal_approx(stage.poses[stage.partner].x,stage.fun.center.x+.37),"新伙伴站到右边")
		expect(seen==[(i+2)%5,(i+3)%5,(i+4)%5,(i+1)%5],"按顺序轮换")
		stage._hints()
		says_prefix(Home.NAMES[i]+" 和 "+Home.NAMES[seen[-1]],"提示语跟着换伙伴")
		push("换成 "+Home.NAMES[stage.partner]+" 操作")
		expect(stage.mode=="free" and stage.selected==seen[-1],"换成伙伴操作")
		expect(stamp("pal%d"%i)==count+3,"离开不记次")
		focus("%s 互动中离开"%Home.NAMES[i])
		stage.select_friend(i)
		stage.social()
		var poses: Array = stage.origin.duplicate()
		push("击掌")
		tick(.2)
		press(KEY_ESCAPE)
		expect(stage.mode=="free" and stage.poses==poses,"返回键离开互动，各回原位")
		stage.social()
		android_back()
		expect(stage.mode=="free","安卓返回键离开互动")
		stage.social()
		press(KEY_ENTER)
		expect(stage.mode=="free","确认键离开互动")
		stage.social(3)
		expect(stage.partner==(3 if i!=3 else 4),"点某位伙伴时和它配对")
		back()
		await process_frame
	close()

func guessing() -> void:
	open("猜拳边界")
	stage.select_friend(4)
	stage.social(0)
	expect(stage.partner==0,"Yesbi 和 Nobi 猜拳")
	var count := stamp("pal4")
	var bad := 0
	var spread := [[0,0,0],[0,0,0],[0,0,0]]
	seed(20261219)
	for pick in 3:
		for n in 150:
			push("猜拳")
			push(Fun.MOVES[pick])
			var text: String = stage.fun.result
			var other := -1
			for m in 3:
				if text.begins_with("%s 出%s，%s 出%s。"%[Home.NAMES[4],Fun.MOVES[pick],Home.NAMES[0],Fun.MOVES[m]]): other = m
			if other<0 or stage.fun.step!=0 or not text.ends_with(ENDING[posmod(pick-other,3)]): bad += 1
			else: spread[pick][posmod(pick-other,3)] += 1
		expect(spread[pick][0]>0 and spread[pick][1]>0 and spread[pick][2]>0,"出%s时赢、输、平都能遇到"%Fun.MOVES[pick])
	expect(bad==0,"450 次出拳的结果都写明双方和胜负")
	expect(stamp("pal4")==count+450,"每次出拳只记一次")
	print("   出拳结果分布（平 / 赢 / 输）：%s" % [str(spread)])
	focus("同一随机种子")
	push("猜拳")
	seed(4311)
	var predicted := randi_range(0,2)
	seed(4311)
	push(Fun.MOVES[1])
	expect(stage.fun.result.begins_with("%s 出%s，%s 出%s。"%[Home.NAMES[4],Fun.MOVES[1],Home.NAMES[0],Fun.MOVES[predicted]]),"对方出拳取自随机数")
	expect(stage.fun.clip(4)=="wonder" and stage.fun.clip(0)=="wonder","出拳后两人都在想")
	focus("出拳前换伙伴")
	push("猜拳")
	push("换个伙伴")
	var who: int = stage.partner
	expect(stage.fun.result=="" and find_button("剪刀")!=null,"换伙伴后仍可以出拳")
	push(Fun.MOVES[2])
	expect(stage.fun.result.contains(Home.NAMES[who]+" 出"),"结果写的是新伙伴")
	expect(stamp("pal4")==count+452,"换伙伴不记次，出拳记一次")
	focus("出拳前换成伙伴操作")
	push("猜拳")
	var next: int = stage.partner
	push("换成 "+Home.NAMES[next]+" 操作")
	expect(stage.mode=="free" and stage.selected==next and stamp("pal4")==count+452,"离开不记次")
	focus("出拳前离开")
	stage.select_friend(4)
	stage.social(0)
	push("猜拳")
	press(KEY_ESCAPE)
	expect(stage.mode=="free" and stamp("pal4")==count+452,"返回键离开不记次")
	stage.social(0)
	push("猜拳")
	android_back()
	expect(stage.mode=="free" and stamp("pal4")==count+452,"安卓返回键离开不记次")
	await process_frame
	close()

func furnish(id: int, kinds: Array) -> void:
	var data: Dictionary = stage.house.create(id)
	data.size = 2
	for kind in kinds:
		var index: int = data.items.size()
		var piece: Dictionary = stage.house.piece(kind,Vector2.ZERO)
		data.items.append(piece)
		var placed := false
		for row in 4:
			for col in 4:
				piece.at = Vector2(1.7+col*2.9,1.6+row*2.2)
				if stage.house.error(data,index)=="":
					placed = true
					break
			if placed: break
		expect(placed,"%s 里放得下%s"%[Hearth.NAMES[id],Hearth.CATALOG[kind][0]])
	expect(stage.house.valid(data,id),Hearth.NAMES[id]+" 的布置合法")
	stage.house.rooms[id] = data

func find_kind(kind: int) -> int:
	for index in stage.house.area().items.size():
		if stage.house.area().items[index].kind==kind: return index
	return -1

func furniture() -> void:
	open("家具活动与家当存档")
	focus("文案对照")
	for kind in stage.fun.ACTIONS:
		for other in Hearth.CATALOG.size():
			if other!=kind and Hearth.CATALOG[other][0] in stage.fun.ACTIONS[kind][2]:
				expect(false,"「%s」的互动结果写成了「%s」：%s"%[Hearth.CATALOG[kind][0],Hearth.CATALOG[other][0],stage.fun.ACTIONS[kind][2]])
	furnish(1,range(5,15))
	furnish(2,range(15,25))
	furnish(3,range(25,35))
	for id in [1,2,3]:
		stage.panel("rooms")
		expect(stage.mode=="rooms","打开房间面板")
		push(Hearth.NAMES[id])
		focus("住进"+Hearth.NAMES[id])
		expect(stage.mode=="free" and stage.house.current==id,"进入"+Hearth.NAMES[id])
		expect(saved().get_value("home","inside",0)==id,"当前房间写进存档")
		for index in stage.house.area().items.size():
			var o: Dictionary = stage.house.area().items[index]
			var kind: int = o.kind
			var who: int = index%5
			focus("%s · %s"%[Hearth.NAMES[id],Hearth.CATALOG[kind][0]])
			stage.select_friend(who)
			stage.visit(index)
			tick(.5)
			expect(stage.mode=="visit" and stage.fun.kind==kind and stage.fun.index==index and stage.partner==(who+1)%5,"点家具进入活动，伙伴跟在身边")
			only_visible([who,(who+1)%5])
			expect(stage.poses[who].x<stage.poses[(who+1)%5].x,"操作的人在左，伙伴在右")
			var clamped: Vector2 = o.at.clamp(Vector2(2.13,1.04),stage.span-Vector2(2.13,1.36))
			expect(stage.room.fixtures[index].position.is_equal_approx(Vector3(clamped.x,0,clamped.y)),"家具推近")
			if kind in [9,14]:
				back()
				continue
			says_prefix(Hearth.CATALOG[kind][0],"提示语写着家具名")
			var was: bool = o.on
			var tone: int = o.tone
			var count := stamp("use%d"%kind)
			if kind==13 and not o.on: gone("试戴礼物")
			push(stage.fun.ACTIONS[kind][int(o.on)])
			tick(.05)
			expect(o.on==not was,"开关翻转")
			var want: String = stage.fun.STORIES[count%3] if kind==8 else stage.fun.ACTIONS[kind][2 if o.on else 3]
			expect(stage.fun.result==want,"结果文案")
			says(stage.fun.result,"提示与结果一致")
			expect(stamp("use%d"%kind)==count+1,"记一次使用")
			var stored: Dictionary = saved().get_value("home","rooms",{})[id].items[index]
			expect(stored.on==o.on and stored.tone==o.tone,"存档同步")
			if kind in [15,22,30,34]: expect(o.tone==(tone+1)%4,"换配色")
			if kind==6: expect(stage.house.music==o.on,"唱片机开关就是音乐开关")
			if kind==13: expect(find_button("试戴礼物")!=null,"拆开后可以试戴礼物")
			push(stage.fun.ACTIONS[kind][int(o.on)])
			expect(o.on==was,"再按一次还原")
			if kind in [15,22,30,34]: expect(o.tone==(tone+2)%4,"配色跟着换了两次")
			back()
			expect(stage.room.fixtures[index].visible and stage.room.fixtures[index].position==Vector3(o.at.x,0,o.at.y),"离开后家具回到原位")
			expect(stage.poses==stage.origin,"离开后两人回原位")
		if id==1:
			await oven(find_kind(9))
			await piano(find_kind(14))
			await gift(find_kind(13))
	focus("从别的房间去合影")
	expect(stage.house.current==3 and stage.house.rooms.size()==4,"三间房都住进去了")
	stage.start(4)
	expect(stage.house.current==0 and stage.mode=="choose" and stage.station==4,"合影把大家带回客厅")
	expect(saved().get_value("home","inside",0)==0,"回客厅也写进存档")
	push("取消")
	settle()
	expect(stage.mode=="free" and stage.house.current==0,"取消后留在客厅")
	stage.visit(3)
	expect(stage.mode=="choose" and stage.station==3,"客厅的点心台")
	back()
	close()

func oven(index: int) -> void:
	focus("小烤箱：烤一盘、分一块、中途离开")
	stage.select_friend(0)
	var pal := stamp("pal0")
	stage.visit(index)
	tick(.05)
	says("先选一种面团。","烤箱第一步提示")
	push(stage.fun.FOOD[1]+"面团")
	push("草莓")
	expect(stage.fun.step==2 and stage.house.area().items[index].on,"入炉")
	expect(is_instance_valid(stage.fun.progress_bar) and stage.fun.progress_bar.is_inside_tree(),"炉温条出现")
	tick(.55)
	expect(absf(stage.fun.meter-.5)<=.15,"出炉时机落在金黄区间")
	push("现在出炉")
	expect(stage.fun.step==3 and stage.fun.result.contains("金黄酥脆") and stage.fun.result.contains(stage.fun.FOOD[1]+"草莓"),"金黄饼干")
	expect(stamp("golden")==1 and stamp("perfect4")==1 and stamp("recipe4")==1,"记配方和金黄")
	push("分给 "+Home.NAMES[1])
	expect(stage.fun.step==4 and stamp("pal0")==pal+1,"分饼干也算一起玩")
	push("再烤一盘")
	expect(stage.fun.step==0,"再烤一盘回到第一步")
	push(stage.fun.FOOD[0]+"面团")
	push("杏仁")
	tick(2.4)
	push("现在出炉")
	expect(stage.fun.result.contains("松松软软") and stamp("golden")==1 and stamp("recipe0")==1,"烤过头不是金黄")
	push("再烤一盘")
	push("配方册")
	tick(.05)
	expect(stage.fun.step==5 and stage.journal.visible and stage.journal.text.contains("雪夜饼干店"),"配方册列出出炉记录")
	push("挑面团")
	expect(stage.fun.step==0,"从配方册回到第一步")
	back()
	await process_frame
	expect(not is_instance_valid(stage.fun.progress_bar),"炉温条收起")
	focus("烤到一半离开")
	stage.visit(index)
	push(stage.fun.FOOD[2]+"面团")
	push("巧克力")
	expect(stage.fun.step==2 and stage.house.area().items[index].on,"再次入炉")
	back()
	expect(not stage.house.area().items[index].on,"烤到一半离开会关炉")
	focus("出炉后换伙伴再分")
	stage.visit(index)
	push(stage.fun.FOOD[0]+"面团")
	push("杏仁")
	tick(.55)
	push("现在出炉")
	push("换个伙伴")
	var who: int = stage.partner
	expect(who==2 and find_button("分给 "+Home.NAMES[who])!=null,"换伙伴后分给新伙伴")
	push("分给 "+Home.NAMES[who])
	expect(stage.fun.step==4 and stamp("pal0")==pal+2,"分给新伙伴也记次")
	back()

func piano(index: int) -> void:
	focus("小钢琴：接旋律")
	stage.select_friend(2)
	var melody := stamp("melody")
	stage.visit(index)
	tick(.05)
	says("听一段，再把旋律接下去。","钢琴提示")
	push("接旋律")
	expect(stage.fun.step==1 and stage.fun.phrase.size()==3,"第一段三拍")
	tick(2.8)
	expect(stage.fun.step==2,"听完轮到玩家")
	var wrong: int = (stage.fun.phrase[0]+1)%4
	push(stage.fun.NOTES[wrong])
	expect(stage.fun.result=="差一点！从第一拍再试一次。" and stage.fun.last_note==0,"弹错从头再来")
	for round in 3:
		for n in stage.fun.phrase.size():
			push(stage.fun.NOTES[stage.fun.phrase[n]])
		expect(stage.fun.step==4 and stamp("melody")==melody+round+1,"接上第 %d 段"%[round+1])
		if round<2:
			push("下一段")
			tick(stage.fun.phrase.size()*.83+.2)
			expect(stage.fun.step==2,"第 %d 段听完"%[round+2])
	expect(stage.fun.phrase.size()==5 and stage.fun.result=="合奏完成，大家鼓起了掌！","三段合奏完成")
	push("再来一轮")
	expect(stage.fun.phrase.size()==3 and stage.fun.round_no==0,"再来一轮从头数")
	tick(2.8)
	expect(stage.fun.step==2,"新一轮听完轮到玩家")
	for n in stage.fun.phrase.size():
		push(stage.fun.NOTES[stage.fun.phrase[n]])
	expect(stage.fun.step==4 and stamp("melody")==melody+4 and stage.fun.result=="接上啦！  1 / 3","新一轮接上后重新计段")
	push("自由弹奏")
	expect(stage.fun.step==3,"自由弹奏")
	push(stage.fun.NOTES[2])
	expect(stage.fun.played==2 and stamp("melody")==melody+4,"自由弹奏不记次")
	back()

func gift(index: int) -> void:
	for i in 5:
		focus("%s 试戴礼物"%Home.NAMES[i])
		stage.select_friend(i)
		stage.visit(index)
		var o: Dictionary = stage.house.area().items[index]
		if not o.on: push("拆开")
		var count := stamp("wear%d"%i)
		push("试戴礼物")
		var slot: int = 0 if i<2 else 3
		expect(stage.house.wear[i][slot]==[3,2,2,1,4][i],"礼物落到「%s」槽"%Tailor.LABELS[slot])
		expect(stage.memory.outfit(i)==bits(stage.house.wear[i]),"记忆位与礼物一致")
		expect(stamp("wear%d"%i)==count+1 and stage.fun.result.contains(stage.fun.GIFT[i]),"记一次穿戴")
		expect(saved().get_value("home","looks",[])[i]==stage.house.wear[i],"礼物存档")
		tick(.05)
		dressed(i,stage.house.wear[i])
		back()

func cards() -> void:
	open("翻礼物")
	focus("按牌面成对翻开")
	stage.select_friend(2)
	var pal := stamp("pal2")
	var games := stamp("cards")
	stage.play_cards()
	expect(stage.mode=="cards" and stage.cards.visible and stage.cards.found.is_empty(),"进入翻礼物")
	var deck: Array = stage.cards.deck
	var pairs := 0
	for symbol in stage.cards.SYMBOLS:
		var pair := []
		for n in 12:
			if deck[n]==symbol: pair.append(n)
		stage.cards.press(pair[0])
		expect(stage.cards.turned.size()==1,"翻开第一张")
		stage.cards.press(pair[0])
		expect(stage.cards.turned.size()==1,"同一张不重复计")
		stage.cards.press(pair[1])
		pairs += 1
		expect(stage.cards.found.size()==pairs*2 and stage.cards.attempts==pairs,"配成一对")
	expect(stage.cards.found.size()==12 and stage.cards.attempts==6,"六轮全部配对")
	expect(stamp("best")==6 and stamp("cards")==games+1 and stamp("pal2")==pal+1,"记一次翻礼物和最佳轮数")
	expect(int(saved().get_value("home","moments",{}).get("best",0))==6,"存档同步")
	stage.cards.press(0)
	expect(stage.cards.found.size()==12 and stage.cards.turned.is_empty(),"已配对的再点无变化")
	push("再来一局")
	expect(stage.cards.found.is_empty() and stage.cards.attempts==0,"再来一局重新洗牌")
	var wrong := -1
	for n in 12:
		if stage.cards.deck[n]!=stage.cards.deck[0]:
			wrong = n
			break
	stage.cards.press(0)
	stage.cards.press(wrong)
	expect(stage.cards.attempts==1 and stage.cards.turned.size()==2,"翻错算一轮，两张留给你看")
	stage.cards.press(0)
	expect(stage.cards.turned.size()==1 and stage.cards.attempts==1,"第三下先把前两张翻回去")
	push("返回")
	expect(stage.mode=="free","返回客厅")
	expect(stamp("best")==6,"没完成的一局不改最佳")
	focus("互动中翻礼物")
	stage.select_friend(2)
	stage.social()
	push("击掌")
	push("翻礼物")
	expect(stage.mode=="cards","互动中也能翻礼物")
	push("返回")
	expect(stage.mode=="social" and stage.fun.act==0 and stage.partner==3,"回到原来的互动")
	back()
	close()

func reload() -> void:
	open("重新加载")
	var before := snapshot(stage)
	var file := disk()
	var pages := []
	for p in 6: pages.append(stage.fun.page_text(p))
	var stars := []
	for i in 5: stars.append(stage.house.stars(i))
	await reopen()
	focus("关掉重开")
	expect(same(snapshot(stage),before),"重开后穿戴、配色、记忆、灯光、房间、印记和声音与关闭前一致")
	expect(disk()==file,"重开不改写存档")
	for p in 6: expect(stage.fun.page_text(p)==pages[p],"手帐第 %d 页一致"%p)
	for i in 5: expect(stage.house.stars(i)==stars[i],Home.NAMES[i]+" 的愿望星数一致")
	expect(stage.room.charms!=null and stage.room.charms.get_child_count()>0,"重开后窗边的星还挂着")
	for i in 5: dressed(i,stage.house.wear[i])
	stage.select_friend(3)
	stage.start(2)
	expect(stage.trial==before.wear[3] and stage.dye==before.dyes[3] and stage.accents==before.accents[3],"试穿间带出重开前的搭配和配色")
	back()
	stage.select_friend(1)
	stage.invite()
	push("分一口")
	back()
	expect(stage.memory.last_food(1)==0,"重开后仍能分食")
	for i in 5: greet(i)
	close()

func editor() -> void:
	# 只走不碰通行校验的路径：换墙纸挂件地板、撤销重做、房间大小菜单、各级放弃。
	open("布置草稿：撤销、重做与放弃（不添置、不挪动、不保存）")
	var file := disk()
	stage.select_friend(0)
	var kept: Dictionary = stage.house.area().duplicate(true)
	stage.decorate()
	expect(stage.mode=="decorate" and stage.editor.visible and not stage.cast.visible,"进入布置")
	expect(same(stage.editor.draft,kept) and disk()==file,"草稿从现有房间开始，不写存档")
	focus("换墙纸、挂件、地板")
	for pair in [["墙纸","wall"],["挂件","trim"],["地板","floor"]]:
		push(pair[0])
		expect(stage.editor.draft[pair[1]]==(kept[pair[1]]+1)%4 and stage.house.area()[pair[1]]==kept[pair[1]],pair[0]+"只改草稿")
	push("撤销")
	push("撤销")
	push("撤销")
	expect(same(stage.editor.draft,kept) and stage.editor.future.size()==3,"三次撤销回到原样")
	push("重做")
	expect(stage.editor.draft.wall==(kept.wall+1)%4 and stage.editor.future.size()==2,"重做换回墙纸")
	push("撤销")
	focus("房间大小菜单")
	push("房间大小")
	expect(stage.editor.resize_menu and find_button("完成")!=null,"打开尺寸菜单")
	push("12 × 9 米")
	expect(stage.editor.draft.size==2 and stage.editor.draft.items.size()==kept.items.size(),"客厅扩到 12 × 9 米")
	push("完成")
	expect(not stage.editor.resize_menu and stage.house.area().size==kept.size,"尺寸菜单的完成只收起菜单，现有房间不变")
	push("撤销")
	expect(stage.editor.draft.size==kept.size,"撤销扩建")
	push("重做")
	expect(stage.editor.draft.size==2,"重做扩建")
	push("撤销")
	push("房间大小")
	push("返回")
	expect(not stage.editor.resize_menu,"尺寸菜单的返回只收起菜单")
	expect(stage.mode=="decorate" and stage.editor.visible,"仍在布置里")
	focus("顶层「放弃」")
	push("放弃")
	expect(stage.mode=="free" and not stage.editor.visible and stage.cast.visible,"放弃离开布置")
	expect(same(stage.house.area(),kept) and disk()==file,"放弃后现有房间和存档不变")
	focus("Esc 与安卓返回键也能放弃")
	stage.decorate()
	press(KEY_ESCAPE)
	expect(stage.mode=="free","Esc 放弃布置")
	stage.decorate()
	android_back()
	expect(stage.mode=="free","安卓返回键放弃布置")
	focus("放弃新房间")
	stage.panel("rooms")
	push("＋ "+Hearth.NAMES[4])
	expect(stage.mode=="decorate" and stage.house.current==4 and stage.house.rooms.size()==5,"新房间先进布置")
	android_back()
	expect(stage.mode=="free" and stage.house.current==0 and not stage.house.rooms.has(4),"放弃新房间会收走它")
	expect(disk()==file,"放弃不写存档")
	close()

func evening() -> void:
	open("首夜选客厅（用临时存档路径）")
	stage.first_evening()
	expect(stage.mode=="welcome" and stage.welcome.visible,"首夜先选客厅")
	expect(find_button("宽敞客厅  ·  12 × 9 米")!=null and find_button("小客厅  ·  8 × 6 米")!=null and find_button("自己布置")!=null,"三个选项")
	push("自己布置")
	expect(stage.mode=="decorate" and stage.editor.resize_menu,"自己布置先进尺寸菜单")
	push("返回")
	push("放弃")
	expect(stage.mode=="free","从自己布置退回")
	stage.first_evening()
	press(KEY_ESCAPE)
	expect(stage.mode=="free","首夜按返回键住小客厅")
	var rooms: int = stage.house.rooms.size()
	stage.first_evening()
	push("小客厅  ·  8 × 6 米")
	expect(stage.mode=="free" and stage.house.rooms.size()==rooms and stage.house.current==0,"住进小客厅")
	close()

func legacy() -> void:
	open("旧存档迁移与重新加载")
	var rows := [[3,3,0],[1,2,1],[0,2,0],[2,3,1],[0,0,-1]]
	var old := base+"-legacy.cfg"
	var missing := base+"-missing.cfg"
	var broken := base+"-broken.cfg"
	var mixed := base+"-mixed.cfg"
	for path in [old,missing,broken,mixed]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	write(old,rows,false)
	await swap(old)
	focus("上一版格式的存档")
	var text := FileAccess.get_file_as_string(old)
	expect(stage.mode=="free" and not stage.welcome.visible,"老玩家带旧存档直接回家")
	expect(stage.memory.lit==false,"旧存档的熄灯带过来")
	for i in 5:
		expect(stage.memory.outfit(i)==rows[i][0] and stage.memory._worn[i]==rows[i][1] and stage.memory.last_food(i)==rows[i][2],Home.NAMES[i]+" 的衣饰、回忆和点心都在")
		expect(stage.house.wear[i]==[rows[i][0]&1,(rows[i][0]>>1)&1,0,0],Home.NAMES[i]+" 的旧帽子围巾落在前两个槽位")
		greet(i)
	expect(stage.house.rooms.size()==1 and stage.house.current==0 and stage.house.stamps.is_empty() and stage.house.music and stage.house.sound,"房间、印记和声音取默认值")
	expect(stage.house.dyes==[0,0,0,0,0],"配色默认原色")
	expect(stage.house.accents[0]==Hearth.SAME.duplicate() and stage.house.favorites.is_empty(),"单件配色与衣橱取默认值")
	expect(FileAccess.get_file_as_string(old)==text,"读档时不回写")
	expect(stage.picture==null,"照片文件不存在时没有照片")
	focus("旧帽子在试穿间里")
	stage.select_friend(0)
	stage.start(2)
	tick(.2)
	expect(stage.trial==[1,1,0,0] and stage.preview==3,"带出旧帽子和围巾")
	dressed(0,[1,1,0,0])
	back()
	focus("进门招呼")
	for i in 5:
		stage.select_friend(i)
		stage._hints()
		var hello: String = stage.memory.greeting(i)
		expect(stage.bubble.text==(hello if hello!="" else Home.INVITE[i]),Home.NAMES[i]+" 的气泡")
	focus("迁移后做一件事再重开")
	var before := snapshot(stage)
	stage.select_friend(4)
	stage.invite()
	push("分一口")
	back()
	var cfg := saved()
	expect(cfg.has_section("home") and cfg.get_value("room","lit",true)==false,"存档升级成新格式，熄灯还在")
	expect(cfg.get_value("friends","4")==[0,0,1] and cfg.get_value("home","looks",[])==before.wear,"没动过的衣饰原样搬过去")
	before.food[4] = 1
	before.stamps["share41"] = 1
	await reopen()
	expect(same(snapshot(stage),before),"迁移后重开，状态一致")
	await swap(missing)
	focus("没有存档")
	expect(fresh_home(stage) and not FileAccess.file_exists(missing),"没有存档就是新家")
	write(broken,[[3,3,0],[1,2,1],[9,0,0],[2,3,1],[0,0,-1]],false)
	await swap(broken)
	focus("有一行损坏")
	expect(fresh_home(stage),"有一行损坏时整份退回默认值")
	expect(stage.memory.lit,"损坏存档里的熄灯也不采用")
	stage.select_friend(0)
	stage.start(2)
	press(KEY_LEFT)
	push("穿好了")
	back()
	cfg = saved()
	expect(cfg.get_value("friends","0")==[1,1,-1] and cfg.has_section("home"),"下一次保存把坏档写成好档")
	await reopen()
	expect(stage.memory.outfit(0)==1 and stage.memory._worn[0]==1,"重开后读到新写的值")
	focus("新格式里夹杂无效内容")
	var good: Dictionary = stage.house.create(1)
	good.items.append(stage.house.piece(5,Vector2(3,2)))
	var bad_room := {"size":0,"floor":0,"wall":0,"items":[{"kind":3,"at":Vector2(2,2),"turn":0,"tone":0,"on":false}]}
	write(mixed,[[3,1,0],[0,0,-1],[0,0,-1],[0,0,-1],[0,0,-1]],true,{"rooms":{1:good,2:bad_room},
		"looks":[[9,0,0,0],[1,2,3,4],[0,0,0,0],[0,0,0,0],[0,0,0,0]],"dyes":[7,2,0,0,0],
		"accents":[[1,-1,-1,-1],[9,0,0,0],[-1,-1,-1,-1],[-1,-1,-1,-1],[-1,-1,-1,-1]],
		"favorites":[[[2,0,0,0],1,[3,-1,-1,-1]],"junk"],
		"moments":{"a":-5,"b":"x","c":7},"music":false,"sound":false,"inside":2})
	await swap(mixed)
	expect(stage.house.rooms.size()==2 and stage.house.rooms.has(1) and not stage.house.rooms.has(2),"无效的房间被丢掉，其余保留")
	expect(stage.house.current==0 and same(stage.house.area(),stage.house.rooms[0]),"指向无效房间时回到客厅")
	expect(stage.house.wear[0]==[1,1,0,0] and stage.house.wear[1]==[1,2,3,4],"越界的搭配行退回旧帽子围巾")
	expect(stage.house.dyes==[0,2,0,0,0],"越界的配色退回原色")
	expect(stage.house.accents[0]==[1,-1,-1,-1] and stage.house.accents[1]==Hearth.SAME.duplicate(),"越界的单件配色退回随套装")
	expect(stage.house.favorites==[[[2,0,0,0],1,[3,-1,-1,-1]]],"衣橱里格式不对的条目被跳过")
	expect(stage.house.stamps=={"a":0,"c":7},"印记只留非负整数")
	expect(not stage.house.music and not stage.house.sound,"声音开关保留")
	before = snapshot(stage)
	stage.select_friend(0)
	stage.invite()
	push("穿好了")
	back()
	before.stamps["wear0"] = 1
	before.worn[0] = 3
	await reopen()
	expect(same(snapshot(stage),before),"夹杂无效内容的存档保存一次后重开，状态一致")
	expect(same(stage.house.rooms[1],good),"有效的房间原样保留")
	close()
