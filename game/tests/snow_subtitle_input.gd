extends SceneTree
## 逐字对话真实输入路径。按键、鼠标、触控均走视口，保留默认 UI 与暂停逻辑。
## 见 snow_tale_run.gd，隔离 APPDATA 后传 -- --isolated --free-life。
var faults:=0
var total:=0
var g
var t
var paper

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	var data:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not data.begins_with(base) or "--free-life" not in OS.get_cmdline_user_args():
		quit(2)
		return
	go.call_deferred()

func check(ok:bool,desc:String)->void:
	total+=1
	if not ok:
		faults+=1
		print("FAIL ",desc," | ",t.st.key," ",t.st.line," ",t.action," ",t.talking," ",paper._text_label.visible_characters)

func step(n:=1)->void:
	for j in n:g._process(.04)
	for j in 2:await process_frame

func key(k:Key)->void:
	for on in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=k
		e.pressed=on
		root.push_input(e,true)

func click(c:Control,touch:=false,drag:=false)->void:
	var p:=c.get_global_transform_with_canvas()*(c.size*.5)
	for on in [true,false]:
		var at:Vector2=p if on or not drag else p+Vector2(40.,0.)
		if touch:
			var e:=InputEventScreenTouch.new()
			e.index=0
			e.position=at
			e.pressed=on
			root.push_input(e,true)
		else:
			if on:
				var mv:=InputEventMouseMotion.new()
				mv.position=at
				mv.global_position=at
				root.push_input(mv,true)
			var b:=InputEventMouseButton.new()
			b.button_index=MOUSE_BUTTON_LEFT
			b.position=at
			b.global_position=at
			b.button_mask=MOUSE_BUTTON_MASK_LEFT if on else 0
			b.pressed=on
			root.push_input(b,true)

func input_cut(mode:String)->void:
	match mode:
		"F":key(KEY_F)
		"Enter":key(KEY_ENTER)
		"1":key(KEY_1)
		"触屏":click(paper._text_label,true)
		"按钮":click(paper.primary)
		"正文":click(paper._text_label)

func line_at(n:int)->void:
	t.st.line=n
	t.st.auto_read=false
	t.read()
	await step(3)

func go()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.user_save="user://flow_%s.cfg"%Time.get_ticks_usec()
	g.ui.motion_off=false
	t=g.tale
	paper=t.paper
	t.begin()
	await step(2)
	check(t.action=="hello" and paper.revealing_subtitle(),"开场正在显字")
	click(paper._text_label)
	await step()
	check(t.action=="hello" and not paper.revealing_subtitle(),"点文本只补全开场，保留选择")
	click(paper.primary)
	await step()
	check(t.st.line==1 and t.talking,"点回应确实推进")
	for what in ["按钮","F","1","Enter","正文","触屏"]:
		await line_at(3 if t.st.line!=3 else 4)
		var n:int=t.st.line
		var txt:String=paper._text_label.text
		check(t.talking and paper.revealing_subtitle() and txt==t.current[1],what+" 开始")
		input_cut(what)
		await step()
		check(t.st.line==n and paper._text_label.text==txt and not paper.revealing_subtitle(),what+" 先显示全文")
		input_cut(what)
		check(t.st.line==n,what+" 新句最初 300 毫秒不连跳")
		await step(6)
		input_cut(what)
		await step()
		check(t.st.line==n+1 and paper._text_label.text!=txt,what+" 再点翻一句")
	await line_at(1)
	click(paper._text_label,true,true)
	await step()
	check(t.st.line==1 and paper.revealing_subtitle(),"拖动不快进")
	g.sim.pace=0.
	var vc:int=paper._text_label.visible_characters
	await step(16)
	check(vc==paper._text_label.visible_characters,"暂停不推进")
	g.sim.pace=1.
	t.st.auto_read=true
	t.timer=.02
	key(KEY_F)
	await step(16)
	check(t.st.line==1 and not paper.revealing_subtitle(),"自动阅读补全后仍停留")
	await step(12)
	check(t.st.line==2,"停留结束继续自动读")
	g.chatter.enabled=false
	await line_at(3)
	check(paper.revealing_subtitle(),"关闭拟声仍会逐字显示")
	key(KEY_SPACE)
	await step()
	check(paper.revealing_subtitle() and t.st.auto_read,"切换自动不重置进度")
	g.ui.motion_off=true
	await step()
	check(not paper.revealing_subtitle() and paper._text_label.visible_characters==-1,"少动效显示全文")
	await step(8)
	key(KEY_F)
	await step()
	check(t.st.line==4 and not paper.revealing_subtitle(),"少动效一次翻句")
	g.ui.motion_off=false
	# 咬糖的动作会暂时收起字幕，按键不能跳过尚未出现的第一句。
	t.st.key="candy"
	t.st.line=0
	g.sim.done.tale_cue=t.Book.stamp(t.st)
	await line_at(0)
	check(t.talking and not paper.visible,"咬糖特写暂时收起字幕")
	key(KEY_F)
	await step(14)
	check(t.st.line==0 and paper.revealing_subtitle(),"出字前的按键不跳句")
	key(KEY_ENTER)
	await step()
	check(t.st.line==0 and not paper.revealing_subtitle() and paper.visible,"字幕出现后先补全")
	key(KEY_1)
	check(t.st.line==0,"镜头隐藏字幕的时间不抵消新句保护")
	await step(8)
	key(KEY_1)
	await step()
	check(t.st.line==1,"再按推进下一句")
	t.st.key="end"
	t.complete()
	g.outing.enter(0)
	await step(3)
	var d=g.outing
	check(d.active and d.line==0 and d._subtitle.is_revealing(),"支线首句")
	for mode in ["键盘","按钮","正文","触屏"]:
		var n:int=d.line
		for pass_id in 2:
			if pass_id==1:
				key(KEY_F)
				check(d.line==n,mode+" 出游新句保护")
				await step(6)
			if mode=="键盘":key(KEY_F)
			elif mode=="按钮":click(d.buttons[0])
			else:click(d.words,mode=="触屏")
			await step(2)
			check(d.line==n+pass_id and (pass_id>0 or not d._subtitle.is_revealing()),mode+" 支线第 "+str(pass_id+1)+" 次")
	check(d.choosing() and d.buttons.size()==2,"到选择")
	click(d.words)
	await step(2)
	check(d.choosing() and d.line==4,"点正文不代选")
	if d.choosing():
		click(d.buttons[1])
		await step(2)
		check(not d.choosing() and d.note.outfit==1,"玩家亲自选择")
	d.leave()
	g.queue_free()
	await process_frame
	await process_frame
	print("SUBTITLE_INPUT ",total," checks ",faults," failures")
	quit(1 if faults else 0)
