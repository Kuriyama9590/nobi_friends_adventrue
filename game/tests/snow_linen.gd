extends "res://tests/snow_surface.gd"
## 五个状态预先烘焙。被面与衬里沿包边缝合，尺寸单位为米。
enum { MAT, PILLOW, QUILT, CUFF }
const COLORS=["b44143","33768a","bd7851","d19b41","397564"]
var occupied:=false

func pad(x:float,y:float,z:float,w:float,h:float,d:float,kind:int,hex:String)->void:
	var nx:=ceili(w*(38. if kind==QUILT else 20.))
	var nz:=maxi(10,ceili(d*(38. if kind==QUILT else 20.)))
	var stride:=nx+1
	var start:=pts.size()
	var row:=(nz+1)*stride
	for side in [1.,-1.]:
		for j in nz+1:
			var v:=j/float(nz)
			var b:=(v-.5)*d
			for i in nx+1:
				var u:=i/float(nx)
				var a:=(u-.5)*w
				var edge:=minf(u,1.-u)*w
				var end:=minf(v,1.-v)*d
				var lip:=minf(edge,end)
				var soft:=sqrt(maxf(0.,1.-pow(maxf(0.,1.-lip/minf(.15,h)),2.)))
				var xx:=a*(1.-.18/w*pow(absf(2.*u-1.),w*3.)*pow(absf(2.*v-1.),d*4.))
				var zz:=b*(1.-.11/d*pow(absf(2.*u-1.),w*4.)*pow(absf(2.*v-1.),d*3.))
				var dy:float=side*h*(.13+.37*soft)
				var shade:=.76+.24*soft
				if kind==PILLOW:
					var dent:=exp(-13.*(a*a+b*b))
					var pleat:=sin(42.*a+5.*b)*sin(24.*a+4.)*exp(-end*11.)
					dy+=.024*pleat-.048*dent
					shade-=.1*dent
				elif kind>=QUILT:
					var col:=a*roundf(w/.39)/w+.5
					var line:=b*roundf(d/.38)/d+.5
					var tuft:=absf(sin(PI*col)*sin(PI*line))
					var ripple:=sin(18.*a+b*4.)*.008+sin(8.*a+3.*b)*.013
					var crease:=sin(39.*a-6.*b)*sin(13.*a+7.*b)*exp(-end*6.)
					dy+=ripple+.014*crease
					if kind==QUILT:
						dy+=soft*(.054*sqrt(tuft)-.03)
						shade-=.14*exp(-tuft*8.)
					if occupied:
						var slot:=clampi(roundi(a/1.5)+2,0,4)
						var size:float=[1.,1.,1.,.75,.58][slot]
						var dx:=(a-(slot-2)*1.5)/(.46*size+.12)
						var dz:=(z+b-2.47)/(.59*size+.1)
						dy+=(.15+.33*size)*exp(-dx*dx-dz*dz)
						dy+=.085*exp(-pow((z+b-2.4)/.5,2.))
				var color:=Color(hex)*shade
				color.a=1.
				point(Vector3(x+xx,y+dy,z+zz),color,Vector2(a,b+d*.5),Vector2(kind,lip))
				var k:=pts.size()-1
				if i and j:
					if side>0:patch(k-stride-1,k-1,k-stride,k)
					else:patch(k-stride-1,k-stride,k-1,k)
	for i in nx:
		var k:=start+i
		patch(k,k+1,k+row,k+1+row)
		k+=nz*stride
		patch(k,k+row,k+1,k+1+row)
	for j in nz:
		var k:=start+j*stride
		patch(k,k+row,k+stride,k+row+stride)
		k+=nx
		patch(k,k+stride,k+row,k+stride+row)

func layer(scene:Node3D,title:String)->void:
	var node:=scene.get_node_or_null(title)
	if not node:
		node=Node3D.new()
		node.name=title
		scene.add_child(node)
		node.owner=scene
	node.visible=title=="Quilts"
	var shared:=title in ["Together","Bundle","Sleeping"]
	var folded:=title in ["Folded","Bundle"]
	occupied=title=="Sleeping"
	for i in 5:
		var x:=6.+(i-2)*(1.5 if shared else 1.6)
		var w:=7.69 if shared else 1.31
		if not shared or i==2:
			pad(x,4.237,2.718,w,.236,2.56,MAT,"efe2ca")
			var color:String="aa3444" if shared else COLORS[i]
			if folded:
				for n in 3:pad(x,4.453+n*.163,3.43+.025*cos(n),w-.08*n,.184,.91-.05*n,QUILT,color)
				pad(x,4.888,3.16,w-.21,.072,.235,CUFF,"ffeac8")
			else:
				pad(x,4.484,3.125,w+.044,.235,1.775,QUILT,color)
				pad(x,4.618,2.397,w+.027,.127,.334,CUFF,"ffe8c4")
		pad(x,4.485,1.91,1.113,.283,.79,PILLOW,"fff4e0")
	finish(scene,node,"Linen",preload("res://snow_street/linen.gdshader"))

func bake(scene:Node3D)->void:
	for title in ["Quilts","Folded","Together","Bundle","Sleeping"]:
		var builder= get_script().new()
		builder.layer(scene,title)
