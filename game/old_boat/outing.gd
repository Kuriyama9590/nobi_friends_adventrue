extends RefCounted

## 河岸的自由活动与小船委托各记各的进度。三个浅滩的物件不会顶替找零木片。
const River = preload("res://old_boat/riverside.gd")
const MELODY := [1,2,0]
const BELLS := ["红铃","黄铃","蓝铃"]
const NAMES := {
	"bakery":"烤一张春饼","chime":"试试三只风铃","press":"拓一张芽纹",
	"orchard":"摇摇苹果树","lookout":"转动望远镜","spring":"听泉水",
	"drift":"翻找石缝","rushes":"拨开芦苇","bend":"捡起闪光的东西",
}
const FINDS := {
	"drift":["Bobo","一颗黄玻璃珠，卡在石头缝里。看，我把它推出来了！"],
	"rushes":["Banban","芦苇根底下这颗红的，差一点儿把它当成果子了。"],
	"bend":["Yesbi","一颗蓝的！放在水里，几乎看不见啦。"],
}
var world: River
var notes := PackedStringArray()
var solved := false
var returned := false
var apple_roll := false
var _chord := -1.0
signal sound(key: String)


func _init(river: River) -> void:
	world = river


func action(id: String) -> String:
	match id:
		"camp": return "收起风巾" if world.outfit.worn else "围上五色风巾"
		"sluice": return "放下闸门" if world.sites[id].active else "提起闸门"
		"net":
			if returned: return "看看纸船"
			if world.inspected.size() == 3: return "把玻璃珠送回纸船"
			return "读纸船上的字" if world.searching else "捞起小纸船"
	return NAMES.get(id,"")


func at_site(id: String) -> Array:
	if River.POOLS.has(id):
		world.inspected[id] = true
		world.pearls[id].hide()
		world.motion.ripple(River.POOLS[id],0.8)
		sound.emit("glass")
		var line: Array = FINDS[id]
		var hint := "玻璃珠  %d / 3   ·   Tab 地图上有剩下的闪光。" % world.inspected.size()
		if world.inspected.size() == 3: hint = "三颗都在这里啦。送回南桥下游的芦苇湾吧。"
		return [line[0],line[1],hint]
	var site = world.sites[id]
	match id:
		"camp":
			site.active = true
			if world.outfit.toggle():
				return ["Bobo","诺比，低一下头。好啦，五条风巾，一人一条。","跑两步试试看。再和营地互动可以收起风巾。"]
			return ["Yesbi","都叠好啦。下次来，我还要系蓝的！","在营地可以重新围上。"]
		"spring":
			site.active = true
			_chord = 0.0
			return ["Bibi","听见了吗？水珠落下来的时候，石头也跟着亮了。","黄、蓝、红。去东岸的风铃架试试这三声。"]
		"lookout":
			site.active = not site.active
			if site.active:
				return ["Nobi","一、二、三……七颗。最末那一颗，好像在跟船上的灯眨眼睛。","把镜筒转回来，就能再看见湖面。"]
			return ["Banban","湖里也有一模一样的七颗。"]
		"bakery":
			site.active = true
			sound.emit("creak")
			if world.sites["orchard"].active:
				apple_roll = true
				return ["Bobo","把苹果切薄一点，趁饼还热就卷进去。小心烫！","苹果春饼做好了，去老河道西边的野餐布分着吃吧。"]
			return ["Nobi","好香啊……要是里面再夹一片脆脆的苹果呢？","东岸往南有一片果园。"]
		"orchard":
			site.active = false
			site.active = true
			world.outfit.celebrate(id)
			sound.emit("token")
			return ["Yesbi","接住啦！这边红红的，翻过来还是青的。","把苹果带到北桥东边的春饼铺试试。"]
		"press":
			site.active = true
			world.outfit.celebrate(id)
			sound.emit("token")
			return ["Yesbi","哎，纸上也长出一棵小芽了！","让印泥晾一会儿，夹进手记。"]
		"sluice":
			site.active = not site.active
			sound.emit("creak")
			if site.active: return ["Banban","闸门抬起来啦！看那片叶子，一下子跑到前头去了。","沿着河往南，过了南桥就是芦苇湾。"]
			return ["Banban","慢慢放下去……好了，水花也小了。"]
		"net":
			site.active = true
			if returned: return ["Bibi","纸船稳稳地靠在这里，三颗玻璃珠都在。"]
			if world.inspected.size() == 3:
				world.searching = false
				returned = true
				site.windows = true
				_chord = 0.0
				return ["Nobi","黄的、蓝的、红的。好啦，三扇小舷窗又亮了！","这三种颜色……去东岸的风铃架敲敲看。"]
			world.searching = true
			return ["Bibi","上面写着，谁捡到我的三扇小窗户了？旁边画了三颗玻璃珠。","沿河看看三处浅滩。按 Tab 找地图上闪光的地方。"]
		"chime":
			notes.clear()
			return ["Bibi","你来敲，我听着。","按颜色敲三声。西边的泉眼里藏着曲子。",BELLS]
	return []


func strike(index: int) -> Array:
	world.sites["chime"].ring(index)
	sound.emit("bell"+str(index))
	notes.append(BELLS[index])
	var text := "  ·  ".join(notes)
	if notes.size() < 3: return ["Bibi",text,"再敲 %d 声。" % (3-notes.size()),BELLS]
	for i in 3:
		if notes[i] != BELLS[MELODY[i]]:
			return ["Nobi",text+"……好像差了一点。","到泉眼去听听，或者再试一次。"]
	solved = true
	world.sites["chime"].active = true
	return ["Bibi","对了！连最后一滴水落下来的声音都一样。","三声风铃，记进今天的手记。"]


func advance(delta: float) -> void:
	if _chord < 0: return
	var i := floori(_chord/0.68)
	_chord += delta
	if i != floori(_chord/0.68) or (_chord == delta and delta > 0):
		var note := floori(_chord/0.68)
		if note >= 3: _chord = -1
		else: sound.emit("bell"+str(MELODY[note]))
