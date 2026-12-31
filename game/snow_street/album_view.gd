extends CanvasLayer
## 手帐与大图共用最近三张照片。只在打开、翻页或重新聚焦时读文件。
## 比较原始 PNG 字节，同一秒内被换成等长图片也能刷新。

signal close_requested
signal page_changed(index:int)

const Paper=preload("res://snow_street/winter_paper.gd")
const TEX_CACHE_LIMIT:=3
const DEFAULT_ASPECT:=Vector2(1280,800)
const PNG_IHDR:="89504e470d0a1a0a0000000d49484452"
const PNG_END:="0000000049454e44ae426082"
static var _tex_cache:Dictionary={}

var menu
var opened:=false
var index:=0

var _bound_vp:Viewport
var _bound_win:Window

var font_regular:Font
var font_bold:Font
var backdrop:Control
var mat:Control
var picture:TextureRect
var missing_card:Control
var missing_title:Label
var missing_body:Label
var back_btn:Button
var prev_btn:Button
var next_btn:Button
var counter_label:Label
var caption_label:Label
var footer_label:Label

# 依照触碰检测的脸部中心取样。摆姿势和坐下时以关节为准，不能拿寻路位置代替。
# 普通观景窗、机台特写会收起角色，合影亭和花园则会把同伴移到拍照位。
static func photo_subjects(game)->int:
	if game.ui.page=="衣橱":return 0
	var camera:Camera3D=game.camera
	var eye:=camera.get_camera_transform().origin
	var frame:=camera.get_viewport().get_visible_rect()
	var zone:int=game.sim.actor().zone
	var framed:=0
	for i in 5:
		var model:Node3D=game.art.models[i]
		if not model.is_visible_in_tree() or game.sim.people[i].zone!=zone:continue
		# 临时借来打气垫球的对手不属于到场队伍。
		if game.arcade.active and i not in game.arcade.cast:continue
		var joint:Node3D=model.root_joint if i==4 else model.parts.head
		var face:=joint.to_global(Vector3.UP*(10. if i==4 else -6.))
		if eye.distance_to(face)>16. or not camera.is_position_in_frustum(face):continue
		var pixel:=camera.unproject_position(face)
		if not frame.has_point(pixel):continue
		# 保留街上的 5 厘米限差。正交镜头从该像素沿平行视线检查。
		if zone==0:
			var arm:=camera.project_ray_origin(pixel)-face
			if game.boom.available(game.boom.grids.street,face,arm)<arm.length()-.05:continue
		if zone==3 and not game.boom.outdoor_clear(face,camera.project_ray_origin(pixel)):continue
		# 同一条屏幕射线先碰到其他伙伴、墙或家具时，后排不计入成片。
		var hit:Dictionary=game.contact.pick(game,pixel)
		# 观景窗的矮柜包围盒含镜头安全余量。中心射线落空时再查脸的上半部
		# （脸高半径 49 或 53），不靠耳尖补票，也不越过已命中的前排伙伴。
		if hit.is_empty():
			var upper:=face+joint.global_basis.y*35.
			var above:=camera.unproject_position(upper)
			if frame.has_point(above) and camera.is_position_in_frustum(upper):
				hit=game.contact.pick(game,above)
		if hit.get("id",-1)==i:framed|=1<<i
	return framed

# 站位提示仍用 in_frame。冲印还要核实本次指定的主角确实在成片内。
static func photo_hit(sim,framed:int)->bool:
	return framed>0 and framed<=31 and (framed & (1<<sim.selected))!=0 and sim.days.in_frame(sim)

static func fit_rect(area:Rect2,tex_size:Vector2)->Rect2:
	var tw:float=tex_size.x if tex_size.x>0. else DEFAULT_ASPECT.x
	var th:float=tex_size.y if tex_size.y>0. else DEFAULT_ASPECT.y
	var k:float=minf(maxf(1.,area.size.x)/tw,maxf(1.,area.size.y)/th)
	var sz:=Vector2(tw*k,th*k)
	return Rect2(area.get_center()-sz*.5,sz)

# 所有控件位置只由视口尺寸与照片宽高比决定；两侧按钮固定贴外缘，翻不同宽高比的照片时按钮不跳动。
static func compute_layout(vp:Vector2,tex_size:Vector2,phone:bool,safe_margin:=0.)->Dictionary:
	var w:=maxf(1.,vp.x)
	var h:=maxf(1.,vp.y)
	var margin:=maxf(16.,safe_margin) if phone else 24.
	var header_h:=110. if phone else 88.
	var footer_h:=44. if phone else 38.
	var back_h:=100. if phone else 68.
	var back_w:=minf(280. if phone else 236.,w*.42)
	var counter_w:=minf(236. if phone else 192.,w*.34)
	var back_r:=Rect2(Vector2(margin,maxf(0.,(header_h-back_h)*.5-2.)),Vector2(back_w,back_h))
	var counter_r:=Rect2(Vector2(maxf(margin,w-margin-counter_w),back_r.position.y),Vector2(counter_w,back_h))
	var cap_l:=back_r.end.x+14.
	var cap_r:=maxf(cap_l+8.,counter_r.position.x-14.)
	var caption_r:=Rect2(Vector2(cap_l,back_r.position.y+(back_h-56.)*.5),Vector2(maxf(8.,cap_r-cap_l),56.))
	var footer_r:=Rect2(Vector2(margin*2.,h-footer_h+2.),Vector2(maxf(8.,w-margin*4.),maxf(8.,footer_h-4.)))
	var stage_top:=header_h+4.
	var stage_bottom:=maxf(stage_top+8.,h-footer_h-2.)
	var stage:=Rect2(Vector2(margin,stage_top),Vector2(maxf(8.,w-margin*2.),maxf(8.,stage_bottom-stage_top)))
	var btn_w:=minf(150. if phone else 124.,stage.size.x*.32)
	var btn_h:=minf(140. if phone else 92.,stage.size.y)
	var gap:=10. if phone else 14.
	var pad_mat:=10. if phone else 16.
	# mat_box 是奶油相纸外框的可用上限；先扣相纸边距再 fit，保证相纸严格包住照片且不碰两侧按钮。
	var mat_box_w:=maxf(8.,stage.size.x-2.*(btn_w+gap))
	var mat_box:=Rect2(Vector2(stage.position.x+(stage.size.x-mat_box_w)*.5,stage.position.y),Vector2(mat_box_w,stage.size.y))
	var inner_w:=maxf(4.,mat_box.size.x-2.*pad_mat)
	var inner_h:=maxf(4.,mat_box.size.y-2.*pad_mat)
	var inner:=Rect2(mat_box.get_center()-Vector2(inner_w,inner_h)*.5,Vector2(inner_w,inner_h))
	var photo_r:=fit_rect(inner,Vector2(tex_size.x if tex_size.x>0. else DEFAULT_ASPECT.x,tex_size.y if tex_size.y>0. else DEFAULT_ASPECT.y))
	var mat_r:=Rect2(photo_r.position-Vector2(pad_mat,pad_mat),photo_r.size+Vector2(pad_mat*2.,pad_mat*2.))
	var prev_r:=Rect2(Vector2(stage.position.x,stage.position.y+(stage.size.y-btn_h)*.5),Vector2(btn_w,btn_h))
	var next_r:=Rect2(Vector2(stage.end.x-btn_w,prev_r.position.y),Vector2(btn_w,btn_h))
	return {
		"back":back_r,"counter":counter_r,"caption":caption_r,"footer":footer_r,
		"stage":stage,"mat":mat_r,"photo":photo_r,"prev":prev_r,"next":next_r,
	}

## 按住户核实后再查纹理缓存，哪怕上一户刚刚看过同一编号。
static func household_texture(game,id:String,force:=false)->ImageTexture:
	var path:String=game.photo_path(id)
	if not "photo_library" in game:return cached_photo_texture(path,force)
	var original:Dictionary=game.photo_library.read(game,id)
	if original.is_empty():return null
	return _from_bytes(path,original.bytes,force)

static func cached_photo_texture(path:String,force:=false)->ImageTexture:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()<45:return null
	return _from_bytes(path,file.get_buffer(file.get_length()),force)

# 字典按插入顺序排列。取用后移到末尾，只缓存成功解码的照片。
static func _from_bytes(path:String,data:PackedByteArray,force:bool)->ImageTexture:
	var previous:Dictionary=_tex_cache.get(path,{})
	_tex_cache.erase(path)
	if data.size()<45 or data.slice(0,16).hex_encode()!=PNG_IHDR or data.slice(-12).hex_encode()!=PNG_END:return null
	if not force and not previous.is_empty() and data==previous.data:
		_tex_cache[path]=previous
		return previous.texture
	var img:=Image.new()
	if img.load_png_from_buffer(data)!=OK or img.is_empty():return null
	img.generate_mipmaps()
	var tex:=ImageTexture.create_from_image(img)
	_tex_cache[path]={"data":data,"texture":tex}
	if _tex_cache.size()>TEX_CACHE_LIMIT:_tex_cache.erase(_tex_cache.keys()[0])
	return tex

class BoardBackdrop extends Control:
	var header_h:=110.0
	var footer_h:=44.0
	func _draw()->void:
		var r:=Rect2(Vector2.ZERO,size)
		draw_rect(r,Color("132c28f6"))
		texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
		if Paper.fleece!=null:draw_texture_rect(Paper.fleece,r.grow(-4.),true,Color(1,1,1,.7))
		var frame_r:=r.grow(-6.)
		draw_rect(frame_r,Color("d9b87940"),false,1.2)
		var st:=Rect2(Vector2(11,11),Vector2(maxf(1.,size.x-22.),maxf(1.,size.y-22.)))
		for seg in [[st.position,Vector2(st.end.x,st.position.y)],[Vector2(st.end.x,st.position.y),st.end],[st.end,Vector2(st.position.x,st.end.y)],[Vector2(st.position.x,st.end.y),st.position]]:
			draw_dashed_line(seg[0],seg[1],Color("e8c98373"),1.3,5.,true,true)
		if size.x>120.:
			draw_dashed_line(Vector2(28,header_h-2.),Vector2(size.x-28,header_h-2),Color("e8c9834d"),1.2,6.,true,true)
			draw_dashed_line(Vector2(28,size.y-footer_h+2.),Vector2(size.x-28,size.y-footer_h+2),Color("e8c9834d"),1.2,6.,true,true)

class PrintMat extends Control:
	var pad:=10.0
	func _draw()->void:
		var box:=StyleBoxFlat.new()
		box.bg_color=Color("fff6e3")
		box.set_corner_radius_all(3)
		box.set_border_width_all(1)
		box.border_color=Color("d8c092")
		box.shadow_size=10
		box.shadow_offset=Vector2(0,3)
		box.shadow_color=Color("07161499")
		draw_style_box(box,Rect2(Vector2.ZERO,size))
		texture_repeat=CanvasItem.TEXTURE_REPEAT_ENABLED
		if Paper.fleece!=null:draw_texture_rect(Paper.fleece,Rect2(Vector2.ZERO,size),true,Color(1,1,1,.6))
		var inset:=maxf(3.,pad*.55)
		var line_r:=Rect2(Vector2(inset,inset),Vector2(maxf(1.,size.x-inset*2.),maxf(1.,size.y-inset*2.)))
		draw_rect(line_r,Color("b78c5538"),false,1.)

class MissingPaper extends Control:
	func _draw()->void:
		var box:=StyleBoxFlat.new()
		box.bg_color=Color("fbf0d9")
		box.set_corner_radius_all(3)
		box.set_border_width_all(1)
		box.border_color=Color("d8c092")
		box.shadow_size=8
		box.shadow_offset=Vector2(0,3)
		box.shadow_color=Color("07161480")
		draw_style_box(box,Rect2(Vector2.ZERO,size))
		var inset:=14.
		var inner:=Rect2(Vector2(inset,inset),Vector2(maxf(2.,size.x-inset*2.),maxf(2.,size.y-inset*2.)))
		for seg in [[inner.position,Vector2(inner.end.x,inner.position.y)],[Vector2(inner.end.x,inner.position.y),inner.end],[inner.end,Vector2(inner.position.x,inner.end.y)],[Vector2(inner.position.x,inner.end.y),inner.position]]:
			draw_dashed_line(seg[0],seg[1],Color("a22e4159"),1.5,7.,true,true)
		# 顶部画一枚手帐同款雪花图标，保留原色。
		if Paper.pictures.size()>8:
			var s:=minf(76.,minf(size.x,size.y)*.20)
			draw_texture_rect(Paper.pictures[8],Rect2(Vector2(size.x*.5-s*.5,size.y*.19-s*.5),Vector2(s,s)),false,Color.WHITE)

func _enter_tree()->void:
	_bound_vp=get_viewport()
	_bound_win=get_window()
	_bound_vp.size_changed.connect(_relayout)
	_bound_win.focus_exited.connect(_on_focus_lost)
	_bound_win.focus_entered.connect(_on_focus_back)

func _ready()->void:
	layer=maxi(layer,64)
	_build()

func _exit_tree()->void:
	# 横屏菜单离树时还会还原窗口比例，须在那次 size_changed 之前断开。
	opened=false
	if is_instance_valid(_bound_vp):_bound_vp.size_changed.disconnect(_relayout)
	if is_instance_valid(_bound_win):
		_bound_win.focus_exited.disconnect(_on_focus_lost)
		_bound_win.focus_entered.disconnect(_on_focus_back)
	_bound_vp=null
	_bound_win=null

func _build()->void:
	if backdrop!=null:return
	backdrop=BoardBackdrop.new()
	backdrop.name="Backdrop"
	backdrop.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(backdrop)
	mat=PrintMat.new()
	mat.name="PhotoMat"
	mat.mouse_filter=Control.MOUSE_FILTER_STOP
	backdrop.add_child(mat)
	picture=TextureRect.new()
	picture.name="LargePhoto"
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter=Control.MOUSE_FILTER_STOP
	backdrop.add_child(picture)
	missing_card=MissingPaper.new()
	missing_card.name="MissingCard"
	missing_card.mouse_filter=Control.MOUSE_FILTER_STOP
	backdrop.add_child(missing_card)
	missing_title=_make_label(missing_card,"原图不可用",font_bold,32,Paper.PLUM)
	missing_title.name="MissingTitle"
	missing_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	missing_body=_make_label(missing_card,"",font_regular,24,"4d5d53")
	missing_body.name="MissingBody"
	missing_body.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	back_btn=_make_button("返回手帐  Esc",request_close)
	back_btn.name="AlbumBack"
	back_btn.tooltip_text="关闭大图，回到手帐刚才的位置（Esc）"
	prev_btn=_make_button("‹ 上一张",step.bind(-1))
	prev_btn.name="AlbumPrev"
	prev_btn.tooltip_text="上一张（←）"
	next_btn=_make_button("下一张 ›",step.bind(1))
	next_btn.name="AlbumNext"
	next_btn.tooltip_text="下一张（→）"
	counter_label=_make_label(backdrop,"",font_bold,28,Paper.PAPER)
	counter_label.name="AlbumCounter"
	var pill:=StyleBoxFlat.new()
	pill.bg_color=Color("a22e41e6")
	pill.set_corner_radius_all(8)
	pill.set_border_width_all(1)
	pill.border_color=Color("e6c179")
	counter_label.add_theme_stylebox_override("normal",pill)
	caption_label=_make_label(backdrop,"",font_regular,26,"f7e6c4")
	caption_label.name="AlbumCaption"
	caption_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	footer_label=_make_label(backdrop,"",font_regular,23,"ebd7b0")
	footer_label.name="AlbumFooter"
	footer_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func setup(owner_menu)->void:
	menu=owner_menu
	Paper.prepare()
	if menu!=null:
		if menu.get("regular") is Font:font_regular=menu.regular
		if menu.get("bold") is Font:font_bold=menu.bold
	if font_regular==null:font_regular=preload("res://snow_street/winter_fonts.gd").face()
	if font_bold==null:font_bold=preload("res://snow_street/winter_fonts.gd").face(true)
	# 构建时字体可能尚未注入，统一补一次字体并应用。
	for l in [missing_title,missing_body,counter_label,caption_label,footer_label]:
		if l!=null:
			l.add_theme_font_override("font",font_bold if l in [missing_title,counter_label] else font_regular)
	for b in [back_btn,prev_btn,next_btn]:
		if b!=null:b.add_theme_font_override("font",font_bold)
	_apply_styles()
	visible=false
	_relayout()

func _make_label(parent:Node,text:String,fnt:Font,fsize:int,color_hex:String)->Label:
	var l:=Label.new()
	l.text=text
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	l.focus_mode=Control.FOCUS_NONE
	if fnt!=null:l.add_theme_font_override("font",fnt)
	l.add_theme_font_size_override("font_size",fsize)
	l.add_theme_color_override("font_color",Color(color_hex))
	parent.add_child(l)
	return l

func _box(bg:Color,border:Color,radius:=8,bw:=2)->StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=bg
	box.set_corner_radius_all(radius)
	box.set_border_width_all(bw)
	box.border_color=border
	box.content_margin_left=16
	box.content_margin_right=16
	box.content_margin_top=8
	box.content_margin_bottom=8
	box.shadow_size=4
	box.shadow_offset=Vector2(0,2)
	box.shadow_color=Color("081a174d")
	return box

func _make_button(text:String,fn:Callable)->Button:
	var b:=Button.new()
	b.text=text
	b.focus_mode=Control.FOCUS_NONE
	b.mouse_filter=Control.MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	if font_bold!=null:b.add_theme_font_override("font",font_bold)
	b.pressed.connect(fn)
	backdrop.add_child(b)
	return b

func _apply_styles()->void:
	if back_btn==null:return
	back_btn.add_theme_stylebox_override("normal",_box(Color(Paper.PAPER),Color(Paper.PLUM)))
	back_btn.add_theme_stylebox_override("hover",_box(Color("ffe1a6"),Color(Paper.PLUM)))
	back_btn.add_theme_stylebox_override("pressed",_box(Color(Paper.PLUM),Color("7d2030"),8,2))
	back_btn.add_theme_stylebox_override("disabled",_box(Color("d8d0be"),Color("b9b09c")))
	back_btn.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	back_btn.add_theme_color_override("font_color",Color(Paper.PLUM))
	back_btn.add_theme_color_override("font_hover_color",Color("7d2030"))
	back_btn.add_theme_color_override("font_pressed_color",Color(Paper.PAPER))
	back_btn.add_theme_color_override("font_disabled_color",Color("776f61"))
	for b in [prev_btn,next_btn]:
		b.add_theme_stylebox_override("normal",_box(Color("fff0d2f5"),Color("c08c53")))
		b.add_theme_stylebox_override("hover",_box(Color("ffdf9ef5"),Color(Paper.PLUM)))
		b.add_theme_stylebox_override("pressed",_box(Color(Paper.PLUM),Color("7d2030"),8,2))
		b.add_theme_stylebox_override("disabled",_box(Color("d8d0be"),Color("b9b09c")))
		b.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
		b.add_theme_color_override("font_color",Color("532f2b"))
		b.add_theme_color_override("font_hover_color",Color(Paper.PLUM))
		b.add_theme_color_override("font_pressed_color",Color(Paper.PAPER))
		b.add_theme_color_override("font_disabled_color",Color("776f61"))

func is_open()->bool:
	return opened and visible

func current_index()->int:
	return index

func _count()->int:
	if not is_instance_valid(menu) or menu.sim==null or menu.sim.days==null:return 0
	var arr:Array=menu.sim.days.photos
	return arr.size()

func _photo_entry(i:int)->Dictionary:
	var n:=_count()
	if n<=0:return {}
	var arr:Array=menu.sim.days.photos
	var idx:=clampi(i,0,n-1)
	return arr[idx] if arr[idx] is Dictionary else {}

func _photo_path(pic:Dictionary)->String:
	var id:String=str(pic.get("id",""))
	if id=="":return ""
	if is_instance_valid(menu) and is_instance_valid(menu.game) and menu.game.has_method("photo_path"):return str(menu.game.photo_path(id))
	return "user://winter_album/"+id+".png"

func open_album(start_index:int)->void:
	if _count()<=0:
		dismiss()
		return
	visible=true
	opened=true
	index=clampi(start_index,0,_count()-1)
	# 默认走缓存校验，优先直接复用缩略图已加载的纹理；显式刷新由 show_index(at, true) 触发。
	_refresh_photo(false)
	_relayout()

func dismiss()->void:
	if not opened:
		visible=false
		return
	opened=false
	visible=false

func request_close()->void:
	if not is_inside_tree() or is_queued_for_deletion():return
	close_requested.emit()

func show_index(at:int,force_refresh:=false)->void:
	if _count()<=0:
		index=0
		_refresh_photo(force_refresh)
		_relayout()
		return
	index=clampi(at,0,_count()-1)
	_refresh_photo(force_refresh)
	_relayout()

# 单张（或空相册）禁止翻页；缺图只影响展示，不影响翻到别的照片。
func step(by:int)->void:
	var n:=_count()
	if n<=1 or by==0:return
	index=posmod(index+by,n)
	_refresh_photo(false)
	_relayout()
	page_changed.emit(index)

func _refresh_photo(force_refresh:bool)->void:
	if backdrop==null or picture==null:return
	# 缩略图和大图指向同一文件，内容不变就复用纹理。
	var pic:=_photo_entry(index)
	var path:String=_photo_path(pic) if not pic.is_empty() else ""
	var tex:ImageTexture
	if path!="" and is_instance_valid(menu.game) and menu.game.has_method("photo_path"):
		tex=household_texture(menu.game,pic.id,force_refresh)
	elif path!="":tex=cached_photo_texture(path,force_refresh)
	var n:=_count()
	picture.texture=tex
	picture.visible=tex!=null
	missing_card.visible=tex==null
	counter_label.text="第 %d / %d 张"%[index+1,n] if n>0 else "0 / 0"
	counter_label.tooltip_text="当前第 %d 张，共 %d 张"%[index+1,n] if n>0 else "相册为空"
	var caption:String=str(pic.get("label",""))
	caption_label.text=caption if caption!="" else "冬日手帐 · 相册"
	var phone:=is_instance_valid(menu) and bool(menu.get("phone"))
	back_btn.text="返回手帐" if phone else "返回手帐  Esc"
	back_btn.tooltip_text="回到刚才那张照片" if phone else "关闭大图，回到手帐刚才的位置（Esc）"
	caption_label.tooltip_text=caption
	back_btn.disabled=false
	prev_btn.disabled=n<=1
	next_btn.disabled=n<=1
	var snow_txt:=""
	if pic.has("snow") and is_instance_valid(menu):
		var sc:int=int(pic.get("snow",-1))
		if menu.sim!=null and menu.sim.days!=null and sc>=0 and sc<menu.sim.days.SNOW_CARDS.size():snow_txt="雪景 · "+str(menu.sim.days.SNOW_CARDS[sc])+"    ·    "
	var hint:String="左右方向键 / 两侧按钮翻页" if n>1 else ("仅此一张，不翻页" if n==1 else "相册里还没有照片")
	if phone:
		footer_label.text=snow_txt+("点两侧按钮翻页" if n>1 else "点左上角返回手帐")
	else:footer_label.text=snow_txt+hint+"   ·   Esc 返回"
	if tex!=null:return
	if n<=0:
		missing_title.text="相册里还没有照片"
		missing_body.text="回到手帐，点「拍下此刻」留一张照片吧。" if phone else "先按 P 拍下一张，再回来慢慢看。"
	else:
		var file_there:bool=path!="" and FileAccess.file_exists(path)
		missing_title.text="原图不可用"
		var reason:String="图片文件损坏或格式不是有效的 PNG，无法读取。" if file_there else "这张照片的原图文件已不在相册文件夹中。"
		var tail:String="可点两侧按钮或按 ← → 翻看其他照片。" if n>1 else "可点左上角「返回手帐」或按 Esc 退出大图。"
		if phone:tail="点两侧按钮翻看其他照片。" if n>1 else "点左上角「返回手帐」。"
		missing_body.text=reason+"\n"+tail

func _relayout()->void:
	if not is_inside_tree() or is_queued_for_deletion() or backdrop==null:return
	var vp_node:=get_viewport()
	if vp_node==null:return
	var vp:Vector2=vp_node.get_visible_rect().size
	vp=Vector2(maxf(1.,vp.x),maxf(1.,vp.y))
	backdrop.position=Vector2.ZERO
	backdrop.size=vp
	var tex_sz:=DEFAULT_ASPECT
	if picture.texture!=null and picture.texture.get_width()>0 and picture.texture.get_height()>0:tex_sz=picture.texture.get_size()
	var phone:bool=bool(menu.get("phone")) if is_instance_valid(menu) and menu.get("phone")!=null else false
	var side:float=menu.touch.pad if phone else 0.
	var spec:=compute_layout(vp,tex_sz,phone,side)
	var back_r:Rect2=spec.back
	var counter_r:Rect2=spec.counter
	var caption_r:Rect2=spec.caption
	var footer_r:Rect2=spec.footer
	var mat_r:Rect2=spec.mat
	var photo_r:Rect2=spec.photo
	var prev_r:Rect2=spec.prev
	var next_r:Rect2=spec.next
	backdrop.header_h=float(spec.stage.position.y)
	backdrop.footer_h=vp.y-footer_r.position.y
	backdrop.queue_redraw()
	mat.pad=(mat_r.size.x-photo_r.size.x)*.5
	mat.queue_redraw()
	_place(back_btn,back_r)
	_place(counter_label,counter_r)
	_place(caption_label,caption_r)
	_place(footer_label,footer_r)
	_place(mat,mat_r)
	_place(picture,photo_r)
	_place(missing_card,photo_r)
	_place(prev_btn,prev_r)
	_place(next_btn,next_r)
	back_btn.add_theme_font_size_override("font_size",28 if phone else 20)
	prev_btn.add_theme_font_size_override("font_size",28 if phone else 21)
	next_btn.add_theme_font_size_override("font_size",28 if phone else 21)
	counter_label.add_theme_font_size_override("font_size",28 if phone else 22)
	caption_label.add_theme_font_size_override("font_size",26 if phone else 20)
	footer_label.add_theme_font_size_override("font_size",23 if phone else 17)
	_place(missing_title,Rect2(Vector2(photo_r.size.x*.08,photo_r.size.y*.34),Vector2(maxf(8.,photo_r.size.x*.84),maxf(8.,photo_r.size.y*.16))))
	_place(missing_body,Rect2(Vector2(photo_r.size.x*.07,photo_r.size.y*.52),Vector2(maxf(8.,photo_r.size.x*.86),maxf(8.,photo_r.size.y*.32))))
	missing_title.add_theme_font_size_override("font_size",32 if phone else 28)
	missing_body.add_theme_font_size_override("font_size",24 if phone else 19)

func _place(c:Control,r:Rect2)->void:
	c.position=r.position
	c.size=r.size

func _notification(what:int)->void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_inside_tree() and is_open():_clear_game_input()

func _on_focus_lost()->void:
	if is_inside_tree() and is_open():_clear_game_input()

func _on_focus_back()->void:
	if is_inside_tree() and is_open():
		_clear_game_input()
		_refresh_photo(false)
		_relayout()

func _clear_game_input()->void:
	if not is_inside_tree() or not is_instance_valid(menu) or not is_instance_valid(menu.game):return
	var g=menu.game
	if g.has_method("interrupt_moment"):g.interrupt_moment()
	if g.get("held") is Dictionary:g.held.clear()
	if g.get("pointing")!=null:g.pointing=false
	if g.get("navigating")!=null:g.navigating=false
	if g.has_method("clear_gesture"):g.clear_gesture()

func _input(e:InputEvent)->void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_open():return
	var vp_node:=get_viewport()
	if vp_node==null:return
	if e is InputEventKey:
		vp_node.set_input_as_handled()
		if not e.pressed or e.echo or e.alt_pressed or e.meta_pressed or e.ctrl_pressed:return
		match e.keycode:
			KEY_ESCAPE,KEY_BACK:
				request_close()
			KEY_LEFT,KEY_PAGEUP:
				step(-1)
			KEY_RIGHT,KEY_PAGEDOWN:
				step(1)
		return
	# 右键转镜、中键与滚轮缩放全部吞掉；左键与触屏留给 GUI 按钮，空白处由 backdrop STOP 拦截。
	if e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT:
		vp_node.set_input_as_handled()

func _unhandled_input(_e:InputEvent)->void:
	if not is_inside_tree() or is_queued_for_deletion() or not is_open():return
	var vp_node:=get_viewport()
	if vp_node!=null:vp_node.set_input_as_handled()
