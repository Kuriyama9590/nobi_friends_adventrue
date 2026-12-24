extends SceneTree
## 先从项目根目录运行 python -X utf8 tools/prepare_snow_audio.py。
## 打包在本地完成，游戏运行时不访问 music、用户目录或外网。
const INPUT:="res://builds/verify/winter-audio/"
const TARGET:="res://snow_street/"
const LENGTH:={"hills":53.2,"reprise":56.1,"outing":49.2,"bedtime":83.9,"keepsake":85.2,"hearthside":81.2,"music_box":83.2}

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		quit(2)
		return
	quit(0 if pack() else 1)

func pack()->bool:
	var hinges:=FileAccess.get_file_as_string(INPUT+"breaths.txt").strip_edges().split("\n")
	if hinges.size()!=60:return false
	var bank:=AudioStreamPlaylist.new()
	bank.stream_count=60
	bank.loop=false
	for i in 5:
		for j in 12:
			var path:=INPUT+"chatter_%d_%d.wav"%[i,j]
			var line:=AudioStreamWAV.load_from_file(path)
			if line==null or line.stereo or line.mix_rate!=32000 or line.get_length()<.12 or line.get_length()>1.97:
				push_error(path)
				return false
			var cut:=int(hinges[i*12+j])
			if cut<1900 or line.data.size()/2-cut<1900:return false
			var lip:=FileAccess.get_file_as_bytes(INPUT+"mouth_%d_%d.bin"%[i,j])
			if absf(lip.size()-line.get_length()*80.)>3.:return false
			line.set_meta("hinge",cut)
			line.set_meta("lips",lip)
			line.loop_mode=AudioStreamWAV.LOOP_DISABLED
			bank.set_list_stream(i*12+j,line)
	if not store(bank,"chatter.res"):return false
	if "--voices-only" in OS.get_cmdline_user_args():return true
	for key in LENGTH:
		var track:=AudioStreamOggVorbis.load_from_file(INPUT+key+".ogg")
		if track==null or absf(track.get_length()-LENGTH[key])>.25:return false
		track.loop=false
		if not store(track,key+"_tune.res"):return false
	return true

func store(data:AudioStream,filename:String)->bool:
	var path:=TARGET+filename
	if ResourceSaver.save(data,path,ResourceSaver.FLAG_COMPRESS)!=OK:return false
	var check:AudioStream=ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_IGNORE)
	if not check or not is_equal_approx(data.get_length(),check.get_length()):return false
	print(filename," ",snappedf(check.get_length(),.001),"s")
	return true
