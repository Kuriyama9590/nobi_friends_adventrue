extends "res://mill_3d/town/moments_stage.gd"

## 浅滩与纸船共享三颗玻璃珠。开始找、拾起、装回三个操作分别写进镇上的进度。
const COLORS := ["yellow","blue","red"]
const NAMES := ["黄","蓝","红"]
const SEARCH := ["推开圆石","捧起水花","拨开芦苇"]
var bead := -1
var played := 0
# 指针控制线的张力，进度和剩余时间单独结算。
const LIMIT:=12.
const HALF_ZONE:=.158
var holding:=false
var force:=.24
var target:=.52
var progress:=0.


func start() -> void:
	match id:
		"21":
			_cast_line()
		"boat":
			if flags.get("returned"):
				_windows()
			elif not flags.get("searching"):
				show_line("found","芦苇湾 · Bibi","那边有一只小纸船，帆上好像还写了字。",["捞起纸船","返回"])
			elif _count() == 3:
				show_line("ready","芦苇湾 · Nobi","三颗都找齐了。看，刚好对得上这三个小圆洞。",["装回玻璃珠","返回"])
			else: _clue()
		_:
			bead = COLORS.find(id)
			var title: String = ["石缝浅滩 · Bobo","缓水弯 · Yesbi","芦苇根 · Banban"][bead]
			if flags.get(id) or flags.get("returned"):
				show_line("empty",title,"这处浅滩已经找过了。",["返回"])
			elif not flags.get("searching"):
				show_line("empty",title,"这里有东西闪了一下。先看看芦苇湾那只纸船吧。",["返回"])
			else:
				show_line("search",title,["这两块石头挨得真紧。","蓝蓝的一点，跟水一个颜色。","芦苇底下好像藏着一颗红果子。"][bead],[SEARCH[bead],"返回"])


func _cast_line() -> void:
	holding=false
	force=.24
	progress=0.
	target=.52
	show_line("cast","河边钓台 · Nobi","嘘……等红浮子沉下去。",["收线","收竿"])


func _count() -> int:
	var total := 0
	for key in COLORS:
		if flags.get(key): total += 1
	return total


func _clue() -> void:
	show_line("clue","芦苇湾 · Bibi","帆上写着「谁捡到了我的三扇小窗户？」去浅滩找找，还差 %d 颗玻璃珠。"%(3-_count()),["去找玻璃珠"])


func _windows() -> void:
	show_line("lit","芦苇湾 · Bibi","黄、蓝、红，三扇小窗都亮了！像不像泉水的那三声？",["再听一遍","返回"])


func take(_index: int) -> void:
	match mode:
		"cast": _missed(false)
		"bite":
			holding=true
			show_line("reel","河边钓台 · Nobi","让指针留在绿区，慢慢收线。",["提竿","收竿"])
		"reel": holding=true
		"weed","fish": _cast_line()
		"found":
			flags.searching = true
			sound.emit("token")
			_clue()
		"ready","lit":
			flags.searching = false
			flags.returned = true
			played = 0
			show_line("fill","芦苇湾 · Bibi","一颗，两颗……别让最后一颗又滚下去了！",["跳过","返回"])
		"fill": _windows()
		"search":
			flags[id] = true
			sound.emit("glass")
			var hint := "回芦苇湾，把小窗装上吧。" if _count() == 3 else "再去别处看看。"
			show_line("picked","浅滩 · 玻璃珠 %d / 3"%_count(),"找到一颗%s玻璃珠！"%NAMES[bead]+hint,["收好返回"])


func _missed(late: bool) -> void:
	holding=false
	show_line("weed","河边钓台 · Nobi",("鱼儿游走了。" if late else "收得太早了。")+"只钓到一根水草。",["再试一次","收竿"])


func animate(delta: float) -> void:
	if id=="boat" and mode=="fill":
		while played < 3 and age >= 0.57+played*0.59:
			sound.emit("bell"+str(TUNE[played]))
			played += 1
		if age >= 2.45: _windows()
	if id!="21": return
	if mode=="cast" and age+1e-9>=1.9:
		var extra:=age-1.9
		sound.emit("glass")
		show_line("bite","河边钓台 · Nobi","咬钩啦！",["收线","收竿"])
		age=maxf(0,extra)
	if mode=="bite" and age+1e-9>=2.7: _missed(true)
	if mode!="reel": return
	# 每次最多积分 1/120 秒，避免帧率低时跳过绿色区间或最后一秒。
	var cursor:=age-delta
	var until:=minf(age,LIMIT)
	while cursor<until:
		var dt:=minf(1./120.,until-cursor)
		cursor+=dt
		force=clampf(force+(.67 if holding else -.5)*dt,0,1)
		target=.52+.18*sin(cursor*1.7)+.065*sin(cursor*3.1)
		progress=clampf(progress+(.265 if in_zone() else -.054)*dt,0,1)
		if progress>=1.:
			holding=false
			sound.emit("token")
			show_line("fish","河边钓台 · Nobi","小银鱼！好啦，放你回去。",["再钓一次","收竿"])
			return
	if age+1e-9>=LIMIT: _missed(true)


func in_zone() -> bool:
	return absf(force-target)<=HALF_ZONE
