extends RefCounted
## 左页固定为目录。右页每个选项只占一行操作和一行结果。
const Art=preload("res://snow_street/menu_art.gd")
const INK="283d37"
const MUTED="696855"
const PINE="185747"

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
	side.custom_minimum_size.x=272 if big else 209
	side.add_theme_constant_override("separation",5)
	var heading:Label=ui.label(side,"冬日手帐",33 if big else 25,INK)
	heading.add_theme_font_override("font",ui.bold)
	heading.custom_minimum_size.y=51 if big else 44
	ui.label(side,"%d 月 %d 日    /    %s"%[ui.sim.month,ui.sim.date,ui.Sim.HEROES[ui.sim.selected]],23 if big else 17,MUTED)
	var gap:=Control.new()
	gap.custom_minimum_size.y=19
	side.add_child(gap)
	var links:={"心愿":"晚饭计划","委托":"街坊来信","家居":"家居与新衣","朋友":"拜访朋友","相约":"伙伴邀约","留影":"相册","布置":"房间布置"}
	for key in links:
		var active:bool=key==ui.section_name
		var b:Button=ui.button(side,links[key],ui.show_page.bind("房间布置") if key=="布置" else ui.section.bind(key),active,26 if big else 19)
		b.custom_minimum_size.y=71 if big else 56
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		var normal:=tile("dce8db" if active else "00000000",16)
		normal.border_color=Color(PINE)
		normal.border_width_left=5 if active else 0
		b.add_theme_stylebox_override("normal",normal)
		b.add_theme_stylebox_override("hover",tile("e4ecdb",16))
		b.add_theme_color_override("font_color",Color(PINE if active else INK))

static func option(ui,item:String,title:String,detail:String,action:Callable)->void:
	var big:bool=ui.phone
	var size:=108 if big else 88
	var b:Button=ui.button(ui.content,title,action,false,29 if big else 21)
	b.custom_minimum_size.y=144 if big else 116
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font",ui.bold)
	for state in ["normal","hover","pressed"]:
		var box:=tile("00000000" if state=="normal" else "f4ebda",size+28)
		box.content_margin_bottom=42 if big else 35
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
	note.position=Vector2(size+28,b.custom_minimum_size.y*.52)
	note.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var arrow:Label=ui.label(b,"›",38 if big else 29,PINE)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	arrow.position.x-=25
	arrow.mouse_filter=Control.MOUSE_FILTER_IGNORE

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
		option(ui,"热可可","端上热可可" if held else "买热可可","从背包取出一杯放上餐桌" if held else "去便利店带回一杯，花费 5 元",cocoa.bind(ui))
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
	if d.guest!="":ui.button(ui.content,"看看"+d.guest+"爱吃什么",ui.section.bind("朋友"))
	if d.last_moment!="":ui.label(ui.content,d.last_moment,16,MUTED).autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

static func cocoa(ui)->void:
	ui.sim.days.cocoa(ui.sim)
	ui.rebuild()
