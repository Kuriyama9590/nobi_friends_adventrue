extends Node2D
## 小院、窗台和摊位。按键只提交当前一步，离开后可在原地点重访。
signal changed(title: String,line: String,choices: Array)
signal finished
signal sound(key: String)
const Actor=preload("res://actor/actor.gd")
const Friend=preload("res://actor/actor.tscn")
const Yard=preload("res://world/yard.gd")
const Outfit=preload("res://old_boat/trail_outfit.gd")
const WORK := {
	"04":["失物接待处","邮车上捡到一条围巾，织边里藏着一朵花。","翻看织边","就是这条！Nobi，来，围上试试。","scarf"],
	"09":["粮仓 · 地秤","指针还在零位。麦袋的扎口已经系紧。","放上麦袋","十斤整。带上秤单，交到磨坊一楼的接粮台。","scale"],
	"10":["邮车棚","车夫换好了马，车尾还留着一个放信袋的位置。","挂好邮袋","袋口朝里，过桥时信就不会掉出来了。","mailbag"],
	"14":["冰市公摊","饼卖两枚，收了五枚。找几枚？","找三枚","找三枚！第一笔账记好啦。","market"],
	"15":["栗子摊","十五颗热栗子，装成五小袋。每袋要一样多。","夹起三颗","一人一袋。杂货摊有件一碰就响的小玩具。","chestnuts"],
	"16":["杂货摊","绒球里藏着一枚铜铃。摊主愿意拿它换一小袋栗子。","用一袋栗子换","听！轻轻摇两下就响了。","toy"],
	"18":["果园棚","昨天的落果和刚下树的混在了一起。哪一只果梗还带着嫩叶？","挑带叶子的","苹果装好啦！我们去春饼铺吧。","apple"],
	"22":["旧渠小闸","闸板把小渠拦住，落叶在水边打转。","提起小闸","水流变快了，第一片叶子已经漂到下游。","gate"],
	"23":["老柳树","树洞里夹着一角信封，柳枝挡住了邮戳。","拨开柳枝","「最先冒芽的那根枝条，替我留着。」纸背夹了一颗小种子。","willow"],
	"F2":["街心院 · 红信箱","邮旗翘起来了，有人从门缝里塞进一封信。","打开信箱","信上画着两张挤得满满的小床，旁边还画了一只面包篮。","mail"],
	"F3":["上游 · 野薄荷","带锯齿的小叶子上，挂着圆滚滚的露水。","轻揉叶尖","爪子上凉凉的……啊、啊嚏！","mint"],
	"F4":["缓水弯 · 漂流瓶","一只小玻璃瓶卡在芦苇里，里面的纸条卷得很紧。","拔开软木塞","「明天，冰市公摊见。」落款是一只画歪了的纸船。","bottle"],
	"F5":["旧邮路 · 路牌","牌面写着去镇里的大路，背后还有一道旧刻痕。","翻过路牌","一条细线绕到磨坊背后，沿小径向北就能看见双钟楼。","sign"],
	"F6":["林下 · 树桩","断面上有一圈一圈浅色的年轮。","顺着纹路数","数到最外面一圈，发现一串小爪印。","stump"],
	"Y1":["冰市回铃","这页只记冰市摊位。驿站的旅客要在上游另行核对。","核对冰市名册","冰市这一页核完了，回铃只应了这一处。","Y1"],
	"Y2":["管事房 · 告示栏","上层是昨天的摊位单，纸角被风掀起来。","揭开上页","下一班先接公摊，再替栗子摊收起遮棚。","Y2"],
	"Y3":["管事房 · 失物筐","红绒球和半截围巾下面好像还有东西。","翻开围巾","一只落单的手套！收摊后送去公会隔壁的失物接待处。","Y3"],
	"Y4":["管事房 · 树下长凳","长凳在侧院树荫下。坐这儿正好能看见河堤。","坐下来","看，那两个孩子抱着栗子，跑到南桥去了。","Y4"],
	"Y5":["驿站回铃","旅客名册上有一处折角。冰市那份名册留在管事房。","核对旅客名册","驿站这边已点清。两份回执分别收着。","Y5"]
}
const HOUSE_NAMES := ["磨坊工","织工","邮车夫","守钟人","送货人","修渠人","木匠","老奶奶","花农","摊主","果农","船户"]
const THANKS := ["麦子磨得细，饼边才会这么脆。","拿块花布包着，给下一家也留点热乎气。","明早我正好带着它上路。","隔着钟声也闻到饼香了。","你们也跑了一天，来歇脚吗？","先洗洗手，我刚从渠边回来。","这只木盘你们拿去用。","给你们的饼，奶奶也留好啦。","等花开了，也给你们送一束。","我认得，这是北桥那家的手艺。","尝出来了，有我们园里的苹果！","灯别熄，等船靠岸一起吃。"]
var id: String
var flags: Dictionary
var info: Array
var done := false
var home := false
var age:=0.0
var stage:=0
var count:=0
var options:=[]
var seated: Array[Actor]=[]


func begin(key: String,state: Dictionary) -> void:
	id=key
	flags=state
	home=id.begins_with("H")
	if home:
		var i:=id.substr(1).to_int()-1
		info=[HOUSE_NAMES[i]+"家","门廊里放着一只干净的木盘。","敲敲门",THANKS[i],id]
	else: info=WORK[id]
	if id=="Y4":
		for i in 5:
			var actor: Actor=Friend.instantiate()
			actor.set_hero(Actor.HEROES[i])
			actor.position=Vector2(-78+i*39,8)
			actor.scale=Vector2.ONE*.202*Yard.RATIO[i]
			add_child(actor)
			if flags.get("scarf",false):
				var scarf:=Outfit.Kerchief.new()
				actor.neck.add_child(scarf)
				scarf.setup(i,actor.position)
				scarf.show()
			seated.append(actor)
			actor.hide()
	done=flags.get(info[4],false)
	if id=="15": count=5 if done else int(flags.get("packets",0))
	_prompt()


func _prompt(note := "") -> void:
	var message: String=info[3] if done else info[1]
	options=["离开"] if done else [info[2],"离开"]
	if home:
		if not done and stage==1:
			message="来啦！热饼放在木盘上就好。"
			options=["递上春饼","留到下次"]
		if flags.get("away",false):
			if done: message="包好春饼留在门廊，等主人回来就能看见。"
			elif stage==1: message="还没下工。窗边的木盘上留了张写着「放在这里」的纸条。"
	if id=="14" and not done: options=["找两枚","找三枚","找四枚","离开"]
	if id=="15" and not done:
		message="已经装好 %d / 5 袋。还剩 %d 颗栗子。"%[count,15-3*count]
		options=["再装三颗","装好剩下的","离开"]
	if id=="16" and done: options=["再摇两下","离开"]
	if id=="18" and not done: options=["挑带叶子的","挑开裂的","离开"]
	if id=="22": options=["放下小闸" if done else "提起小闸","离开"]
	if id=="Y4":
		options=["起来走走"] if done else ["坐下来","离开"]
		if done and (flags.minute>=1260 or flags.minute<300): message="树梢漏下一点月光，长凳旁只剩一小片栗子壳。"
	if note!="": message=note
	changed.emit(info[0],message,options)


func choose(index: int) -> void:
	if index<0 or index>=options.size(): return
	if index==options.size()-1:
		finished.emit()
		return
	age=0
	if home and stage==0:
		stage=1
		sound.emit("creak")
		_prompt()
		return
	if id=="14" and index!=1:
		_prompt("多了一枚。把五枚摆开，先数出两枚饼钱。" if index==2 else "还差一枚。先把两枚饼钱推到左边。")
		return
	if id=="18" and index==1:
		_prompt("这只磕破了，留给果农熬酱。再看看另一只。")
		return
	if id=="15":
		count=5 if index==1 else count+1
		flags.packets=count
		if count<5:
			sound.emit("token")
			_prompt()
			return
	if id=="16" and not done and not flags.get("chestnuts",false):
		_prompt("还没有栗子。先去旁边的栗子摊帮忙装袋吧。")
		return
	done=not done if id=="22" else true
	if id!="Y4": flags[info[4]]=done
	if id=="Y1": flags.market_checked=true
	if id=="Y5": flags.station_checked=true
	if id=="16": flags.traded=true
	sound.emit("bell1" if id in ["Y1","Y5","16"] else "creak" if id=="22" else "token")
	_prompt()


func _process(dt: float) -> void:
	age+=dt
	if id=="Y4" and done:
		for actor in seated:
			actor.sample("idle",fposmod(age*.44+actor.position.x*.02,1.),false,false,false)
			actor.body.position.y+=7
			for bone in ["LeftFoot","RightFoot"]: actor.body.get_node(bone).position.y-=6


func bench(site: Node2D,detail: float) -> float:
	if not done: return 1.
	var amount:=smoothstep(.0,.51,age)*detail
	for actor in seated:
		var parent: Node=self if amount<=0 else site
		if parent!=actor.get_parent(): actor.reparent(parent,false)
		actor.visible=amount>.34
		actor.modulate.a=smoothstep(.34,.9,amount)
		actor.position.y=8.-8.*sin(amount*PI)
	return 1.-smoothstep(.0,.34,amount)
