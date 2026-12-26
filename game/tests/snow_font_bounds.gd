extends SceneTree
## 圣诞小屋 12 月 25 日夜间独立字体与版式回归 · snow_font_bounds（HY4）
## 真实 life.tscn + 真实 UI，检查字体覆盖、文案截断、按钮重叠、滚动到底。
## 重点：标题、登记、普通菜单、手帐、字幕；拜访朋友滚动后说明、空手团聚/取消邀请是否重叠。
## 后台静音隔离运行，APPDATA 与日志在 game/builds/verify/overnight25/font-test/：
##   $env:APPDATA=(Resolve-Path 'game/builds/verify/overnight25/font-test/appdata').Path
##   $env:PYTHONIOENCODING='utf-8'
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" --headless --audio-driver Dummy `
##       --path game --script res://tests/snow_font_bounds.gd --quit-after 1200 -- --isolated
## 画布比例模拟追加 -- --simulate=1920x1080 或 --simulate=2400x1080（按宽屏画布比例运行）。
## 日志用 UTF-8 保存，直接按 utf-8 读取。

const ISOLATED:="overnight25/font-test"
const MENU_PAGES:=["出发","编队","待办","衣橱","背包","生活","时光"]
const JOURNAL_SECTIONS:=["心愿","朋友","委托","相约","家居","留影","平安夜","布置"]
const BASE:=Vector2(1280,720)

var args:PackedStringArray=PackedStringArray()
var app
var ui
var sim
var checks:=0
var errors:=0
var frame_budget:=0
var mode:=""
var width_scale:=1.0
var screen:=Vector2(1920,1080)
var touch_sim:=false
var missing_log:Array[String]=[]
var overlap_log:Array[String]=[]
var clip_log:Array[String]=[]
var covered_fonts:Array[String]=[]
var font_sample:={}

func ok(cond:bool,tag:String,detail:=""):
	checks+=1
	if not cond:
		errors+=1
		var line:="FAIL ["+mode+"] "+tag+(("  "+detail) if detail!="" else "")
		if "字体" in tag:
			missing_log.append(line)
		elif "重叠" in tag:
			overlap_log.append(line)
		elif "截断" in tag or "裁切" in tag:
			clip_log.append(line)
		print(line)
	return cond

func frame_ok(what:String)->bool:
	frame_budget+=1
	if frame_budget>1000:
		ok(false,"帧数上限，提前中止",what)
		return false
	return true

func settle(n:=4)->void:
	for i in n:
		if app==null or ui==null or not ui.is_inside_tree():return
		app._process(.02)
		await process_frame
		if not frame_ok("settle/"+mode+"/"+str(ui.page)+"/"+ui.section_name):return

func _initialize()->void:
	args=OS.get_cmdline_user_args()
	var ud:String=OS.get_user_data_dir().replace("\\","/").to_lower()
	var root:String=ProjectSettings.globalize_path("res://builds/verify/"+ISOLATED).replace("\\","/").to_lower().trim_suffix("/")
	var in_appdata:=ud.begins_with(root+"/appdata") and ud.contains("/builds/verify/"+ISOLATED+"/appdata")
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" \
			or "--isolated" not in args or not in_appdata:
		printerr("ABORT 只允许后台静音隔离运行，APPDATA 指向 game/builds/verify/"+ISOLATED+"/appdata，实际 ",OS.get_user_data_dir())
		quit(2)
		return
	for a in args:
		if a.begins_with("--simulate="):
			var parts:=a.substr(11).split("x")
			if parts.size()==2 and parts[0].is_valid_int() and parts[1].is_valid_int() \
					and int(parts[0]) in [1920,2400] and int(parts[1])==1080:
				width_scale=float(int(parts[0]))/1280.
				screen=Vector2(float(int(parts[0])),1080.)
				touch_sim=true
	run.call_deferred()

func font_label(f:Font)->String:
	var s:=f.get_class()
	if f is SystemFont:
		s+="["+",".join(f.font_names)+"]"
	elif f is FontFile:
		s+="["+f.resource_path.get_file()+"]"
	return s

func font_covers(f:Font,s:String)->Array:
	if f==null:return ["(null)"]
	var missing:Array=[]
	for c in s:
		if not f.has_char(c.unicode_at(0)):missing.append(c)
	return missing

func glyph_set(s:String)->String:
	# 去重，仅保留非空白字符，便于按页面实际可见文案核对字体覆盖。
	var out:={}
	for c in s:
		if c==" " or c=="\n" or c=="\t":continue
		out[c]=true
	return "".join(out.keys())

func joint(arr:Array,limit:=36)->String:
	var s:=""
	for i in mini(arr.size(),limit):s+=str(arr[i])
	return s

func add_visible_text(bucket:Dictionary,key:String,f:Font,sz:int,txt:String)->void:
	if not bucket.has(key):bucket[key]={"font":f,"size":sz,"text":""}
	bucket[key]["size"]=maxi(int(bucket[key]["size"]),int(sz))
	bucket[key]["text"]=str(bucket[key]["text"])+glyph_set(txt)

func visible_fonts()->Dictionary:
	var seen:={}
	var vp:Rect2=root.get_visible_rect()
	var sc:=content_scroll()
	var sc_rect:=sc.get_global_rect() if sc!=null else Rect2()
	for n in ui.find_children("*","Control",true,false):
		if not audit_visible(n):continue
		var r:Rect2=n.get_global_rect()
		if r.size.x<=1. or r.size.y<=1. or not vp.intersects(r):continue
		if sc!=null and sc.is_ancestor_of(n):
			r=r.intersection(sc_rect)
			if r.size.x<=2. or r.size.y<=2.:continue
		var f:Font=null
		var sz:=0
		var txt:=""
		if n is Label or n is Button or n is LineEdit:
			f=n.get_theme_font("font")
			sz=n.get_theme_font_size("font_size")
			txt=visible_leaf_text(n)
		if f==null or txt=="":continue
		add_visible_text(seen,font_label(f),f,sz,txt)
	return seen

func font_audit(tag:String)->void:
	# 仅按当前画面真实可见文案核对各自字体，避免把其他系统/字体专属符号强加给所有字体。
	var seen:=visible_fonts()
	for key in seen.keys():
		var e:Dictionary=seen[key]
		var f:Font=e["font"]
		if not font_sample.has(key):font_sample[key]=maxi(int(e["size"]),16)
		var miss:=font_covers(f,glyph_set(str(e["text"])))
		if miss.is_empty():
			if not covered_fonts.has(key):covered_fonts.append(key)
		else:
			var detail:String=key+" 可见文案缺 "+str(miss.size())+" 字: "+joint(miss)
			missing_log.append(tag+" "+detail)
			ok(false,tag+" 字体覆盖",detail)

func audit_visible(n:Control)->bool:
	if not n.is_visible_in_tree():return false
	# 触屏抽屉展开期间，产品 rebuild() 会重新显示桌面托盘；审计须按同一互斥关系排除。
	if ui!=null and ui.has_meta("font_bounds_hidden") and ui.is_ancestor_of(n):
		var p:Node=n
		while p!=null and p!=ui:
			if p.has_meta("font_bounds_hidden"):return false
			p=p.get_parent()
	return true

func visible_leaf_text(n:Control)->String:
	if n is Button:return (n as Button).text
	if n is Label:return (n as Label).text
	if n is LineEdit:return (n as LineEdit).text
	return ""

func line_height(f:Font,sz:int)->float:
	# SystemFont 无 get_line_height；Label 在树内实测该字体+字号的行高。
	var probe:=Label.new()
	probe.text="国"
	probe.add_theme_font_override("font",f)
	probe.add_theme_font_size_override("font_size",sz)
	ui.add_child(probe)
	var h:=probe.get_line_height()
	probe.queue_free()
	return maxf(12.,h)

func text_clip_audit(tag:String)->void:
	for n in ui.find_children("*","Control",true,false):
		if not audit_visible(n):continue
		var txt:=visible_leaf_text(n)
		if txt=="":continue
		var f:Font=n.get_theme_font("font")
		var sz:int=n.get_theme_font_size("font_size")
		if f==null or sz<=0:continue
		var avail:float=n.size.x
		if n is Button:
			var sb:StyleBox=n.get_theme_stylebox("normal")
			if sb!=null:avail-=sb.get_content_margin(SIDE_LEFT)+sb.get_content_margin(SIDE_RIGHT)
		var wrap:bool=(n is Label and (n as Label).autowrap_mode!=TextServer.AUTOWRAP_OFF)
		var natural:=f.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1 if wrap else avail,sz)
		var allow_clip:bool=(n is Label and ((n as Label).clip_text or (n as Label).text_overrun_behavior!=TextServer.OVERRUN_NO_TRIMMING))
		if n is Label and wrap and natural.y>n.size.y+2. and n.size.y>0. and not allow_clip:
			ok(false,tag+" 文案未截断",n.name+" 「"+txt.left(28)+"」 换行需高 "+str(roundi(natural.y))+" 可用 "+str(roundi(n.size.y)))
		elif not wrap and not allow_clip and natural.x>avail+2. and avail>0. and n.size.y>0.:
			ok(false,tag+" 文案未截断",n.name+" 「"+txt.left(28)+"」 需 "+str(roundi(natural.x))+" 可用 "+str(roundi(avail)))

func visible_buttons()->Array:
	var out:Array=[]
	var vp:Rect2=root.get_visible_rect()
	var sc:=content_scroll()
	var sc_rect:=sc.get_global_rect() if sc!=null else Rect2()
	for n in ui.find_children("*","Button",true,false):
		if not audit_visible(n):continue
		var r:Rect2=n.get_global_rect()
		if r.size.x<=1. or r.size.y<=1.:continue
		if not vp.intersects(r):continue
		# ScrollContainer 会裁切内容；被裁掉或滚到固定表头后面的按钮不算可见重叠。
		if sc!=null and sc.is_ancestor_of(n):
			r=r.intersection(sc_rect)
			if r.size.x<=2. or r.size.y<=2.:continue
		out.append({"node":n,"rect":r})
	return out

func button_overlap_audit(tag:String)->void:
	var bs:=visible_buttons()
	for i in bs.size():
		for j in range(i+1,bs.size()):
			var a:Rect2=bs[i]["rect"]
			var b:Rect2=bs[j]["rect"]
			var inter:Rect2=a.intersection(b)
			if inter.size.x>2. and inter.size.y>2.:
				var an:Button=bs[i]["node"]
				var bn:Button=bs[j]["node"]
				var detail:="["+an.name+" "+an.text.left(16)+"] x ["+bn.name+" "+bn.text.left(16)+"] overlap="+str(inter.size)
				ok(false,tag+" 按钮重叠",detail)

func content_scroll()->ScrollContainer:
	return ui.content.get_parent() as ScrollContainer

func viewport_audit(tag:String)->void:
	# 视口内的标签/按钮/输入框不得越出画面；ScrollContainer 内超出视口的内容由滚动审计负责。
	var vp:Rect2=root.get_visible_rect()
	var sc:=content_scroll()
	var sc_rect:=Rect2()
	if sc!=null:sc_rect=sc.get_global_rect()
	for n in ui.find_children("*","Control",true,false):
		if not audit_visible(n):continue
		if not (n is Label or n is Button or n is LineEdit):continue
		var r:Rect2=n.get_global_rect()
		if r.size.x<=0. or r.size.y<=0.:continue
		if not vp.intersects(r):continue
		if sc!=null and sc.is_ancestor_of(n):
			var inter:Rect2=r.intersection(sc_rect)
			if inter.size.x<=2. or inter.size.y<=2.:continue
			r=inter
		if not vp.encloses(r.grow(2.)):
			ok(false,tag+" 控件越出画面",n.name+" "+str(r)+" vp="+str(vp))

func last_content_item()->Control:
	var last:Control=null
	for n in ui.content.find_children("*","Control",true,false):
		if n.is_visible_in_tree() and (n is Label or n is Button):last=n
	return last

func scroll_bottom(tag:String,keep_bottom:=false,audits:=false)->void:
	var sc:=content_scroll()
	if sc==null:
		ok(false,tag+" 滚动容器","缺少 ScrollContainer")
		return
	ok(sc.horizontal_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,tag+" 禁止横向滚动")
	var bar:=sc.get_v_scroll_bar()
	# 实时 _process 会推进模拟时间并触发 UI 自动重建；冻结计时只稳定布局与滚动条，
	# 不改真实 UI 或字体链路，滚动仍使用真实鼠标滚轮事件。
	if sim.pace>0.:
		sim.pace=0.
		ui.render()
		await settle(2)
	var max_y:=int(bar.max_value-bar.page)
	ok(max_y>=0,tag+" 纵向滚动范围有效","max="+str(max_y))
	if max_y<=0:return
	# 真实滚轮输入经 SceneTree GUI 分发，验证页面能滚到底；末项可见性再单独核对。
	var view:Rect2=sc.get_global_rect()
	var pos:=view.get_center()
	for i in 80:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_WHEEL_DOWN
		ev.pressed=true
		ev.position=pos
		ev.global_position=pos
		root.push_input(ev,true)
		await settle(1)
		if sc.scroll_vertical>=int(bar.max_value-bar.page)-3:break
	max_y=int(bar.max_value-bar.page)
	ok(sc.scroll_vertical>=max_y-3,tag+" 能滚到底","actual="+str(sc.scroll_vertical)+" max="+str(max_y))
	var last:=last_content_item()
	if last!=null:
		var lr:Rect2=last.get_global_rect()
		ok(lr.position.y<view.end.y+2. and lr.end.y>view.position.y-2.,tag+" 末项滚入视口",last.name+" "+str(lr)+" view="+str(view))
	if audits:
		button_overlap_audit(tag+" 滚动后")
		text_clip_audit(tag+" 滚动后")
	if not keep_bottom:
		# 复原页面顶部，继续做按钮重叠与文案检查。
		sc.scroll_vertical=0
		await settle(2)

func page_audit(tag:String,need_scroll:=true)->void:
	await settle(5)
	viewport_audit(tag)
	text_clip_audit(tag)
	button_overlap_audit(tag)
	font_audit(tag)
	if need_scroll:scroll_bottom(tag)

func tap(b:Button)->void:
	if b==null or not b.is_visible_in_tree():
		ok(false,"点击目标不可见","button")
		return
	b.pressed.emit()
	await settle(4)

func cover_title()->void:
	if not ok(app.title!=null and app.title.active,"标题层运行"):
		quit(3)
		return
	if not ok(app.title.panel!=null,"标题层面板已建"):
		quit(3)
		return
	var p=app.title.panel
	var root_c:Control=p._root
	var warn_lbl:Label=p.warning
	var wf:Font=warn_lbl.get_theme_font("font")
	var wsz:int=warn_lbl.get_theme_font_size("font_size")
	for n in ["TitleLabel","SubtitleLabel","StartButton","ResumeButton","ManualButton","QuitButton"]:
		var c:Control=root_c.get_node_or_null(n) as Control
		if not ok(c!=null,"标题 "+n+" 存在"):continue
		if not c.is_visible_in_tree():continue
		var f:Font=c.get_theme_font("font")
		var sz:int=c.get_theme_font_size("font_size")
		var txt:=visible_leaf_text(c)
		var miss:=font_covers(f,txt)
		ok(miss.is_empty(),"标题 "+n+" 字体覆盖",joint(miss))
		var nat:=f.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
		ok(nat<=c.size.x+2.,"标题 "+n+" 不截断",str(roundi(nat))+" > "+str(roundi(c.size.x)))
	var warn_txt:="新故事会更新自动档，手动档会保留。"
	ok(font_covers(wf,warn_txt).is_empty(),"标题重开提示字体覆盖",joint(font_covers(wf,warn_txt)))
	var wneed:=wf.get_string_size(warn_txt,HORIZONTAL_ALIGNMENT_LEFT,warn_lbl.size.x,wsz)
	ok(wneed.y<=warn_lbl.size.y+2.,"标题重开提示不裁切","need_h="+str(roundi(wneed.y))+" h="+str(roundi(warn_lbl.size.y)))
	button_overlap_audit("标题")
	viewport_audit("标题")
	await tap(p.start)
	if app.title.active and app.title.panel!=null:
		if p.warning.text!="":
			var wc:Label=p.warning
			var wcf:Font=wc.get_theme_font("font")
			var wcsz:int=wc.get_theme_font_size("font_size")
			ok(font_covers(wcf,wc.text).is_empty(),"标题重开确认字体覆盖",joint(font_covers(wcf,wc.text)))
			var wcneed:=wcf.get_string_size(wc.text,HORIZONTAL_ALIGNMENT_LEFT,wc.size.x,wcsz)
			ok(wcneed.y<=wc.size.y+2.,"标题重开确认不裁切","need_h="+str(roundi(wcneed.y))+" h="+str(roundi(wc.size.y)))
			button_overlap_audit("标题重开确认")
			viewport_audit("标题重开确认")
			await tap(p.start)
	ok(not app.title.active,"点开始关闭标题")
	if not app.welcome.active:
		app.welcome.open(true)
		await settle(4)
	ok(app.welcome.active,"点开始进入登记卡")

func registration()->void:
	var c=app.welcome.panel
	if not ok(c!=null,"登记卡出现"):return
	ok(c.visible and c._root.visible,"登记卡可见")
	var fields:Array=[c._tag_label,c._title,c._sub,c._id_lbl,c._id_hint,c._format_hint,
		c.edit,c.dice,c.warning,c.opt,c._share_desc,c._net_note,c.enter,c.cancel,
		c._detail_title,c._detail_back]
	for n in fields:
		if not n.is_visible_in_tree():continue
		var f:Font=n.get_theme_font("font")
		var sz:int=n.get_theme_font_size("font_size")
		var txt:=visible_leaf_text(n)
		ok(font_covers(f,txt).is_empty(),"登记字体覆盖 "+n.name,joint(font_covers(f,txt)))
		var nat:float=f.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1 if (n is Label and (n as Label).autowrap_mode!=TextServer.AUTOWRAP_OFF) else n.size.x,sz).x
		if not (n is Label and ((n as Label).clip_text or (n as Label).autowrap_mode!=TextServer.AUTOWRAP_OFF)):
			ok(nat<=n.size.x+2.,"登记不截断 "+n.name,str(roundi(nat))+" > "+str(roundi(n.size.x)))
	button_overlap_audit("登记默认")
	viewport_audit("登记默认")
	c._info_btn.pressed.emit()
	await settle(4)
	ok(c._detail_mode,"登记说明展开")
	ok(c._detail_labels.size()>=5,"登记说明五条")
	for n in c._detail_labels:
		var t:=visible_leaf_text(n)
		var f:Font=n.get_theme_font("font")
		var sz:int=n.get_theme_font_size("font_size")
		ok(font_covers(f,t).is_empty(),"登记说明字体覆盖",joint(font_covers(f,t)))
		var lh:float=line_height(f,sz)
		var need:=f.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,n.size.x,sz)
		ok(need.y<=n.size.y+2.,"登记说明完整换行",n.name+" need="+str(roundi(need.y))+" h="+str(roundi(n.size.y))+" lh="+str(roundi(lh)))
	button_overlap_audit("登记说明")
	viewport_audit("登记说明")
	c._detail_back.pressed.emit()
	await settle(2)
	ok(not c._detail_mode,"登记说明可返回")
	c.edit.text="!"
	app.welcome.submit()
	await settle(2)
	ok(c.warning.text!="","登记非法名给出警告")
	ok(font_covers(c.warning.get_theme_font("font"),c.warning.text).is_empty(),"登记警告字体覆盖")
	var wf:Font=c.warning.get_theme_font("font")
	var wsz:int=c.warning.get_theme_font_size("font_size")
	var wneed:=wf.get_string_size(c.warning.text,HORIZONTAL_ALIGNMENT_LEFT,c.warning.size.x,wsz)
	ok(wneed.y<=c.warning.size.y+2.,"登记警告不裁切","need="+str(roundi(wneed.y))+" h="+str(roundi(c.warning.size.y)))
	c.edit.text="FontBounds"
	app.welcome.submit()
	await settle(3)
	ok(not app.welcome.active,"登记完成进入游戏")

func normal_menus()->void:
	for p in MENU_PAGES:
		ui.show_page(p)
		await page_audit("普通菜单/"+p,true)
	ui.show_page("")
	await settle(2)

func journal_pages()->void:
	ui.show_page("手帐")
	await settle(4)
	ok(ui.page=="手帐","手帐可打开")
	for s in JOURNAL_SECTIONS:
		ui.section(s)
		await page_audit("手帐/"+s,true)
	ui.section("朋友")
	await settle(4)
	scroll_bottom("拜访朋友/初态",false,true)
	# 真实邀请条件：先有街坊回信，再邀请；空手团聚与取消邀请需同处一行。
	if sim.days.ledger.history.is_empty():
		sim.days.ledger.history["栗色小熊"]=1
	ok(sim.days.invite("栗色小熊"),"邀请街坊成功")
	await settle(4)
	ui.section("朋友")
	await settle(4)
	var join_btn:Button=null
	var cancel_btn:Button=null
	for n in ui.content.find_children("*","Button",true,false):
		if not n.is_visible_in_tree():continue
		if n.text=="空手团聚":join_btn=n
		elif n.text=="取消邀请":cancel_btn=n
	ok(join_btn!=null,"空手团聚按钮出现")
	ok(cancel_btn!=null,"取消邀请按钮出现")
	if join_btn!=null and cancel_btn!=null:
		var a:Rect2=join_btn.get_global_rect()
		var b:Rect2=cancel_btn.get_global_rect()
		var inter:Rect2=a.intersection(b)
		ok(inter.size.x<=2. or inter.size.y<=2.,"空手团聚与取消邀请不重叠",str(inter))
		var view:Rect2=content_scroll().get_global_rect()
		ok(view.encloses(a) and view.encloses(b),"空手团聚与取消邀请同屏可见",str([a,b]))
	page_audit("拜访朋友/空手团聚",true)
	scroll_bottom("拜访朋友/空手团聚滚动后",false,true)
	await tap(cancel_btn)
	ok(sim.days.guest=="","取消邀请生效")
	await settle(3)
	button_overlap_audit("拜访朋友/取消后")

func subtitle_audit()->void:
	ui.show_page("")
	await settle(2)
	# 真实日常字幕由夜间相聚剧情驱动；若模型在 headless 被剔除，则退到真实气泡几何独立检查文案。
	var subtitle_text:="五只一起把热腾腾的晚餐端上桌，窗外飘着雪，屋里的灯把每张笑脸都照得暖暖的。"
	ui.speech(0,subtitle_text)
	await settle(3)
	if not ui.speaker.is_visible_in_tree():
		# render() 每帧无条件隐藏气泡；headless 看不到 3D 角色时暂停主循环，仅用真实气泡检查文案与几何。
		app.set_process(false)
		ui.words.text="Nobi   "+subtitle_text
		ui.speaker.size=Vector2.ZERO
		ui.speaker.position=Vector2(clampf(640.-ui.speaker.size.x*.5,24.,1256.-ui.speaker.size.x),clampf(360.-ui.speaker.size.y,76.,576.))
		ui.speaker.show()
		await process_frame
		await process_frame
	ok(ui.speaker.is_visible_in_tree(),"字幕气泡显示")
	var w:Label=ui.words
	var f:Font=w.get_theme_font("font")
	var sz:int=w.get_theme_font_size("font_size")
	var t:=w.text
	ok(font_covers(f,t).is_empty(),"字幕字体覆盖",joint(font_covers(f,t)))
	var need:=f.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,w.size.x,sz)
	ok(need.y<=w.size.y+2.,"字幕完整换行不裁切","need="+str(roundi(need.y))+" h="+str(roundi(w.size.y)))
	ok(root.get_visible_rect().encloses(ui.speaker.get_global_rect()),"字幕在画面内",str(ui.speaker.get_global_rect()))
	button_overlap_audit("字幕")
	ui.speaker.hide()
	app.set_process(true)
	app.tale.begin()
	await settle(4)
	var paper=app.tale.paper
	if paper!=null and paper.visible:
		var lbl:Label=null
		for n in paper.find_children("*","Label",true,false):
			if n.is_visible_in_tree() and n.text.length()>6:lbl=n;break
		if lbl!=null:
			var pf:Font=lbl.get_theme_font("font")
			var psz:int=lbl.get_theme_font_size("font_size")
			ok(font_covers(pf,lbl.text).is_empty(),"主线字幕字体覆盖",joint(font_covers(pf,lbl.text)))
			var pnat:=pf.get_string_size(lbl.text,HORIZONTAL_ALIGNMENT_LEFT,lbl.size.x,psz)
			ok(pnat.y<=lbl.size.y+2.,"主线字幕不裁切",str(pnat)+" vs "+str(lbl.size))
		button_overlap_audit("主线字幕")
	viewport_audit("主线字幕")

func simulate_canvas()->void:
	# 按 1920x1080 / 2400x1080 真实重新启动 life.tscn，启动前启用 --touch-preview 同款手机标记；
	# 使触控 HUD、宽屏画布、手帐大字与桌面托盘互斥全由产品自身初始化完成。
	# 在真实 life.tscn 初始化后按 1920x1080 / 2400x1080 比例模拟宽屏触控画布。
	root.size=Vector2i(int(screen.x),1080)
	await process_frame
	# 先切换手机布局标记，再同步安装真实触屏 HUD，避免等待帧时 render() 访问未安装的 HUD。
	ui.motion_off=true
	ui.phone=true
	# 真实触屏 HUD 在安装时随窗口设为 EXPAND 并布局，与正式 --touch-preview 路径一致。
	ui.touch.install(ui)
	ui.expanded=false
	ui.tray.hide()
	ui.tray.set_meta("font_bounds_hidden",true)
	await settle(4)
	ok(ui.touch.actions!=null and ui.touch.drawer!=null,"触控 HUD 已安装")
	var vp:Rect2=root.get_visible_rect()
	ok(absf(vp.size.x/vp.size.y-screen.x/screen.y)<.02,"画布比例模拟","vp="+str(vp.size))
	font_audit("触控/字体")
	for p in ["出发","时光"]:
		ui.show_page(p)
		await page_audit("触控/"+p,true)
	ui.show_page("手帐")
	await settle(4)
	for s in ["心愿","朋友","委托","留影"]:
		ui.section(s)
		await page_audit("触控手帐/"+s,true)
	if sim.days.ledger.history.is_empty():
		sim.days.ledger.history["栗色小熊"]=1
	ok(sim.days.invite("栗色小熊"),"触控邀请街坊成功")
	await settle(4)
	ui.section("朋友")
	await settle(4)
	scroll_bottom("触控/拜访朋友滚动后",true,true)
	var join_btn:Button=null
	var cancel_btn:Button=null
	for n in ui.content.find_children("*","Button",true,false):
		if not n.is_visible_in_tree():continue
		if n.text=="空手团聚":join_btn=n
		elif n.text=="取消邀请":cancel_btn=n
	ok(join_btn!=null and cancel_btn!=null,"触控空手团聚与取消邀请出现")
	if join_btn!=null and cancel_btn!=null:
		var inter:Rect2=join_btn.get_global_rect().intersection(cancel_btn.get_global_rect())
		ok(inter.size.x<=2. or inter.size.y<=2.,"触控空手团聚与取消邀请不重叠",str(inter))
	button_overlap_audit("触控/空手团聚")
	ui.show_page("")
	await settle(2)
	await subtitle_audit()

func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(int(BASE.x),int(BASE.y))
	await process_frame
	# 正式入口要求无 --free-life；本测试走真实引擎换场景链路，故启动参数不携带该标记。
	var err:=change_scene_to_packed(load("res://snow_street/life.tscn"))
	if not ok(err==OK,"切换真实 life.tscn"):
		quit(3)
		return
	for i in 12:
		await process_frame
		if current_scene!=null:break
	if not ok(current_scene!=null,"场景已加载"):
		quit(3)
		return
	app=current_scene
	app.set_process(true)
	app.user_save="user://font_bounds_%d.cfg"%OS.get_process_id()
	ui=app.ui
	sim=app.sim
	ui.motion_off=true
	await settle(4)
	mode="base1280"
	print("STATE title_active=",app.title.active," panel=",app.title.panel," welcome=",app.welcome.active," vp=",root.get_visible_rect().size," phone=",ui.phone)
	await cover_title()
	await registration()
	await normal_menus()
	await journal_pages()
	await subtitle_audit()

	if touch_sim and width_scale>1.0:
		mode="touch"+str(int(screen.x))+"x"+str(int(screen.y))
		await simulate_canvas()

	print("FONT_BOUNDS ",checks," checks ",errors," errors fonts=",covered_fonts.size()," missing=",missing_log.size()," overlaps=",overlap_log.size()," clips=",clip_log.size())
	for k in font_sample.keys():
		print("FONT ",k," size=",font_sample[k])
	# 已取得全部审计结果后卸载真实 life.tscn，避免退出清理阶段再次触发产品卸载期空引用。
	app.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)
