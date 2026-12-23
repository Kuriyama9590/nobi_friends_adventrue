extends RefCounted
## 一把勺子，两根鼓槌。24 日的两处间隔留在生活存档里，第二天原样敲给伙伴听。
const Drum=preload("res://snow_street/drum_audio.gd")
var sounds:=[]
var count:=0
var remaining:=0.
var since:=9.
var target:=0
var automatic:=false
var player:=false
var last:=false
var taps:=[.43,.78]

func setup(parent:Node)->void:
	for i in 3:
		var voice:=AudioStreamPlayer.new()
		parent.add_child(voice)
		sounds.append(voice)

func reset()->void:
	for s in sounds:s.stop()
	target=0
	count=0
	since=9.
	automatic=false
	remaining=0.
	player=false
	last=false

func start(sim,how_many:int,let_them:bool)->void:
	reset()
	target=how_many
	automatic=let_them
	var pattern:Variant=sim.done.get("tale_rhythm",[])
	if pattern is Array and pattern.size()==2:
		for i in 2:
			if pattern[i] is float and is_finite(pattern[i]):taps[i]=clampf(pattern[i],.24,1.5)

func press(sim,enabled:bool,pass_to_friend:bool)->void:
	if pass_to_friend:automatic=true
	if count>=target or since<.145:return
	var kitchen:bool=sim.days.tale.key=="pot"
	if kitchen and count>0 and not automatic:
		taps[count-1]=clampf(since,.24,1.5)
	last=count==2
	player=not automatic
	if enabled:
		var s:AudioStreamPlayer=sounds[count]
		s.stream=Drum.strike(last)
		# 锅盖清脆，鼓面低沉；同一天的三下也不会像重复播放一个采样。
		s.pitch_scale=([1.78,1.85,1.43] if kitchen else [.98,1.02,1.])[count]
		s.volume_db=-4. if kitchen else -2.
		s.play()
	since=0.
	count+=1
	if kitchen:sim.done.tale_rhythm=taps.duplicate()
	remaining=taps[count-1] if count<target else .46

func step(sim,dt:float,enabled:bool)->bool:
	since+=dt
	if target==0:return false
	remaining-=dt
	if remaining>0.:return false
	if count>=target:
		target=0
		return true
	if automatic:press(sim,enabled,true)
	return false
