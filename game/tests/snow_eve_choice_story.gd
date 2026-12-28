extends SceneTree
## 平安夜五段防倒计时抢选：纯状态机自测。
## 运行：godot --headless --audio-driver Dummy --path game --script res://tests/snow_eve_choice_story.gd
const Story=preload("res://snow_street/eve_story.gd")

const BRANCHES:={
	"scarf/wait":"wrist",
	"star/choose":"big",
	"book/listen":"turn",
	"photo/pick":"sit",
	"midnight/ready":"cheek"
}
const OPTIONS:={
	"scarf/wait":{"tassel":"shared","bobo":"wrist"},
	"star/choose":{"nobi":"big","bobo":"push"},
	"book/listen":{"leaf":"peek","bibi":"turn"},
	"photo/pick":{"gap":"center","yesbi":"catch","banban":"sit"},
	"midnight/ready":{"bobo":"hug","nobi":"run","cheek":"cheek"}
}

var checks:=0
var failures:=0

func _initialize()->void:
	call_deferred("run")

func check(ok:bool,label:String)->void:
	checks+=1
	if ok:return
	failures+=1
	printerr("FAIL ",label)

func ids(st:Story)->Array:
	var out:Array=[]
	for pair in st.choices():out.append(pair[0])
	return out

func drive(st:Story,phase: String,limit:=2000)->bool:
	for i in limit:
		if st.finished or st.phase==phase:break
		st.step(.05)
	return st.phase==phase and not st.finished

func finish(st:Story,limit:=2000)->bool:
	for i in limit:
		if st.finished:break
		st.step(.05)
	return st.finished

func test_manifest()->void:
	check(Story.BRANCHES==BRANCHES,"Branches manifest")
	check(Story.BRANCHES.size()==5,"Exactly five real branches")
	for key:String in OPTIONS:
		var p:=key.split("/")
		var st:=Story.new()
		st.begin(p[0])
		check(drive(st,p[1]),"Manual reaches "+key)
		check(st.waiting_for_choice(),"Manual waits at "+key)
		check(st.result=="","Branch has no result before input "+key)
		var wanted:Array=OPTIONS[key].keys()
		check(ids(st)==wanted,"All branch controls listed "+key+" got "+str(ids(st)))
		check(st.choices().size()==OPTIONS[key].size(),"Choice count "+key)

func test_manual_wait()->void:
	for key:String in OPTIONS:
		var p:=key.split("/")
		var st:=Story.new()
		st.begin(p[0])
		check(drive(st,p[1]),"Reach branch "+key)
		var phase_before:=st.phase
		var clock_before:=st.clock
		st.step(30.)
		for i in 40:st.step(.25)
		check(st.phase==phase_before and not st.finished,"Timeout does not choose "+key)
		check(st.result=="","Timeout leaves result empty "+key)
		check(st.waiting_for_choice(),"Still waiting after long timeout "+key)
		check(is_equal_approx(st.u(),1.),"Visual reaches full pose while waiting "+key)
		check(st.clock>clock_before+30.,"Ambient clock keeps moving during wait "+key)
		check(st.choices().size()==OPTIONS[key].size(),"Options remain after wait "+key)
		# 按住也不会替玩家提交，松开与否都由外层输入层决定。
		st.holding=true
		st.step(10.)
		check(st.phase==phase_before and st.result=="","Holding does not commit "+key)
		st.holding=false

func test_active_choices()->void:
	for key:String in OPTIONS:
		var p:=key.split("/")
		for target:String in OPTIONS[key]:
			var expected:String=OPTIONS[key][target]
			var st:=Story.new()
			st.begin(p[0])
			check(drive(st,p[1]),"Reach "+key+" for "+target)
			st.step(8.)
			check(st.choose(target),"Accept "+key+" -> "+target)
			check(st.result==expected,"Result "+key+" "+target+" = "+expected+" got "+st.result)
			check(not st.waiting_for_choice(),"Choice releases per-branch wait "+key+" "+target)
			check(finish(st),"Selected branch finishes without further input "+key+" "+target)
			check(st.result==expected,"Finished result remains "+expected)
			check(st.choices().is_empty(),"No choices remain after finish "+key+" "+target)

func test_reject_cross_branch()->void:
	var all:=["tassel","bobo","nobi","leaf","bibi","gap","yesbi","banban","cheek",""]
	for key:String in OPTIONS:
		var p:=key.split("/")
		for target:String in all:
			if OPTIONS[key].has(target):continue
			var st:=Story.new()
			st.begin(p[0])
			check(drive(st,p[1]),"Reach "+key+" before rejecting "+target)
			check(not st.choose(target),"Reject "+target+" at "+key)
			check(st.phase==p[1] and st.result=="" and st.waiting_for_choice(),"Rejected input has no effect "+key)

func test_auto_and_performances()->void:
	for scene:String in Story.ORDER:
		var st:=Story.new()
		st.begin(scene,false,true)
		check(st.auto_play,"Auto flag "+scene)
		var branch:=""
		for key:String in BRANCHES:
			if key.begins_with(scene+"/"):
				branch=key.split("/")[1]
				break
		check(drive(st,branch),"Auto reaches "+scene+"/"+branch)
		check(not st.waiting_for_choice(),"Auto never waits "+scene+"/"+branch)
		check(finish(st),"Auto finishes "+scene)
		check(st.result==BRANCHES[scene+"/"+branch],"Auto keeps default ending "+scene+" got "+st.result)
	# reset 会清掉自动/encore 标记，确保单段重看仍是手动等待。
	var st2:=Story.new()
	st2.begin("midnight",true,true)
	check(st2.again and st2.auto_play,"Encore auto set")
	st2.begin("midnight")
	check(not st2.again and not st2.auto_play,"Begin resets encore and auto")
	check(drive(st2,"ready") and st2.waiting_for_choice(),"Reset returns to manual wait")
	# 演出动作（而非分支）超时仍继续：托耳、挪饼干、看相机、镜头倒影、下一次拥抱。
	var book:=Story.new()
	book.begin("book")
	check(drive(book,"listen") and book.waiting_for_choice(),"Book non-branch performance continues to listen")
	var star:=Story.new()
	star.begin("star")
	check(drive(star,"choose") and star.waiting_for_choice(),"Biscuit follow performance continues to choose")
	var photo:=Story.new()
	photo.begin("photo")
	check(drive(photo,"pick") and photo.waiting_for_choice(),"Photo invite and reflection continue to pick")
	var midnight:=Story.new()
	midnight.begin("midnight")
	check(drive(midnight,"ready") and midnight.waiting_for_choice(),"First hug continues to ready")
	check(midnight.choose("bobo"),"Choose hug")
	check(finish(midnight),"Second hug continues without pressing next")

func run()->void:
	test_manifest()
	test_manual_wait()
	test_active_choices()
	test_reject_cross_branch()
	test_auto_and_performances()
	print("SNOW_EVE_CHOICE_STORY checks=",checks," failures=",failures)
	quit(1 if failures>0 else 0)
