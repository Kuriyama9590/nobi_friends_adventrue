extends RefCounted
## 开口炒栗机。轴心坐标里，X 向右，Y 向上，Z 向顾客。各层栗子互相错开，
## 每一层只解横截面内的相碰、桶壁和拨片接触。远处停算，不追补离开的时间。
const STEP:=1./60.
const SPEED:=1.31
const BORE:=.475
const ROWS:=4
const IN_ROW:=15
const COUNT:=ROWS*IN_ROW
const FINS:=5
const FIN_TIP:=.347
const FIN_WIDTH:=.014
const WIDTH:=.137
const FIRST_Z:=.219
var angles:=PackedFloat32Array()
var seeds:=PackedFloat32Array()
var radius:=PackedFloat32Array()
var pos:=PackedVector2Array()
var vel:=PackedVector2Array()
var prev:=PackedVector2Array()
var tips:=PackedVector2Array()
var axes:=PackedVector2Array()
var angle:=.0
var residual:=.0
var fruit:=MultiMesh.new()
var drum:Node3D

func setup(rack:Node3D,barrel:Node3D)->void:
	drum=barrel
	fruit.transform_format=MultiMesh.TRANSFORM_3D
	fruit.use_custom_data=true
	fruit.mesh=_nutshell()
	fruit.instance_count=COUNT
	for i in COUNT:
		var seed:=fposmod((i+1)*.381966,.999)
		angles.append(seed*TAU)
		seeds.append(seed)
		radius.append(.055+.01*seed)
		var lane:=i%IN_ROW
		var ring:=lane/5
		var x:=(lane%5-2)*.134+.019*cos(i*7.8)
		var y:=-.26+.141*ring+.023*seed
		pos.append(Vector2(x,y))
		prev.append(pos[i])
		vel.append(Vector2.ZERO)
		fruit.set_instance_custom_data(i,Color(seed,sin(i*12.91)*.5+.5,cos(i*1.67)*.5+.5,1.))
	tips.resize(FINS)
	axes.resize(FINS)
	var kernels:=MultiMeshInstance3D.new()
	kernels.name="Chestnuts"
	kernels.multimesh=fruit
	kernels.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kernels.custom_aabb=AABB(Vector3(-.5,-.5,-.35),Vector3(1.,1.,.7))
	rack.add_child(kernels)
	for i in 12:_advance()
	_show()

func spin(delta:float)->void:
	residual+=clampf(delta,0.,.1)
	if residual<STEP:return
	while residual>=STEP:
		_advance()
		residual-=STEP
	_show()

func _show()->void:
	drum.rotation.z=angle
	for i in COUNT:
		var z:=FIRST_Z-WIDTH*(i/IN_ROW)
		var rot:=Basis(Vector3.BACK,angles[i])*Basis(Vector3.RIGHT,angles[i]*.43+3.*seeds[i])
		fruit.set_instance_transform(i,Transform3D(rot.scaled_local(Vector3.ONE*radius[i]),Vector3(pos[i].x,pos[i].y,z)))

func _advance()->void:
	angle=fposmod(angle+SPEED*STEP,TAU)
	for j in FINS:
		var axis:=Vector2.from_angle(angle+j*TAU/FINS)
		axes[j]=axis
		tips[j]=axis*FIN_TIP
	for i in COUNT:
		prev[i]=pos[i]
		vel[i]+=Vector2.DOWN*(-9.44*STEP)
		pos[i]+=vel[i]*STEP
	for iteration in 3:
		for row in ROWS:
			var end:=(row+1)*IN_ROW
			for i in range(row*IN_ROW,end):
				var p:=pos[i]
				for j in range(i+1,end):
					var gap:=p-pos[j]
					var d2:=gap.length_squared()
					var span:=radius[i]+radius[j]
					if d2>=span*span or d2<.00000001:continue
					var nudge:=gap*(.5*span/sqrt(d2)-.5)
					p+=nudge
					pos[j]-=nudge
				if p.length_squared()>.071:
					for j in FINS:
						var q:=p-tips[j]
						var gap:=q-axes[j]*clampf(q.dot(axes[j]),0.,BORE-FIN_TIP)
						var distance2:=gap.length_squared()
						var bound:=radius[i]+FIN_WIDTH
						if distance2<bound*bound and distance2>.00000001:
							p+=gap*(bound/sqrt(distance2)-1.)
				pos[i]=p.limit_length(BORE-radius[i])
	for i in COUNT:
		var v:=((pos[i]-prev[i])/STEP).limit_length(2.91)
		# 顺着桶壁走的栗子受摩擦，失去支撑后按重力落回去。自转由实际位移带动。
		if pos[i].length_squared()>pow(BORE-radius[i]-.004,2.):
			var tangential:=Vector2(-pos[i].y,pos[i].x)*SPEED
			v=v.lerp(tangential,.128)
		vel[i]=v*.993
		var roll:=v.x*.489+v.y*(seeds[i]-.5)*.871
		angles[i]+=clampf(roll*STEP/radius[i],-.212,.212)

func _nutshell()->ArrayMesh:
	# 略扁的底、圆肩和尖嘴，底部浅色疤痕与一道炒开的浅口跟着果子一起滚。
	var mesh:=SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slices:=[Vector2(-.81,.001),Vector2(-.803,.363),Vector2(-.695,.692),
		Vector2(-.46,.907),Vector2(-.146,1.),Vector2(.162,.959),Vector2(.459,.769),
		Vector2(.671,.523),Vector2(.818,.246),Vector2(.989,.079),Vector2(1.012,.001)]
	const N:=16
	for j in slices.size():
		var xy:Vector2=slices[j]
		for k in N:
			var a:=TAU*k/N
			mesh.add_vertex(Vector3(cos(a)*xy.y+.079*xy.x,xy.x,sin(a)*xy.y*.943))
	for j in slices.size()-1:
		for k in N:
			var a:=j*N+k
			var b:=j*N+(k+1)%N
			for index:int in [a,b,a+N,b,b+N,a+N]:mesh.add_index(index)
	mesh.generate_normals()
	mesh.set_material(_roast_glaze())
	return mesh.commit()

func _roast_glaze()->ShaderMaterial:
	var shell:=ShaderMaterial.new()
	shell.shader=preload("res://snow_street/chestnut_glaze.gdshader")
	return shell
