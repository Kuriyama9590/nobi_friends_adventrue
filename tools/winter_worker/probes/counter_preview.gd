extends SceneTree
## 栗香记柜台摆位评审。读取独立母版，不改场景或源材质，仅在服务器隔离桌面使用。
const Shops=preload("res://snow_street/shop_plan.gd")
const Z=18
var game
var housing:Node3D
var folder:=""
var origin:=Vector3.ZERO
var errors:=0
var captures:=0

var finishes:={}
var shader:=Shader.new()

func paint(parts:Array)->void:
	# 仅替换验收副本的表面。与镇上共用同一张房间光场和柜台灯。
	shader.code="""
shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;
#include "res://snow_street/winter_grain.gdshaderinc"
#include "res://snow_street/winter_finish.gdshaderinc"
#include "res://snow_street/shop_illumination.gdshaderinc"
uniform sampler2D painted : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.);
uniform float metal;
uniform float rough;
uniform float evening;
varying vec3 wp;
void vertex(){ wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment(){
	vec3 n=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz);
	vec3 v=normalize(CAMERA_POSITION_WORLD-wp);
	vec3 raw=pow(max(vec3(0.),texture(painted,UV).rgb*tint.rgb),vec3(1./2.2));
	float shine=smoothstep(.32,.75,metal);
	vec3 lit=room_light(raw,wp,n,v,shine>.5?5.:2.,evening);
	float side=dot(n,normalize(vec3(-.66,.75,.33)));
	float coat=.66+.21*smoothstep(-.7,1.,side)+.055*max(0.,n.z);
	vec3 h=normalize(v+normalize(vec3(-.88,.7,.45)));
	float sparkle=pow(max(0.,dot(n,h)),mix(94.,14.,rough));
	float rim=pow(1.-clamp(dot(n,v),0.,1.),4.);
	vec3 spec=mix(vec3(1.,.94,.84),vec3(1.,.79,.49),shine);
	lit=lit*coat+spec*(sparkle*(.13+.24*shine)+.055*rim);
	ALBEDO=pow(max(vec3(0.),lit),vec3(2.2));
}
"""
	for node:MeshInstance3D in parts:
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in node.mesh.get_surface_count():
			var old:=node.get_active_material(i) as BaseMaterial3D
			if old==null:
				errors+=1
				continue
			if not finishes.has(old):
				var mat:=ShaderMaterial.new()
				mat.shader=shader
				mat.set_shader_parameter("painted",old.albedo_texture)
				mat.set_shader_parameter("tint",old.albedo_color)
				mat.set_shader_parameter("metal",old.metallic)
				mat.set_shader_parameter("rough",old.roughness)
				finishes[old]=mat
			node.set_surface_override_material(i,finishes[old])
	print("MATERIALS ",finishes.size())
	if finishes.size()!=17:errors+=1
	sync_light()

func sync_light()->void:
	if finishes.is_empty():return
	for key in ["shop_grid","baked_shop","merchant","merchandise","work_lights","street_strip"]:
		var value=game.surface.get_shader_parameter(key)
		if value==null:continue
		for mat in finishes.values():mat.set_shader_parameter(key,value)
	for mat in finishes.values():mat.set_shader_parameter("evening",game.dusk)
	if game.surface.get_shader_parameter("baked_shop")!=true:errors+=1
	print("LIGHT ",game.dusk," baked=",game.surface.get_shader_parameter("baked_shop")," counter=",game.surface.get_shader_parameter("merchant"))

func contact_shadow()->void:
	# 评审母版没有随场景烘焙，在台面投一层紧贴底座的柔影。
	var quad:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(.514,.454)
	quad.mesh=plane
	quad.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var contact:=ShaderMaterial.new()
	contact.shader=Shader.new()
	contact.shader.code="""
shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never;
void fragment(){
	vec2 p=(UV-.5)*vec2(.514,.454);
	vec2 b=abs(p)-vec2(.162,.142);
	float d=length(max(b,vec2(0.)))+min(max(b.x,b.y),0.)-.014;
	ALBEDO=vec3(.028,.012,.004);
	ALPHA=.39*(1.-smoothstep(-.003,.016,d))+.22*(1.-smoothstep(-.014,.051,d));
}
"""
	quad.material_override=contact
	housing.add_child(quad)
	quad.position=Vector3(.002,.00071,-.001)

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").simplify_path().trim_suffix("/")+"/"
	for arg in flags:
		if arg.begins_with("--evidence="):folder=arg.trim_prefix("--evidence=").simplify_path()+"/"
	if DisplayServer.get_name()!="X11" or AudioServer.get_driver_name()!="Dummy" or not "--isolated" in flags or not OS.get_user_data_dir().begins_with(base) or not folder.begins_with(base) or not folder.ends_with("/evidence/"):
		quit(2)
		return
	if not DirAccess.dir_exists_absolute(folder) or not DirAccess.get_files_at(folder).is_empty():
		quit(2)
		return
	root.msaa_3d=Viewport.MSAA_4X
	main.call_deferred()

func shot(key:String)->void:
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	if pic==null or pic.is_empty() or pic.save_png(folder+key+".png")!=OK:
		errors+=1
		printerr("FAIL picture ",key)
		return
	captures+=1
	print("CAPTURE ",key," ",pic.get_size()," camera=",game.camera.global_position," time=",Time.get_ticks_msec())

func change_time(hour:float)->void:
	game.sim.minutes=60.*hour
	game.dusk=-1.
	game.flurries=-1.
	game._update_view()
	game.ui.hide()
	sync_light()

func closeup(delta:Vector3,focus:Vector3,fov:float)->void:
	game.camera.global_position=origin+delta
	game.camera.near=.035
	game.camera.fov=fov
	game.camera.look_at(origin+focus,Vector3.UP)

func main()->void:
	var file:=folder.trim_suffix("/").get_base_dir().path_join("chestnut_review.glb")
	if FileAccess.get_sha256(file)!="06daaf6b3cc81de3154f1ed51a8dfa79afcabd2275d9142272835c71ce0e5ef7":
		printerr("FAIL model ",file)
		quit(3)
		return
	var doc:=GLTFDocument.new()
	var state:=GLTFState.new()
	if doc.append_from_file(file,state)!=OK:
		quit(4)
		return
	housing=doc.generate_scene(state) as Node3D
	var parts:=housing.find_children("*","MeshInstance3D",true,false)
	if parts.size()!=20 or housing.find_child("Drawer",true,false)==null:
		housing.free()
		quit(5)
		return
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.user_save="user://isolated_till.cfg"
	game.tick(0.)
	var sim=game.sim
	sim.select(0)
	sim.date=25
	sim.time=8.1
	sim.tree_on=true
	var q:=Shops.checkout(Z)+Vector2(0,1.34)
	if not sim.nav.allows(Z,q):q=Shops.checkout(Z)
	if not sim.nav.allows(Z,q):
		housing.free()
		game.free()
		printerr("FAIL checkout ",q)
		quit(6)
		return
	var yaw:=.35
	for i in 5:
		sim.clear(i)
		var a:Dictionary=sim.people[i]
		a.look=12
		a.zone=Z
		a.p=sim.position_for(Z,q,i)
		a.face=yaw-.17+.096*i
		a.stair=-1.
		a.moving=false
	game.last_zone=-1
	game.tracked=Vector3.INF
	game._update_view()
	game.yaw=yaw
	change_time(13.)
	print("ROOM ",Shops.cashier(Z)," customer=",q," offset=",game.art.stores.get_node("Room18").global_position)
	await shot("01_before")
	game.add_child(housing)
	paint(parts)
	# 栗香记柜台前台面 x 大致 1.2..5.3，y=.92，z=1.50..2.02。左侧栗锅从 x=1.45 延伸到 2.03。
	origin=Vector3(Shops.counter_x(Z)-.78,.9202,1.75)
	housing.global_position=origin
	housing.rotation.y=-.08
	contact_shadow()
	var box:=AABB()
	var first:=true
	for part:MeshInstance3D in parts:
		var bb:AABB=part.global_transform*part.get_aabb()
		box=bb if first else box.merge(bb)
		first=false
	print("BOX ",box," end=",box.end," centre=",origin)
	if absf(box.position.y-.9202)>.001 or box.position.x<=2.03 or box.end.x>=3.01 or box.position.z<1.5 or box.end.z>2.02:
		print("FAIL incorrect counter dimensions")
		errors+=1
	await shot("02_view")
	closeup(Vector3(1.04,.80,2.07),Vector3(.41,.47,0.),34.)
	await shot("03_clerk")
	closeup(Vector3(.405,.53,.99),Vector3(0.,.208,.018),32.)
	await shot("04_light")
	change_time(20.)
	await shot("05_night")
	closeup(Vector3(.405,.53,.99),Vector3(0.,.208,.018),32.)
	await shot("06_late")
	game.queue_free()
	await process_frame
	await process_frame
	if captures!=6:errors+=1
	print("COUNTER_REVIEW captures=",captures," parts=20 errors=",errors)
	quit(0 if errors==0 else 1)
