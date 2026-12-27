extends SceneTree
## 无头读取现有 Nobi 头网与共用材质。传入 -- shots-目录名 可加验同机位隔离复拍。
const Cast=preload("res://nobi_study/friend_models.gd")
const ROOT:="res://builds/verify/agent-face/"
const WIDTH:=144
const RING:=40*WIDTH
var checks:=0
var failures:=0
var photos:=0
var folder:=""
var head:MeshInstance3D
var points:PackedVector3Array
var normals:PackedVector3Array

func _initialize()->void:
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not "builds/verify/" in OS.get_user_data_dir().replace("\\","/"):
		quit(2)
		return
	var args:=OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size()!=1 or not args[0].begins_with("shots-") or not args[0].is_valid_filename():
			quit(2)
			return
		folder=ROOT+args[0]+"/"
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if ok:return
	failures+=1
	printerr("FAIL ",label)

func materials()->void:
	var mat:=head.material_override as ShaderMaterial
	check(mat.shader==Cast.Rabbit.Fur and mat.get_shader_parameter("marking")==0 and mat.get_shader_parameter("feature")==1,"实际头部材质")
	# 下方的数值采样严格对应这几条公式，防止着色器变了仍用旧投影算通过。
	var s:=mat.shader.code.replace(" ","").replace("\t","")
	for line in [
		"local=VERTEX;","vec3p=local;",
		"floatturn=forward.x*(.38-.63*(1.-smoothstep(.0,.76,forward.z)));",
		"vec2surface=vec2(p.x/90.,p.z/69.);",
		"floatink_x=(surface.x*cos(turn)+surface.y*sin(turn))*90.;",
		"floatfront=smoothstep(-28.0,28.0,p.z);",
		"floathair_x=marking==0?mix(p.x,ink_x,front):p.x;",
		"floathairline=13.0*exp(-pow(abs(hair_x)*0.052,1.73))-2.0+0.00048*hair_x*hair_x;",
		"hairline-=(1.0-front)*9.0;",
		"vec2tex=vec2(ink_x,-p.y)/192.0+vec2(0.5);"]:
		check(line in s,line)
	check(s.count("turn=")==1 and s.count("hair_x=")==1,"转头补偿仅一次")
	check(points[RING].is_equal_approx(Vector3(0,11,points[RING].z)),"白毛尖实际截面")

func tip()->Vector3:
	var axis:=head.global_basis.z.normalized()
	var turn:=axis.x*(.38-.63*(1.-smoothstep(0.,.76,axis.z)))
	var u:=Vector3(cos(turn),0.,sin(turn)*90./69.)
	# 在真实 y=11 环逐边求画稿中线，法线判断尖端何时真正转到背面。
	for i in range(-10,10):
		var a:=RING+posmod(i,WIDTH)
		var b:=RING+posmod(i+1,WIDTH)
		var left:=points[a].dot(u)
		var right:=points[b].dot(u)
		if left>0. or right<0.:continue
		var t:=-left/(right-left)
		var p:=points[a].lerp(points[b],t)
		var n:=(head.global_basis.inverse().transposed()*normals[a].lerp(normals[b],t)).normalized()
		var world:=head.to_global(p)
		check(p.z>28. and absf(p.dot(u))<.0001,"白尖落在双眼之间的画稿中线")
		return Vector3(640.+world.x*720./1.24,360.+(.57-world.y)*720./1.24,n.z)
	check(false,"缺少中线交点")
	return Vector3.ZERO

func photo(file:String,p:Vector3)->void:
	var im:=Image.load_from_file(folder+file+".png")
	check(im!=null and im.get_size()==Vector2i(1280,720),file)
	if not im:return
	photos+=1
	if p.z<=.12:return
	var x:=roundi(p.x)
	var y:=roundi(p.y)
	# 沿预测中线检查毛尖本身的暗转亮。旧图中该处整段为灰，不能靠眼白误过。
	var contrast:=im.get_pixel(x,y+4).r-im.get_pixel(x,y-4).r
	check(contrast>.065,"%s 白尖 (%d,%d) 反差 %.3f"%[file,x,y,contrast])

func run()->void:
	var model:=Cast.make(0)
	root.add_child(model)
	model.scale=Vector3.ONE*Cast.HOME_UNIT
	model.position.x=-.52
	head=model.parts.head.get_child(0)
	var arrays:=head.mesh.surface_get_arrays(0)
	points=arrays[Mesh.ARRAY_VERTEX]
	normals=arrays[Mesh.ARRAY_NORMAL]
	materials()
	for pitch in [-14,0,14]:
		for direction in [-1,1]:
			var previous:=0.
			var gone:=-1
			for angle in 181:
				var yaw:int=angle*direction
				var rotation:=Basis(Vector3.UP,deg_to_rad(yaw))*Basis(Vector3.RIGHT,deg_to_rad(pitch))
				model.animate({"head":Transform3D(rotation,Vector3.ZERO)},"smile",0.,false)
				var p:=tip()
				if p.z>.12:
					check(gone<0 and (angle==0 or (p.x-previous)*direction>-.1),"可见阶段单向移动 %d/%d"%[pitch,yaw])
				elif gone<0:gone=angle
				previous=p.x
				if folder=="" or (angle==0 and direction<0):continue
				if yaw in range(-80,81,5 if pitch==0 else 25):photo("turn_%d_%d"%[pitch,yaw],p)
				if pitch==0 and angle==45:
					print("TURN ",yaw," expected tip ",p)
					for mode in ["talk","smile","blink"]:photo(mode+"_"+str(yaw),p)
			print("PITCH ",pitch," side ",direction," hidden from ",gone)
			check(gone>=70 and gone<=90,"转到侧脸后毛尖隐去")
	model.free()
	print("HAIR checks=",checks," photos=",photos," failed=",failures)
	quit(1 if failures else 0)
