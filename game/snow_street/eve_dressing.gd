extends Node3D
## 五幕都在原客厅内拍摄。原点为地毯上的演员中心，布景在 -Z 侧。
## 一批实体、一批透明灯晕。UV.x 是灯的种类，UV.y 是报时后的点灯延迟。
const LIGHTS:="""
uniform float clock = 0.;
uniform float chime = -1.;
uniform bool reduced = false;
float lit(vec2 tag, vec3 source_pos) {
	float pulse = reduced ? 0. : 0.035*sin(clock*2.7+source_pos.x*12.)+0.024*cos(clock*4.1+source_pos.y*9.);
	if (tag.x>2.5) return 1.+pulse;
	if (tag.x>1.5) return (1.+pulse)*(reduced ? step(0.,chime) : smoothstep(tag.y,tag.y+.24,chime));
	return 1.;
}
"""
const SOLID:="""
shader_type spatial;
render_mode unshaded,cull_disabled;
varying vec3 pos;
varying vec3 norm;
void vertex(){ pos=VERTEX; norm=NORMAL; }
void fragment(){
	vec3 n=normalize(norm);
	float key=max(0.,dot(n,normalize(vec3(-.45,.82,.48))));
	vec3 c=COLOR.rgb;
	float light=lit(UV,pos);
	if(UV.x<.5){
		float edge=pow(1.-abs(n.z),3.)*.06;
		c*=vec3(.63,.59,.64)+vec3(.5,.47,.37)*key+edge;
		c*=mix(.63,1.,smoothstep(.0,.16,pos.y));
		if(chime>=0.) c+=vec3(.07,.036,.009)*smoothstep(.0,1.2,chime)*max(0.,n.y);
	} else c=mix(vec3(.49,.325,.13),c,light);
	ALBEDO=pow(max(c,vec3(.0)),vec3(2.2));
}
"""
const HAZE:="""
shader_type spatial;
render_mode unshaded,cull_disabled,blend_add,depth_draw_never;
varying vec3 pos;
void vertex(){ pos=VERTEX; }
void fragment(){
	float r=length(UV2);
	float fade=pow(max(0.,1.-r),3.);
	ALBEDO=pow(COLOR.rgb,vec3(2.2));
	ALPHA=fade*COLOR.a*lit(UV,pos);
}
"""
# 五段共用一套原件。布景的计时和两个演员手中的物件各自持有动画材质。
const Library=preload("res://snow_street/winter_library.gd")
const Props=preload("res://snow_street/library/eve_props.res")
const BACKDROPS:={"scarf":"客厅围巾夜","book":"沙发读绘本","star":"点心台烛光","photo":"合影窗外灯","midnight":"零点床边灯"}
var paints:Array[ShaderMaterial]=[]

static func place(root:Node3D,label:String,colors:Dictionary,special:Dictionary={})->void:
	Library.mount(root,Props,label,colors,special)

static func part(label:String,colors:Dictionary,special:Dictionary={})->MeshInstance3D:
	return Library.single(Props,label,colors,special)

func setup(key:String,center:Vector3)->void:
	global_position=center
	for source:String in [SOLID,HAZE]:
		var mat:=ShaderMaterial.new()
		mat.shader=Shader.new()
		mat.shader.code=source.replace("void vertex()",LIGHTS+"void vertex()")
		if source==HAZE:mat.render_priority=5
		paints.append(mat)
	place(self,BACKDROPS[key],{},{"Solid":paints[0],"Haze":paints[1]})

func paint(clock:float,chime:float,reduced:bool)->void:
	for mat in paints:
		mat.set_shader_parameter("clock",clock)
		mat.set_shader_parameter("chime",chime)
		mat.set_shader_parameter("reduced",reduced)
