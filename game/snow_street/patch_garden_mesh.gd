extends RefCounted
## 可编辑母版在 artwork/winter/library/garden.blend。只从回导库读取已有模型。
const Garden=preload("res://snow_street/patch_garden.gd")
const Library=preload("res://snow_street/winter_library.gd")
const Assets=preload("res://snow_street/library/garden.res")
var _meshes:={}
var _materials:Dictionary

func _init(paint:Material=null,glass:Material=null)->void:
	_materials={"paint":paint if paint else StandardMaterial3D.new(),"glass":glass if glass else StandardMaterial3D.new()}

# 田埂互动、路径复核和开盖动画共用的落位。
static func length_scale(index:int)->float:
	return .58 if index>=2 else .775

static func center_x(index:int)->float:
	return 1.45 if index>=2 else 1.72

static func frame(surface:Material)->Node3D:
	return Library.make(Assets,"暖箱",{"town":surface})

static func state_key(kind:String,step:int,wet:bool)->String:
	# 未照料的常年植株没有浇水记录。其湿土预览和第一次浇水后的原网格相同。
	if step==Garden.EMPTY and wet:step=Garden.SEED
	return kind+"_"+str(step)+("_wet" if wet else "_dry")

func instance(key:String)->MeshInstance3D:
	var node:=Library.make(Assets,key,_materials) as MeshInstance3D
	assert(node!=null and node.mesh!=null,"菜园模型缺失 "+key)
	_meshes[key]=node.mesh
	return node

func _read(key:String)->Mesh:
	if not _meshes.has(key):
		var node:=instance(key)
		node.free()
	return _meshes[key]

func crop(kind:String,step:int,wet:bool)->Mesh:
	return _read(state_key(kind,step,wet))

func perennial(index:int,step:int,wet:bool)->Mesh:
	return _read(state_key(Garden.site(index),step,wet))

func prop(kind:String)->Mesh:
	return _read("道具_"+kind)

func roof(glass:bool)->Mesh:
	return _read("玻璃" if glass else "盖框")
