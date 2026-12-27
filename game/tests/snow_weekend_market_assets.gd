extends SceneTree
## 只读取已打包的模型，复查手帐里的换色、商品和文字挂点。
const Art=preload("res://snow_street/weekend_market_art.gd")
const Market=preload("res://snow_street/weekend_market.gd")
const Cast=preload("res://nobi_study/friend_models.gd")
const COUNTS={"Stall":40,"Carrot":12,"Strawberry":12,"Craft":7,"Meal":9,"WholeCake":18,"CakeSlice":44}
const FLAVORS={"双层奶油蛋糕":"fef6dd","可可夹心蛋糕":"955231","草莓奶油蛋糕":"f09393","苹果夹心蛋糕":"f4c359","胡萝卜蛋糕":"e89141"}
var checks:=0
var failed:=0
var art:=Art.new()
var market:=Market.new()
var game:={"surface":ShaderMaterial.new(),"strollers":[],"sim":{"HEROES":Cast.HEROES},"outdoors":Node3D.new()}

func _check(ok:bool,words:String)->void:
	checks+=1
	if not ok:
		failed+=1
		printerr("FAIL ",words)

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	_run.call_deferred()

func _read(branch:Node3D,title:String)->Dictionary:
	var colors:={}
	var count:=0
	for part:MultiMeshInstance3D in branch.find_children("*","MultiMeshInstance3D",true,false):
		var batch:=part.multimesh
		_check(batch.mesh is ArrayMesh and batch.use_custom_data and part.material_override==game.surface,title+" 共享网格与材质")
		var data:=batch.buffer
		for i in batch.instance_count:
			var offset:=16*i+12
			var paint:=Color(data[offset],data[offset+1],data[offset+2]).to_html(false)
			colors[paint]=colors.get(paint,0)+1
			count+=1
	_check(count==COUNTS[title],title+" 原实例数 "+str(count))
	return colors

func _show(kind:String,flavor:String,whole:bool,key:String)->Dictionary:
	var item:={"kind":kind,"flavor":flavor,"whole":whole}
	art._rebuild(game,market,[{"item":item,"price":17}])
	var dish:Node3D=art.display.get_node("Stock0")
	_check(dish.get_node("PriceText").get_child(0).text=="¥17",key+" 价签")
	return _read(dish,key)

func _run()->void:
	root.add_child(game.outdoors)
	art.install(game)
	market.cart=1
	market.owner=3
	_check(Art.Library.names(Art.Assets).size()==7,"七组挂件")
	for key in COUNTS:_check(Art.Library.names(Art.Assets).has(key),key)
	for i in [0,1,2,0]:
		market.cloth=i
		market.sign_id=i
		art._rebuild(game,market,[])
		var colors:=_read(art.display,"Stall")
		_check(colors.get(Art.CLOTH[i],0)==16,"摊布 "+str(i))
		_check(colors.get(Art.CHECK[i],0)==17,"格纹 "+str(i))
		_check(art.display.get_node("SignText").get_child(0).text==Market.SIGNS[i],"招牌 "+str(i))
		_check(art.display.get_node("OwnerText").get_child(0).text=="摊主  Banban","摊主木牌")
	for key in [["蔬果","胡萝卜","Carrot","e98732"],["蔬果","草莓","Strawberry","c93646"],["手作","手作","Craft","6ca59c"],["料理","胡萝卜浓汤","Meal","e6a850"]]:
		var paints:=_show(key[0],key[1],false,key[2])
		_check(paints.has(key[3]),key[1]+" 商品换装")
	for whole in [true,false]:
		var key:="WholeCake" if whole else "CakeSlice"
		var original:=Art.Library.make(Art.Assets,key,{"town":game.surface})
		var before:=_read(original,key)
		for flavor in FLAVORS:
			var colors:=_show("蛋糕",flavor,whole,key)
			_check(colors.get(FLAVORS[flavor],0)==(1 if whole else 10),key+" "+flavor)
		_check(_read(original,key)==before,key+" 换色不污染原件")
		original.free()
	game.outdoors.queue_free()
	await process_frame
	await process_frame
	print("snow_weekend_market_assets ",checks," checks, ",failed," failures")
	quit(int(failed>0))
