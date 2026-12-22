extends RefCounted
## 拍摄锚点和朝外法线。住宅每层四面，电玩城每层一面。
const VIEWS=[
	[Vector3(6,2.1,-.56),Vector3.FORWARD],
	[Vector3(6,2.43,14.71),Vector3.BACK],
	[Vector3(-.5,2.37,7),Vector3.LEFT],
	[Vector3(20.5,2.37,7),Vector3.RIGHT],
	[Vector3(11,6,.35),Vector3.FORWARD],
	[Vector3(10,6,14.42),Vector3.BACK],
	[Vector3(1.48,6,6),Vector3.LEFT],
	[Vector3(20.5,6,7.5),Vector3.RIGHT],
	[Vector3(-49,2.15,-50.33),Vector3.BACK],
	[Vector3(-49,7.15,-50.33),Vector3.BACK]
]
const FOV=110.
const ATLAS="res://snow_street/window_views.res"

var fronts:Array[MeshInstance3D]=[]
var panes:Array[ShaderMaterial]=[]
var glass:=preload("res://snow_street/window.gdshader")
var texture:Texture2D=load(ATLAS)

func pane(wall:Node3D,tile:int,point:Vector3,w:float,h:float)->void:
	var quad:=QuadMesh.new()
	quad.size=Vector2(w,h)
	var mat:=ShaderMaterial.new()
	mat.shader=glass
	mat.set_shader_parameter("atlas",texture)
	mat.set_shader_parameter("tile",tile)
	mat.set_shader_parameter("anchor",VIEWS[tile][0])
	mat.set_shader_parameter("outward",VIEWS[tile][1])
	panes.append(mat)
	var part:=MeshInstance3D.new()
	part.mesh=quad
	part.material_override=mat
	part.position=point
	if tile%4 in [2,3] and tile<8:part.rotation.y=PI*.5
	wall.add_child(part)
	if tile>=8:fronts.append(part)

func setup(rooms:Node3D,district:Node3D)->void:
	# 玻璃嵌在木格与发光衬底之间，沿用原窗台、窗帘和格栅。
	for floor_id in [1,2]:
		var k:int=4*(floor_id-1)
		var top:bool=floor_id==2
		var y:=4.05 if top else .45
		var north:=rooms.get_node("Wall%dN"%floor_id)
		var south:=rooms.get_node("Wall%dS"%floor_id)
		if top:
			for x in [6.,13.,18.]:pane(north,k,Vector3(x,y+1.946,1.122),1.73 if x==18. else 3.24,1.52)
			for x in [4.5,13.49]:pane(south,k+1,Vector3(x,y+1.913,10.878),2.877,1.608)
			pane(south,k+1,Vector3(18,y+1.768,13.878),1.69,1.78)
			pane(south,k+1,Vector3(9,y+1.34,10.944),4.2,2.68)
		else:
			pane(north,0,Vector3(6,y+1.34,.056),6.,2.68)
			for x in [3.11,9.04]:pane(south,1,Vector3(x,y+1.978,13.878),3.998,1.641)
		for side in ["W","E"]:
			var length:=14. if not top else 10. if side=="W" else 13.
			var x:=19.87 if side=="E" else 2.13 if top else .13
			for j in [-1,0,1]:
				var z:float=(1. if top else .0)+length*(.5+j*.31)
				pane(rooms.get_node("Wall%d%s"%[floor_id,side]),k+(2 if side=="W" else 3),Vector3(x,y+1.921,z),2.,1.562)
		pane(district.get_node("UpperFront" if top else "LowerFront"),9 if top else 8,Vector3(-49,7.49 if top else 2.49,-50.99),30.,5.)

func lighting(night:float)->void:
	for mat in panes:mat.set_shader_parameter("after_dark",night)
