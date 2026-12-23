extends RefCounted
## 平安夜五段分场的选择记录。每段只保留最近一次结局，并收集已见过的不同结果。
const OPTIONS={
	"scarf":["shared","wrist"],
	"book":["peek","turn"],
	"star":["big","push"],
	"photo":["center","catch","sit"],
	"midnight":["cheek","hug","run"]
}
var _last:Dictionary={}
var _seen:Dictionary={}

func accepts(scene:String,result:String)->bool:
	return OPTIONS.has(scene) and result in OPTIONS[scene]

func remember(scene:String,result:String)->bool:
	if not accepts(scene,result):return false
	_last[scene]=result
	if not _seen.has(scene):_seen[scene]=[]
	if result not in _seen[scene]:_seen[scene].append(result)
	return true

func last(scene:String)->String:
	return String(_last.get(scene,""))

func seen(scene:String,result:String)->bool:
	return accepts(scene,result) and _seen.has(scene) and result in _seen[scene]

func count()->int:
	return _last.size()

func save()->Dictionary:
	return {"last":_last.duplicate(),"seen":_seen.duplicate(true)}

func restore(data:Variant)->bool:
	if not data is Dictionary or data.size()!=2 or not data.has("last") or not data.has("seen"):return false
	if not data["last"] is Dictionary or not data["seen"] is Dictionary:return false
	var src_last:Dictionary=data["last"]
	var src_seen:Dictionary=data["seen"]
	if src_last.size()!=src_seen.size():return false
	var new_last:Dictionary={}
	var new_seen:Dictionary={}
	for key in src_seen:
		if typeof(key)!=TYPE_STRING:return false
		var scene:String=key
		if not OPTIONS.has(scene) or not src_last.has(scene):return false
		var raw:Variant=src_seen[scene]
		if not raw is Array or raw.is_empty():return false
		var results:Array=[]
		for entry in raw:
			if typeof(entry)!=TYPE_STRING:return false
			var result:String=entry
			if not accepts(scene,result) or result in results:return false
			results.append(result)
		var latest:Variant=src_last[scene]
		if typeof(latest)!=TYPE_STRING:return false
		var latest_result:String=latest
		if not accepts(scene,latest_result) or latest_result not in results:return false
		new_seen[scene]=results
		new_last[scene]=latest_result
	if new_last.size()!=src_last.size():return false
	_last=new_last
	_seen=new_seen
	return true
