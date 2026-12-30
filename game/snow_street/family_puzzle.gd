extends RefCounted
## 一张未收完的拼图跟着家庭存档。相册与作品册只记原编号，不复制像素或本机路径。
const Diary=preload("res://snow_street/family_diary.gd")
const Craft=preload("res://snow_street/family_craft.gd")
const Choices=preload("res://snow_street/companion_choices.gd")
const Travel=preload("res://snow_street/travel_post.gd")
const HOME_CARDS:=["晴雪小屋","夜市亮灯","河湾散步"]
const BASE_COUNT:=3
const SCENES:=HOME_CARDS+Travel.TITLES
const SIZES:=[6,12]
const MAX_STEPS:=999999
var board:Dictionary={}
var clears:=[0,0]
var message:=""

static func unlocked(mail,index:int)->bool:
	if index not in range(SCENES.size()):return false
	return index<BASE_COUNT or Travel.collected(mail,index-BASE_COUNT)

func save()->Dictionary:
	if board.is_empty() and clears==[0,0]:return {}
	return {"version":2 if board.has("work") else 1,"board":board.duplicate(true),"clears":clears.duplicate()}

static func _count(value:Variant)->bool:
	return value is int and value>=0 and value<=MAX_STEPS

static func _valid_state(data:Dictionary)->bool:
	if data.size()!=(8 if data.has("work") else 7) or not data.has_all(["scene","photo","pieces","moves","who","hints","peeks"]):return false
	if not data.scene is int or data.scene<0 or data.scene>=SCENES.size():return false
	if not data.photo is String or (data.photo!="" and not Diary._photo_id(data.photo)):return false
	if data.has("work"):
		if not data.work is int or data.work<0 or data.work>=Craft.MAX_ARCHIVE:return false
		if data.scene!=0 or data.photo!="":return false
	if not data.pieces is Array or data.pieces.size() not in SIZES:return false
	var n:int=data.pieces.size()
	for part in data.pieces:
		if not part is int or part<0 or part>=n or data.pieces.count(part)!=1:return false
	if not _count(data.moves) or not _count(data.hints) or not _count(data.peeks):return false
	if not data.who is Array or (not data.who.is_empty() and not Diary._valid_people(data.who)):return false
	if data.moves>0 and data.who.is_empty():return false
	if data.hints>0 and data.who.size()<2:return false
	if data.moves==0 and (data.pieces==range(n) or (data.hints==0 and not data.who.is_empty())):return false
	return true

func restore(data:Variant)->bool:
	if not data is Dictionary:return false
	if data.is_empty():
		board={}
		clears=[0,0]
		message=""
		return true
	if data.size()!=3 or not data.get("version") is int or data.version not in [1,2]:return false
	if not data.get("clears") is Array or data.clears.size()!=2:return false
	for wins in data.clears:
		if not _count(wins):return false
	if not data.get("board") is Dictionary:return false
	if (data.version==2)!=data.board.has("work"):return false
	if not data.board.is_empty():
		if not _valid_state(data.board):return false
		var n:int=data.board.pieces.size()
		if data.board.pieces==range(n) and data.clears[SIZES.find(n)]==0:return false
	board=data.board.duplicate(true)
	clears=data.clears.duplicate()
	message=""
	return true

func size()->int:
	return 0 if board.is_empty() else board.pieces.size()

func placed()->int:
	var total:=0
	for slot in size():
		if board.pieces[slot]==slot:total+=1
	return total

func solved()->bool:
	return not board.is_empty() and placed()==size()

static func available(sim)->String:
	var days=sim.days
	if not days.purse.unlocked or not days.tale.at_leisure():return "圣诞午饭后再来拼吧。"
	if days.games.active():return "还在躲猫猫，先找到伙伴吧。"
	if sim.actor().zone not in [1,2]:return "回到家里再摊开拼图吧。"
	if sim.story>0. or sim.meeting or days.night.playing() or sim.actor().stair>=0. or not Choices.free_to_play(sim.actor()):
		return "等手上的事忙完，再接着拼。"
	return ""

static func picture(sim,id:String)->String:
	for photo:Dictionary in sim.days.photos:
		if photo.id==id:return str(photo.label)
	return ""

func title(sim)->String:
	if board.is_empty():return ""
	if board.has("work"):return sim.days.craft.label(board.work)
	if board.photo=="":return SCENES[board.scene]
	var name:=picture(sim,board.photo)
	return "相册留影" if name.is_empty() else name

func _fail(text:String)->bool:
	message=text
	return false

func start(sim,n:int,scene:int,photo:="",replace:=false,work:=-1)->bool:
	var lock:=available(sim)
	if not lock.is_empty():return _fail(lock)
	if not board.is_empty() and not solved() and not replace:return _fail("桌上还有一幅没拼完。")
	if n not in SIZES or scene not in range(SCENES.size()):return _fail("换一幅画试试吧。")
	if work < -1:return _fail("在作品册里挑一件做好的手作吧。")
	if work>=0:
		var original:Dictionary=sim.days.craft.entry(work)
		if scene!=0 or photo!="" or original.is_empty():return _fail("在作品册里挑一件做好的手作吧。")
		if original.design.photo!="" and not sim.days.photos.any(func(pic):return pic.id==original.design.photo):
			return _fail("相册里没有找到这件手作的底图。")
	if scene>=BASE_COUNT and not unlocked(sim.days.mail,scene):return _fail("先在信箱拆开这张明信片吧。")
	if photo!="" and (not Diary._photo_id(photo) or picture(sim,photo).is_empty()):return _fail("相册里没有找到这张照片。")
	# 单个置换环让开局没有归位的碎片。任意两块都能互换，每盘都有解。
	var pieces:=range(n)
	var rng:=RandomNumberGenerator.new()
	rng.randomize()
	for i in range(n-1,0,-1):
		var j:=rng.randi_range(0,i-1)
		var temp:int=pieces[i]
		pieces[i]=pieces[j]
		pieces[j]=temp
	board={"scene":scene,"photo":photo,"pieces":pieces,"moves":0,"who":[],"hints":0,"peeks":0}
	if work>=0:board.work=work
	message=""
	sim.days.wave+=1
	return true

func _can_move(sim)->bool:
	var lock:=available(sim)
	if lock!="":return _fail(lock)
	if board.is_empty() or solved():return _fail("这幅已经收好了。")
	return true

func _include(who:int)->void:
	if who not in board.who:board.who.append(who)

func swap(sim,first:int,second:int)->bool:
	if not _can_move(sim):return false
	if first==second or first<0 or first>=size() or second<0 or second>=size():return _fail("点两块不同的拼图来交换。")
	var temp:int=board.pieces[first]
	board.pieces[first]=board.pieces[second]
	board.pieces[second]=temp
	_include(sim.selected)
	board.moves=mini(board.moves+1,MAX_STEPS)
	message=""
	sim.days.wave+=1
	if solved():
		var k:=SIZES.find(size())
		clears[k]=mini(clears[k]+1,MAX_STEPS)
		var names:=PackedStringArray()
		for hero:int in board.who:names.append(sim.HEROES[hero])
		message="最后一块也放好啦！"
		var detail:="%s 拼好了《%s》，一共 %d 块。"%["、".join(names),title(sim).left(38),size()]
		sim.days.diary.record(sim,"家庭拼图",board.who,detail)
	return true

func peek(sim)->bool:
	if not _can_move(sim):return false
	board.peeks=mini(board.peeks+1,MAX_STEPS)
	message=""
	sim.days.wave+=1
	return true

func helpers(sim)->Array:
	var result:=[]
	if board.is_empty() or solved() or available(sim)!="":return result
	for i in 5:
		if i!=sim.selected and Choices.near(sim,sim.selected,i) and Choices.free_to_play(sim.people[i]):
			result.append(i)
	return result

func hint(sim,friend:int,selected:=-1)->Array:
	if not _can_move(sim):return []
	if friend not in helpers(sim):
		_fail("等伙伴来到身边再问问吧。")
		return []
	var slot:=selected
	if slot<0 or slot>=size() or board.pieces[slot]==slot:
		for i in size():
			if board.pieces[i]!=i:
				slot=i
				break
	_include(sim.selected)
	_include(friend)
	board.hints=mini(board.hints+1,MAX_STEPS)
	message=sim.HEROES[friend]+" 指了指这两块，试试把它们对调。"
	sim.days.wave+=1
	return [slot,board.pieces[slot]]
