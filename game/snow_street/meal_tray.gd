extends Node3D
## 共用餐具，根节点放在双手中央。杯、碗、甜点碟各有独立轮廓。
const DRINKS=["牛奶","草莓牛奶","热可可","热柚子茶","鹿角奶茶","珍珠奶茶","草莓奶昔","松风煎茶","松风热茶","橘子汽水","青岚龙井","桂花乌龙","陈皮白茶","石磨豆浆","半刻美式","焦糖拿铁","手冲雪顶"]
const SOUPS=["胡萝卜浓汤","灯下砂锅","热汤面","雪灯关东煮","关东煮","酱油拉面","大排档炒饭"]
var cups:=[]
var since:=-1.
var drinking:=false

func set_table(art,item:String,ids:Array,now:float)->void:
	clear()
	since=now
	drinking=item in DRINKS
	var key:String={"鹿角奶茶":"Tea","珍珠奶茶":"Tea","草莓奶昔":"Berry","灯下砂锅":"Pot","栗子糕":"Cake","草莓夹心蛋糕":"Strawberry"}.get(item,"")
	var source:Node3D=art.rooms.get_node("Tableware/"+key) if key!="" else null
	var berry:=item.contains("草莓")
	var colour:="ee7875" if berry else ("ffdfa6" if item.contains("奶") else "935333")
	for i in 5:
		var prop:=Node3D.new()
		add_child(prop)
		cups.append(prop)
		prop.visible=i in ids
		if not prop.visible:continue
		if source:
			var model:Node3D=source.duplicate()
			var k:=.48 if drinking else .32
			model.scale=Vector3.ONE*k
			model.position.y=-.111 if drinking else -.065
			# 复制的是烘焙批次，随手移动时切到当前商店材质。
			for batch in model.find_children("*","MultiMeshInstance3D",true,false):
				batch.material_override=art.get_parent().surface
			prop.add_child(model)
			continue
		var colors:={"Ceramic":["b8463e","458493","306153","e59833","f47d43"][i]}
		var label:="随身小汤碗"
		if drinking:
			label="随身马克杯"
			colors.Drink=colour
		elif item not in SOUPS:
			label="随身点心碟"
			var fruit:=item in ["苹果","草莓","红枣干","糖葫芦","苹果糖"]
			var pale:=item in ["饭团","草莓大福","月兔团子","三色团子","嫩豆腐"]
			colors.Snack="d84637" if fruit else ("fff2d4" if pale else "e59e51")
			colors.Garnish="83b651" if fruit else "ed6550"
		prop.add_child(art.supper.piece(label,colors))

func clear()->void:
	for tray in cups:tray.queue_free()
	cups.clear()
	since=-1.

func pose(i:int,base:Vector3,yaw:float,ratio:float,lift:float)->void:
	var tray:Node3D=cups[i]
	tray.position=base+Vector3(0,.34+.20*lift,.47-.045*lift).rotated(Vector3.UP,yaw)*ratio
	tray.rotation=Vector3(.34*lift if drinking else .08*lift,yaw,0)
	tray.scale=Vector3.ONE*ratio
