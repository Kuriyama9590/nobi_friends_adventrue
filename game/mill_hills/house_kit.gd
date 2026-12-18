extends "res://mill_hills/weathered_kit.gd"
## 每栋四面墙各存一幅局部凸出深度图。贴墙暗部不随镜头移动，整镇只用一张 R8 纹理。
const SIDE := 160
const COLUMNS := 4
var inverse:Transform3D
var half:Vector2
var layers:Dictionary={}

static func new_atlas(count:int) -> Image:
	return Image.create(SIDE*4*COLUMNS,SIDE*ceili(float(count)/COLUMNS),false,Image.FORMAT_R8)

func _init(mid:Vector3,axes:Basis,w:float,d:float) -> void:
	inverse=Transform3D(axes,mid).inverse()
	half=Vector2(w,d)*.5

func box(center:Vector3,size:Vector3,color:Color,basis:=Basis.IDENTITY) -> void:
	super.box(center,size,color,basis)
	var p:=inverse*center
	if p.y<-.5 or p.y>12.:return
	var turn:=inverse.basis*basis
	# 斜撑不能把整个外接矩形涂黑。
	if absf(turn.x.x)+absf(turn.y.x)+absf(turn.z.x)>1.04 or absf(turn.x.y)+absf(turn.y.y)+absf(turn.z.y)>1.04:return
	var r:Vector3=(turn.x.abs()*size.x+turn.y.abs()*size.y+turn.z.abs()*size.z)*.5
	var side:=absf(p.x)-half.x>absf(p.z)-half.y
	var depth:=absf(p.x)+r.x-half.x if side else absf(p.z)+r.z-half.y
	if depth<.025 or depth>1.15:return
	var face:=(2 if p.x>0. else 3) if side else (0 if p.z>0. else 1)
	var across:=p.z if side else p.x
	var radius:=r.z if side else r.x
	var scale:=Vector2(SIDE/(2.*(half.y if side else half.x)+2.),SIDE/16.)
	var mid:=Vector2(across,p.y+2.)*scale+Vector2(SIDE*.5,0.)
	var pad:=Vector2(radius,r.y)*scale
	var start:=Vector2i((mid-pad).round())
	var end:=Vector2i((mid+pad).round())
	var rect:=Rect2i(start,(end-start).maxi(1)).intersection(Rect2i(0,0,SIDE,SIDE))
	if not rect.has_area():return
	rect.position.x+=SIDE*face
	var layer:=clampi(roundi(depth*64.),1,64)
	if not layers.has(layer):layers[layer]=[]
	layers[layer].append(rect)

func stamp(atlas:Image,index:int,mesh:MeshInstance3D) -> void:
	var origin:=Vector2i(index%COLUMNS*4,floori(float(index)/COLUMNS))*SIDE
	var keys:=layers.keys()
	keys.sort()
	for key in keys:
		var ink:=Color(key/64.,0.,0.)
		for rect:Rect2i in layers[key]:
			rect.position+=origin
			atlas.fill_rect(rect,ink)
	var frame:=inverse.inverse()
	mesh.set_instance_shader_parameter("lot",Vector4(frame.origin.x,frame.origin.z,half.x,half.y))
	mesh.set_instance_shader_parameter("chart",Vector4(frame.basis.x.x,frame.basis.x.z,origin.x,origin.y))
