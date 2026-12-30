extends RefCounted
## 左页固定为目录。右页每个选项只占一行操作和一行结果。
const Ledger=preload("res://snow_street/errands.gd")
const Art=preload("res://snow_street/menu_art.gd")
const INK="283d37"
const MUTED="696855"
const PINE="185747"
const Eve=preload("res://snow_street/eve_story.gd")
const Stamps=preload("res://snow_street/eve_stamps.gd")
const CLUE:={
	"shared":"拉一下围巾穗。",
	"wrist":"先别拆，等 Bobo 自己戴。",
	"big":"饼干转回来时，点 Nobi。",
	"push":"让 Bobo 再咬一口。",
	"turn":"先别碰叶子，等它翻页。",
	"peek":"听见「找到了」，点一下叶尖。",
	"center":"给 Banban 让个座。",
	"catch":"趁 Banban 还没跑过来，点 Yesbi。",
	"sit":"等 Banban 自己找位置。",
	"cheek":"钟响了，稍等一下。",
	"hug":"第二次抱的时候，点 Bobo。",
	"run":"钟响后把 Nobi 往后拉，再松手。"
}
const TABS:={"心愿":"晚饭计划","委托":"街坊来信","家居":"家居与新衣","朋友":"拜访朋友","相约":"伙伴邀约","留影":"相册","布置":"房间布置","平安夜":"今晚，挤一挤"}

static func tile(bg:String,inset:int)->StyleBoxFlat:
	var t:=StyleBoxFlat.new()
	t.bg_color=Color(bg)
	t.content_margin_left=inset
	t.content_margin_right=12
	return t

static func tabs(ui)->void:
	var side:VBoxContainer=ui.index_page
	var big:bool=ui.phone
	ui.orders.clear_children(side)
	side.custom_minimum_size.x=272 if big else 224
	side.add_theme_constant_override("separation",4)
	var heading:Label=ui.label(side,"冬日手帐",33 if big else 25,INK)
	heading.add_theme_font_override("font",ui.bold)
	heading.custom_minimum_size.y=51 if big else 44
	heading.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var date_line:Label=ui.label(side,"%d 月 %d 日    /    %s"%[ui.sim.month,ui.sim.date,ui.Sim.HEROES[ui.sim.selected]],23 if big else 17,MUTED)
	date_line.mouse_filter=Control.MOUSE_FILTER_IGNORE

	var bind_script=load("res://snow_street/journal_binding.gd")
	# 装帧背景紧贴面板纸色之上、Spread 之下：不盖任何文字，也不抢任何点击。
	var panel:PanelContainer=ui.panel
	var bind_node:Control=panel.get_node_or_null("JournalBinding")
	if bind_node==null:
		bind_node=bind_script.new()
		bind_node.name="JournalBinding"
		bind_node.mouse_filter=Control.MOUSE_FILTER_IGNORE
		bind_node.mode="book"
		panel.add_child(bind_node)
	panel.move_child(bind_node,1)
	bind_node.queue_redraw()

	var divider:=Control.new()
	divider.custom_minimum_size.y=12
	divider.mouse_filter=Control.MOUSE_FILTER_IGNORE
	side.add_child(divider)
	bind_script.new().attach(divider,"divider")

	for key in TABS:
		if key=="平安夜" and ui.sim.days.daily_home():continue
		var target:String=ui.game.after.first() if key=="心愿" else key
		var active:bool=target==ui.section_name or (key=="留影" and ui.section_name=="小相册")
		var b:Button=ui.button(side,TABS.get(target,target),ui.show_page.bind("房间布置") if key=="布置" else ui.section.bind(target),active,26 if big else 19)
		b.custom_minimum_size.y=57 if big else 50
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_override("font",ui.bold if active else ui.regular)
		var pad:=58 if big else 52
		b.add_theme_stylebox_override("normal",_tab_box("bf4b47" if active else "fbf6ea",9,pad,0.16 if active else 0.06,Color(0,0,0,0) if active else Color(0.58,0.45,0.28,0.15)))
		b.add_theme_stylebox_override("hover",_tab_box("cb5850" if active else "f3e8d2",9,pad,0.14 if active else 0.05,Color(0,0,0,0)))
		b.add_theme_stylebox_override("pressed",_tab_box("a63e3a" if active else "eadbc0",9,pad,0.0,Color(0,0,0,0)))
		b.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
		b.add_theme_color_override("font_color",Color("fff8e8" if active else INK))
		b.add_theme_color_override("font_hover_color",Color("fff9ec" if active else PINE))
		b.add_theme_color_override("font_focus_color",Color("fff8e8" if active else INK))
		b.add_theme_color_override("font_pressed_color",Color("fff8e8" if active else PINE))
		var deco:Control=bind_script.new().attach(b,"tab",key,active)
		deco.phone_mode=big
		deco.queue_redraw()

	# 弹性留白把五小只头像贴纸推在左页底部空余处，不与按钮争抢高度。
	var spacer:=Control.new()
	spacer.custom_minimum_size.y=4
	spacer.size_flags_vertical=Control.SIZE_EXPAND_FILL
	spacer.mouse_filter=Control.MOUSE_FILTER_IGNORE
	side.add_child(spacer)
	var mem_host:=Control.new()
	mem_host.custom_minimum_size=Vector2(272 if big else 224,80 if big else 76)
	mem_host.mouse_filter=Control.MOUSE_FILTER_IGNORE
	side.add_child(mem_host)
	bind_script.new().attach(mem_host,"memory")

static func _tab_box(bg:String,radius:int,left_pad:int,shade_a:float,bottom_line:Color)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(bg)
	s.set_corner_radius_all(radius)
	s.content_margin_left=left_pad
	s.content_margin_right=14
	s.content_margin_top=4
	s.content_margin_bottom=4
	s.anti_aliasing=true
	if shade_a>0.:
		s.shadow_color=Color(0.30,0.19,0.10,shade_a)
		s.shadow_size=4
		s.shadow_offset=Vector2(0,2)
	s.border_color=bottom_line
	s.border_width_bottom=1 if bottom_line.a>0.01 else 0
	return s

static func option(ui,item:String,title:String,detail:String,action:Callable)->Button:
	var big:bool=ui.phone
	var cozy:bool=ui.section_name=="平安夜"
	var size:=(86 if big else 70) if cozy else (108 if big else 88)
	var b:Button=ui.button(ui.content,title,action,false,29 if big else 21)
	b.custom_minimum_size.y=(98 if big else 82) if cozy else (144 if big else 116)
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font",ui.bold)
	for state in ["normal","hover","pressed"]:
		var box:=tile("00000000" if state=="normal" else "f4ebda",size+28)
		box.content_margin_bottom=(32 if big else 27) if cozy else (42 if big else 35)
		box.border_width_bottom=1
		box.border_color=Color("735e422b")
		b.add_theme_stylebox_override(state,box)
		b.add_theme_color_override("font"+("" if state=="normal" else "_"+state)+"_color",Color(INK))
	var art:=TextureRect.new()
	art.texture=Art.image(item)
	art.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	art.position=Vector2(2,(b.custom_minimum_size.y-size)*.5)
	art.size=Vector2(size,size)
	art.self_modulate=Color("fff9ec")
	b.add_child(art)
	var note:Label=ui.label(b,detail,23 if big else 17,MUTED)
	note.name="Detail"
	note.position=Vector2(size+28,b.custom_minimum_size.y*.52)
	note.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var arrow:Label=ui.label(b,"›",38 if big else 29,PINE)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	arrow.position.x-=25
	arrow.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return b

static func dinner(ui)->void:
	var sim=ui.sim
	var d=sim.days
	var big:bool=ui.phone
	var dish:String=d.party_food(sim)
	var ready:=dish!=""
	ui.badge.text="晚饭准备好了" if ready else "今晚吃什么？"
	ui.badge.add_theme_font_size_override("font_size",38 if big else 29)
	ui.badge.add_theme_font_override("font",ui.bold)
	ui.label(ui.content,"桌上有"+dish+"，叫大家回来趁热吃吧。" if ready else "选一种准备方式，做好后回到这里叫大家吃饭。",24 if big else 18,MUTED)
	if not ready:
		option(ui,"木屋","一起准备晚饭","两只挂星，两只摆桌，Yesbi 煮汤",ui.prep_together)
		option(ui,"胡萝卜浓汤","让 "+ui.Sim.HEROES[sim.selected]+" 煮胡萝卜浓汤","需要 2 根胡萝卜和 1 瓶牛奶",ui.task.bind("厨房","烹饪",5.,"胡萝卜浓汤",true))
		var held:bool=sim.bag.items(sim.selected).has("热可可") or sim.bag.items(5).has("热可可")
		option(ui,"热可可","端上热可可" if held else "买热可可","从背包取出一杯放上餐桌" if held else "去便利店带回一杯，花 5 枚萝卜币",cocoa.bind(ui))
	else:
		var pic:=TextureRect.new()
		pic.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		pic.texture=Art.image(dish)
		pic.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.modulate=Color("fff9ec")
		pic.custom_minimum_size.y=296 if big else 218
		ui.content.add_child(pic)
	var end:HBoxContainer=ui.bar(ui.content)
	var desc:Label=ui.label(end,"集合会结束当前行程，保留编队",23 if big else 16,MUTED)
	desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	desc.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	var join:Button=ui.button(end,"回家吃饭" if ready else "直接回家团聚",ui.game.celebrate,true,26 if big else 18)
	join.size_flags_horizontal=Control.SIZE_SHRINK_END
	join.custom_minimum_size=Vector2(222,82) if big else Vector2(160,58)
	if d.guest!="":ui.button(ui.content,"看看"+Ledger.name_of(d.guest)+"爱吃什么",ui.section.bind("朋友"))
	if d.last_moment!="":ui.label(ui.content,Ledger.caption(d.last_moment),16,MUTED).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

static func turn_page(ui)->void:
	ui.showing_eve_notes=not ui.showing_eve_notes
	ui.content.get_parent().scroll_vertical=0
	ui.rebuild()

static func evening(ui)->void:
	var player=ui.game.eve
	var memory=ui.sim.days.eve
	var big:bool=ui.phone
	var count:=0
	var total:=0
	for key in Eve.ORDER:
		for result in memory.OPTIONS[key]:
			total+=1
			if memory.seen(key,result):count+=1
	var notes:bool=ui.showing_eve_notes and count>0
	ui.badge.text="夹在手帐里的小纸条" if notes else "今晚，挤一挤"
	ui.badge.add_theme_font_size_override("font_size",36 if big else 28)
	var intro:Label=ui.label(ui.content,"灰字是提示，点标题可以再玩一次。" if notes else "想搭把手的时候，点一下画面里的小星星。",22 if big else 17,MUTED)
	if notes and count==total:intro.text="想重看哪一段，点它的名字就行。"
	intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var actions:HBoxContainer=ui.bar(ui.content)
	var play:Button=ui.button(actions,"回到故事" if notes else "过一次平安夜",turn_page.bind(ui) if notes else player.start.bind("all"),true,26 if big else 21)
	play.custom_minimum_size.y=68 if big else 54
	if count>0 and not notes:
		var keepsakes:Button=ui.button(actions,"小纸条  %d/%d"%[count,total],turn_page.bind(ui),false,22 if big else 17)
		keepsakes.size_flags_horizontal=Control.SIZE_SHRINK_END
		keepsakes.custom_minimum_size=Vector2(204 if big else 148,play.custom_minimum_size.y)
	var effects:Button=ui.button(actions,"音效  "+("开" if player.audio else "关"),ui.game.toggle_sound.bind(false),false,22 if big else 17)
	effects.size_flags_horizontal=Control.SIZE_SHRINK_END
	effects.custom_minimum_size=Vector2(140 if big else 108,play.custom_minimum_size.y)
	var art:=["手套","星星挂饰","手帐","雪灯相框","圣诞树"]
	for i in Eve.ORDER.size():
		var key:String=Eve.ORDER[i]
		var last:String=memory.last(key)
		var lines:=[]
		var stamps:=[]
		for result in memory.OPTIONS[key]:
			var seen:bool=memory.seen(key,result)
			stamps.append(seen)
			if notes:lines.append(Eve.NOTES[result] if seen else CLUE[result])
		if not notes:lines.append(Eve.NOTES[last] if last!="" else Eve.HINTS[key])
		var row:=option(ui,art[i],Eve.TITLES[key],lines[0],player.start.bind(key))
		if (stamps[0] if notes else last!=""):
			row.get_node("Detail").add_theme_color_override("font_color",Color(PINE))
		if notes:
			# 留在同一个按钮里。中途离开或读完一条，都能回到原来翻到的位置。
			var line_height:=36 if big else 27
			var y:float=row.custom_minimum_size.y*.52
			for j in range(1,lines.size()):
				var extra:Label=ui.label(row,lines[j],23 if big else 17,PINE if stamps[j] else MUTED)
				extra.position=Vector2(114 if big else 98,y+line_height*j)
				extra.mouse_filter=Control.MOUSE_FILTER_IGNORE
			var more:int=(lines.size()-1)*line_height
			row.custom_minimum_size.y+=more
			for state in ["normal","hover","pressed"]:
				row.get_theme_stylebox(state).content_margin_bottom+=more
		Stamps.add_to(row,stamps,memory.OPTIONS[key].find(last),big)
	var help:Label=ui.label(ui.content,"点「返回」就能接着玩。" if big else "按 1 或 2 回应，空格暂停，P 留影，Esc 返回。",21 if big else 16,MUTED)
	help.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

static func cocoa(ui)->void:
	ui.sim.days.cocoa(ui.sim)
	ui.rebuild()
