extends "res://snow_street/kitchen_baking.gd"
## 手帐里的摆盘画。只从配方取值，食谱缩略图不访问相册，未知的自由配方不提前展示。
const Recipes = preload("res://snow_street/kitchen_recipes.gd")
const Cake = preload("res://snow_street/kitchen_cake.gd")
var _whole: Cake
var plan:Dictionary
var thumbnail:=false
var sliced:=false
var slice_id:=-1

func setup(p:Dictionary,cut:bool,phone:bool,small:=false)->void:
	plan=p.duplicate(true)
	thumbnail=small
	sliced=cut
	custom_minimum_size.y=0 if small else (176 if phone else 126)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_whole):
		remove_child(_whole)
		_whole.queue_free()
		_whole=null
	# 方模和手挤的花纹沿用实际裱花位置。盒里的单片依旧画切面。
	if not cut and Recipes.valid(plan) and Recipes.cake_body(plan) and (plan.mold=="方形" or plan.has("art") or plan.filling==""):
		_whole=Cake.new()
		_whole.setup(plan,false,phone)
		_whole.custom_minimum_size=Vector2.ZERO
		add_child(_whole)
		_whole.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	queue_redraw()

# 饭盒预览只取这一块上的装饰，保持画片和原始配方不变。
func _slice_plan()->Dictionary:
	if slice_id<0:return plan
	var local:=plan.duplicate()
	var decor:=[]
	for i in plan.decor.size():
		var at:=Vector2.UP.rotated(i*TAU/6.)*67.
		if Cake._portion_for(plan.mold,at)==slice_id:decor.append(plan.decor[i])
	local.decor=decor
	var marks:=[]
	for mark:Dictionary in plan.get("art",{}).get("marks",[]):
		var at:=Vector2(mark.x,mark.y)*.1
		if Cake._portion_for(plan.mold,at)!=slice_id:continue
		if mark.kind==Recipes.SNOW_SIGN:marks.push_front(mark)
		else:marks.append(mark)
	local.art={"marks":marks}
	return local

func _draw()->void:
	if _whole!=null:return
	if not Recipes.valid(plan):return
	var result:=Recipes.resolve(plan)
	if result.is_empty():return
	var width:=105. if thumbnail else 126.
	var zoom:=minf(size.x,size.y)/width
	if zoom<=0.:return
	draw_set_transform(size*.5,0.,Vector2.ONE*zoom)
	if in_box:
		# 透过饼干缺口能看到垫纸。沿模具边缘压一层薄影，避免星星底下多出一只圆碟。
		if result.dish in ["姜饼","手工小饼干"]:
			draw_set_transform(size*.5+Vector2(1,3)*zoom,0.,Vector2.ONE*zoom)
			_cookie_layer(plan.finish,"67351239",1.)
			draw_set_transform(size*.5,0.,Vector2.ONE*zoom)
		elif plan.method in ["煮汤","热饮","搅打"]:
			_oval(Vector2(1,8),37,33,"6835161c",.04)
		elif result.portions==1 and result.dish not in ["苹果兔子","胡萝卜花","海苔卷","烤蔬菜串"]:
			_oval(Vector2(1,24),28,10,"68351615",-.04)
	elif not thumbnail:
		_disc(Vector2(0,4),56,"d5bb92")
		_disc(Vector2.ZERO,56,"fffdf4")
		draw_arc(Vector2.ZERO,49,0,TAU,64,Color("83b49a"),2.,true)
		for signum in [-1,1]:
			_disc(Vector2(signum*40,28),3.2,"fffdf4")
			_disc(Vector2(signum*40,28),2.35,"db7256")
	else:
		_disc(Vector2(0,2),49,"c6ad81")
		_disc(Vector2.ZERO,49,"fffdfa")
		draw_arc(Vector2.ZERO,47,0,TAU,40,Color("78a894"),2.7,true)
	match result.dish:
		Recipes.DARK:_dark(result.mishap,plan)
		Recipes.BASE_NAME:
			if sliced:_cake_slice(_slice_plan())
			else:
				_oval(Vector2(0,6),36,26,CRUST)
				_oval(Vector2(0,2),36,27,TOAST)
				_oval(Vector2(0,-7),36,26,"ffda8a")
				for i in 18:
					var pt:=Vector2.UP.rotated(i*2.4)*(17.+i*.81)
					_disc(Vector2(pt.x,pt.y*.65-7),1.5,"eaa154")
				_face(Vector2(0,-6),2.)
		Recipes.SUNKEN:
			_disc(Vector2.ZERO,40,"c47d44")
			_disc(Vector2.ZERO,35,"f6ba64")
			_disc(Vector2.ZERO,23,"a56338")
			_disc(Vector2(0,3),18,"b8723d")
			_path([-19,-26,-10,-21,-13,-15,-6,-11],"814329",2.6)
		_:
			if sliced and result.portions>1:_cake_slice(_slice_plan())
			elif not _savory(result.dish,plan):_bakery(result.dish,plan)
