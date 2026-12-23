extends SceneTree
## 只在无声后台检查 PCM 数据、缓存和播放器控制。
const Sound=preload("res://snow_street/eve_sound.gd")
var failed:=false

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		push_error("必须使用 --headless --audio-driver Dummy")
		quit(1)
		return
	run.call_deferred()

func check(ok:bool,label:String)->void:
	if not ok:
		failed=true
		push_error(label)

func energy(pcm:PackedByteArray,rate:int,start:float,stop:float)->float:
	var total:=0.
	var a:=roundi(rate*start)
	var b:=mini(roundi(rate*stop),pcm.size()>>1)
	for i in range(a,b):total+=pow(pcm.decode_s16(i*2)/32767.,2)
	return sqrt(total/maxi(1,b-a))

func run()->void:
	var sound:=Sound.new()
	root.add_child(sound)
	var original_mute:=AudioServer.is_bus_mute(0)
	var original_db:=AudioServer.get_bus_volume_db(0)
	var total_peak:=0.
	var cold:=0
	var warm:=0
	for key:String in ["clock","crunch","page","snap","puff","wool"]:
		var begin:=Time.get_ticks_usec()
		var stream:=Sound.sample(key)
		var usec:=Time.get_ticks_usec()-begin
		cold+=usec
		begin=Time.get_ticks_usec()
		var cached:=Sound.sample(key)
		warm+=Time.get_ticks_usec()-begin
		check(stream==cached,key+" 没有复用缓存")
		check(not stream.stereo and stream.format==AudioStreamWAV.FORMAT_16_BITS and stream.loop_mode==AudioStreamWAV.LOOP_DISABLED,key+" 格式错误")
		var data:=stream.data
		var rate:=stream.mix_rate
		var span:=stream.get_length()
		check(absf(span-Sound.SPAN[key])<=1./rate,key+" 时长不符")
		var peak:=0.
		var mean:=0.
		for i in data.size()>>1:
			var value:=data.decode_s16(i*2)/32767.
			peak=maxf(peak,absf(value))
			mean+=value
		mean/=float(data.size()>>1)
		check(absf(mean)<.005 and absf(peak-Sound.PEAK[key])<.002,key+" 峰值或直流偏移过大")
		check(data.decode_s16(0)==0 and data.decode_s16(data.size()-2)==0,key+" 首尾未归零")
		total_peak+=peak
		var body:=energy(data,rate,.002,minf(.28,span*.75))
		var tail:=energy(data,rate,span-.012,span)
		check(body>.005 and tail<body*.18,key+" 包络检查失败")
		print("%s %.3fs peak %.4f RMS %.5f end %.6f cold %.3fms"%[key,span,peak,body,tail,usec*.001])
		if key=="clock":
			var mid:=energy(data,rate,.85,1.12)
			var ring:=energy(data,rate,2.08,2.36)
			check(span>=2. and span<=3. and body>mid and mid>ring and ring>.0008,"钟声余振不符")
		if key=="puff":
			check(energy(data,rate,.6,1.7)==0. and energy(data,rate,1.925,2.038)>.005,"缺少起落间隔或落地声")
		if key=="snap":check(energy(data,rate,.097,.14)>energy(data,rate,.06,.09),"快门未合拢")
	sound.pause_voice(true)
	sound.cue("clock")
	check(sound.get_child_count()==0,"暂停时触发声音")
	sound.pause_voice(false)
	var playbacks:Array[WeakRef]=[]
	for key:String in Sound.SPAN:
		sound.cue(key)
		playbacks.append(weakref(sound.get_child(-1).get_stream_playback()))
	sound.cue("unknown")
	sound.cue("clock")
	playbacks.append(weakref(sound.get_child(0).get_stream_playback()))
	check(sound.get_child_count()==6 and total_peak<.9,"重复建声部或叠加超限")
	sound.pause_voice(true)
	for voice:AudioStreamPlayer in sound.get_children():
		check(voice.stream_paused and voice.bus==&"Master","总线或暂停状态不符")
	sound.pause_voice(false)
	for voice:AudioStreamPlayer in sound.get_children():check(not voice.stream_paused,"未恢复")
	sound.pause_voice(true)
	sound.stop_all()
	for voice:AudioStreamPlayer in sound.get_children():check(not voice.playing and not voice.stream_paused,"未停止")
	sound.cue("wool")
	check(sound.get_child(5).playing,"停止后不能重播")
	playbacks.append(weakref(sound.get_child(5).get_stream_playback()))
	sound.stop_all()
	# stop() 返回时，Dummy 仍可能持有刚才的播放实例。等混音线程交回全部引用再退出。
	sound.queue_free()
	var started:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-started<2000:
		await process_frame
		if not playbacks.any(func(ref:WeakRef)->bool:return ref.get_ref()!=null):break
	for ref in playbacks:check(ref.get_ref()==null,"混音线程没有释放播放实例")
	print("EVE audio released ",playbacks.size()," playbacks in ",Time.get_ticks_msec()-started,"ms")
	check(original_mute==AudioServer.is_bus_mute(0) and original_db==AudioServer.get_bus_volume_db(0),"Master 状态发生变化")
	print("EVE audio sum peak %.3f cold %.3fms cached %.3fms"%[total_peak,cold*.001,warm*.001])
	quit(1 if failed else 0)
