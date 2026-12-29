extends RefCounted
## 仅网页包使用。保存到浏览器内存后，由导出页等 IndexedDB 确认再提示。
var page:JavaScriptObject
var _background:JavaScriptObject
var _resize:JavaScriptObject
var _quit:JavaScriptObject
var _surfaces:Dictionary={}

## 仅在浏览器中按家里、街道、店内分别编译。三者仍共用原材质的烘焙贴图和实时参数。
func surface(material:ShaderMaterial,kind:String)->void:
	if not _surfaces.has(kind):
		var variant:=Shader.new()
		var source:=preload("res://snow_street/town.gdshader")
		var flags:="#define WINTER_WEB\n#define WINTER_"+kind+"\n"
		variant.code=flags+source.code
		_surfaces[kind]=variant
	if material.shader==_surfaces[kind]:return
	var values:={}
	for info:Dictionary in material.shader.get_shader_uniform_list():
		var value:Variant=material.get_shader_parameter(info.name)
		if value!=null:values[info.name]=value
	material.shader=_surfaces[kind]
	for key in values:material.set_shader_parameter(key,values[key])

func install(game)->void:
	if not OS.has_feature("web"):return
	page=JavaScriptBridge.get_interface("WinterWeb")
	if page==null:return
	_background=JavaScriptBridge.create_callback(func(_args):
		if is_instance_valid(game) and game.is_inside_tree() and not game.closing:
			game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT))
	_resize=JavaScriptBridge.create_callback(func(_args):
		if is_instance_valid(game) and game.ui.phone and game.ui.is_inside_tree():
			game.ui.touch.layout.call_deferred(game.ui))
	page.bindGame(_background,_resize)
	game.autosave.written.connect(_auto_written)

func detach()->void:
	if page!=null:
		page.cancelExit()
		page.bindGame(null,null)
	_quit=null
	_background=null
	_resize=null

func hold_exit(game)->bool:
	if page==null:return false
	if _quit!=null:return true
	if not page.needsSave():return false
	_quit=JavaScriptBridge.create_callback(func(args:Array):
		if not is_instance_valid(game) or not game.is_inside_tree() or args.size()!=1:return
		var action:=str(args[0])
		if action in ["daily","story"]:
			_backup(game,action)
		elif action in ["exit","cancel"]:
			_end_prompt.call_deferred(game,action=="exit"))
	page.guardExit(_quit)
	return true

func _end_prompt(game,leave:bool)->void:
	if _quit==null or not is_instance_valid(game) or not game.is_inside_tree():return
	_quit=null
	if leave:game._finish_quit()

func _backup(game,slot:String)->void:
	# 封面能切换家庭，下载目标按玩家点击的入口确定，只取通过校验的存档。
	var path:String=game.SAVE if slot=="story" else game.SAVE.get_basename()+".daily.cfg"
	var transfer:=preload("res://snow_street/save_transfer.gd").new()
	transfer.world_paths=game.district.get_meta("paths")
	var data:=transfer.latest_local_progress(slot,path)
	if data.is_empty():data=transfer.recovery_copy(slot,path)
	if not data.is_empty():
		var name:="winter-%s-%d.cfg"%[slot,int(Time.get_unix_time_from_system())]
		JavaScriptBridge.download_buffer(data.bytes,name,"application/octet-stream")
	page.backupNotice(not data.is_empty())

func _auto_written(ok:bool,_usec:int,changed:bool)->void:
	if ok and changed:sync(false)

func sync(manual:bool)->void:
	if not OS.has_feature("web"):return
	if page!=null:page.save(manual)
	else:JavaScriptBridge.force_fs_sync()
