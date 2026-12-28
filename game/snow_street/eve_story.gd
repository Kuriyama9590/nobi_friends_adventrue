extends RefCounted
## 五段互动共用故事时间。生活时钟、进度与相册由外层持有，剧情里只认玩家刚才的动作。
const ORDER:=["scarf","star","book","photo","midnight"]
const TITLES:={"scarf":"一人一半","star":"怎么还剩这么多","book":"耳朵借我一下","photo":"往左一点","midnight":"先松一下"}
const HINTS:={
	"scarf":"Nobi 先给自己绕了两圈。",
	"star":"把饼干往旁边挪挪。",
	"book":"最后一行让耳朵挡住了。",
	"photo":"怎么少了一个？",
	"midnight":"快十二点了。"
}
# 手帐里留的是当事人的话。没看到的那一幕，只在夹页给操作线索。
const NOTES:={
	"shared":"Nobi　我才给你拆下来一圈，你怎么又给我围上啦？",
	"wrist":"Bobo　你还别说，这么一绕手倒是挺暖和的。",
	"big":"Nobi　你只咬了这么小一口，显得我的嘴好大呀。",
	"push":"Bobo　你让我多咬一口，怎么我一张嘴你就往回拿呀？",
	"turn":"Bibi　原来小熊睡着了也会帮我翻书呀。",
	"peek":"Yesbi　我才刚闭上眼睛，后面那段你再念一遍呗。",
	"center":"Banban　我让你们看镜头，怎么一个个都盯着我笑啊？",
	"catch":"Yesbi　我先接住你的，后来才一起摔下去的嘛。",
	"sit":"Banban　下回还是定十秒吧，差点把尾巴落在外头了。",
	"cheek":"Nobi　都过十二点了，怎么也得再抱我一下吧。",
	"hug":"Nobi　你刚才打了那么大个喷嚏都没松手。",
	"run":"Nobi　我还没问你疼不疼呢，你就问我要不要再来一次。"
}
const TIMES:={
	"scarf":{"give":2.2,"wait":3.8,"unwrap":2.3,"wrist":2.3,"tuck":2.2,"rest":1.5},
	"star":{"offer":1.6,"follow":4.0,"nibble":2.0,"flip":1.6,"choose":4.0,"big":3.6,"push":3.6,"chew":2.4,"rest":1.2},
	"book":{"read":2.8,"lift":1.25,"hold":2.9,"cover":1.2,"listen":3.1,"turn":2.9,"peek":2.9,"settle":1.5},
	"photo":{"invite":2.5,"frame":3.5,"turn":2.8,"pick":4.5,"rush":2.5,"snap":1.55,"after":2.5},
	"midnight":{"invite":2.4,"first":4.85,"apart":2.3,"ready":4.6,"second":4.85,"next":3.2,"group":4.4,"finish":2.2}
}
## 这五处会改变收尾。手动游玩必须等玩家主动选择；自动观看保留原默认收尾。
const BRANCHES:={
	"scarf/wait":"wrist",
	"star/choose":"big",
	"book/listen":"turn",
	"photo/pick":"sit",
	"midnight/ready":"cheek"
}
var scene:=""
var phase:=""
var clock:=0.
var elapsed:=0.
var result:=""
var joined:=false
var pull:=0.
var slide:=0.
var holding:=false
var again:=false
var finished:=false
var pending:=""
var auto_play:=false

func begin(which:String,encore:=false,automatic:=false)->void:
	scene=which
	result=""
	joined=false
	slide=0.
	pull=0.
	clock=0.
	again=encore
	auto_play=automatic
	finished=false
	change(TIMES[scene].keys()[0])

func change(next:String)->void:
	phase=next
	elapsed=0.
	holding=false
	pending=""

func u()->float:
	return clampf(elapsed/float(TIMES[scene][phase]),0.,1.)

func waiting_for_choice()->bool:
	return not auto_play and BRANCHES.has(scene+"/"+phase)

func step(dt:float)->void:
	if finished:return
	var span:=maxf(0.,dt)
	clock+=span
	if waiting_for_choice():
		# 对白与动作演到这一拍的末尾后继续走环境时钟，但绝不替玩家收尾。
		elapsed=minf(elapsed+span,float(TIMES[scene][phase]))
		return
	if holding and not choices().is_empty():
		# 只要在回应结束前按下就等到松手，别在按下和松开之间替玩家做选择。
		elapsed=maxf(elapsed,minf(elapsed+span,float(TIMES[scene][phase])*.97))
		return
	elapsed+=span
	if u()>=1.:advance()

func advance()->void:
	match scene:
		"scarf":
			match phase:
				"give":change("wait")
				"wait":
					result="wrist"
					change("wrist")
				"unwrap":change("tuck")
				"wrist","tuck":change("rest")
				"rest":finished=true
		"star":
			match phase:
				"offer":change("follow")
				"follow":change("nibble")
				"nibble":change("flip")
				"flip":change("choose")
				"choose":
					result="big"
					change("big")
				"big","push":change("chew")
				"chew":change("rest")
				"rest":finished=true
		"book":
			match phase:
				"read":change("lift")
				"lift":
					var wanted:=pending
					change("hold")
					holding=wanted=="held"
					if wanted=="release":elapsed=TIMES.book.hold-1.25
				"hold":change("cover")
				"cover":change("listen")
				"listen":
					result="turn"
					change("turn")
				"turn","peek":change("settle")
				"settle":finished=true
		"photo":
			match phase:
				"invite":change("frame")
				"frame":change("turn")
				"turn":change("pick")
				"pick":
					result="sit"
					change("rush")
				"rush":change("snap")
				"snap":change("after")
				"after":finished=true
		"midnight":
			match phase:
				"invite":change("first")
				"first":change("apart")
				"apart":change("ready")
				"ready":
					result="cheek"
					pull=0.
					change("second")
				"second":change("next")
				"next":change("group")
				"group":change("finish")
				"finish":finished=true

# 只把当前能回应的对象交给命中检测。数组项依次为物件、按钮文字。
func choices()->Array:
	if finished:return []
	match scene+"/"+phase:
		"scarf/wait":return [["tassel","拆开一圈"],["bobo","让 Bobo 自己戴"]]
		"star/follow":return [["bobo","尝一小口"],["biscuit","挪动饼干"]]
		"star/choose":return [["nobi","咬一大口"],["bobo","推回去"]]
		"book/read":return [["ear","托起耳尖"]]
		"book/hold":return [["ear","轻轻放下"]]
		"book/listen":return [["leaf","点点叶尖"],["bibi","让 Bibi 翻页"]]
		"photo/invite":return [["camera","看取景框"]]
		"photo/frame":return [["reflection","喊它过来"]]
		"photo/pick":return [["gap","把中间让出来"],["yesbi","接住它"],["banban","等 Banban 自己来"]]
		"midnight/invite":return [["bobo","抱一下"]]
		"midnight/ready":return [["bobo","再抱紧一点"],["nobi","往后拉，助跑"],["cheek","等一等，轻轻蹭一下"]]
		"midnight/next":return [["banban","轮到 Banban"]]
	return []

func choose(target:String)->bool:
	if not choices().any(func(item):return item[0]==target):return false
	match scene+"/"+phase:
		"scarf/wait":
			result="shared" if target=="tassel" else "wrist"
			change("unwrap" if result=="shared" else "wrist")
		"star/choose":
			result="push" if target=="bobo" else "big"
			change(result)
		"book/listen":
			result="peek" if target=="leaf" else "turn"
			change(result)
		"photo/pick":
			result="center" if target=="gap" else "catch" if target=="yesbi" else "sit"
			change("rush")
		"midnight/ready":
			result="run" if target=="nobi" else "hug" if target=="bobo" else "cheek"
			if result=="run" and pull<.08:pull=.72
			if result!="run":pull=0.
			change("second")
		"midnight/next":
			joined=true
			change("group")
		_:advance()
	return true

# 玩家点按与长按共用一个托起动作。正在抬手时放开，保留朗读的一拍再落下。
func keep_ear()->void:
	if scene!="book":return
	if phase=="lift":pending="held"
	if phase=="hold":holding=true

func release_ear()->void:
	if scene!="book":return
	if phase=="lift" and pending=="held":pending="release"
	if phase=="hold" and holding:change("cover")

func line()->Array:
	var t:=u()
	match scene+"/"+phase:
		"scarf/give":return ["Nobi","说好了，一人一半。"]
		"scarf/wait":
			if t<.41:return ["Bobo","嗯。"]
		"scarf/unwrap":return ["Nobi","哎，我多绕了一圈！"]
		"scarf/tuck":return ["Bobo","这边还漏风。"]
		"scarf/wrist":return ["Bobo","刚好。"]
		"star/offer":return ["Nobi","这回一人一口。"]
		"star/follow":
			if again:return ["Nobi","等一下！嘴不用张那么大！"]
		"star/nibble":
			if t>=.42:return ["Nobi","你咬了吗？"]
		"star/flip":return ["Bobo","咬了呀，你看这个角。"]
		"star/push":return ["Nobi","你多咬一口嘛。"] if t<.61 else ["Nobi","哎，太大了！"]
		"book/read":return ["Bibi","小熊躲到了……"]
		"book/lift":return ["Yesbi","我帮你抬着。"]
		"book/hold":return ["Bibi","……一个谁也找不着它的地方。"]
		"book/cover":return ["Yesbi","在哪里呀？"]
		"book/listen":return ["Bibi","找到了。"]
		"book/turn":
			if t>.4:return ["Yesbi","接着念。"]
		"book/peek":return ["Yesbi","嘘。小熊睡着了。"]
		"photo/invite":return ["Banban","再挤一挤。"]
		"photo/frame":return ["Bibi","Banban，往左一点。"] if t<.57 else ["Banban","这里吗？"]
		"photo/turn":return ["Bibi","往前。再往前。"]
		"photo/pick":return ["Banban","那谁按快门啊？"]
		"photo/rush":
			if result=="catch":return ["Yesbi","我接着你！"]
			if result=="center":return ["Yesbi","中间给你留着呢！"]
		"photo/snap":return ["Banban","三，二，一！"]
		"midnight/invite":return ["Nobi","今天还来得及抱一下吗？"]
		"midnight/first":
			if t<.55:return ["Bobo","来得及。"]
		"midnight/apart":return ["Nobi","Bobo，先松一下。"] if t<.6 else ["Bobo","怎么啦？"]
		"midnight/ready":return ["Nobi","刚才那个是昨天的。"]
		"midnight/second":
			if t<.39:return ["Nobi","圣诞快乐！"]
			if t<.77:return ["Bobo","圣诞快——"] if result!="cheek" else ["Bobo","圣诞快乐。"]
			if result=="hug":return ["Bobo","阿嚏！……乐。"]
			if result=="run":return ["Bobo","……乐。"]
		"midnight/next":return ["Yesbi","下一位。"]
		"midnight/group":
			if joined and t<.5:return ["Banban","我就坐这里。"]
		"midnight/finish":return ["Nobi","咦，这么长啊。"]
	return ["",""]
