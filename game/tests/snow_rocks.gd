extends "res://tests/snow_surface.gd"
## 依椭圆切线铺设独立石块。石顶积雪沿同一圈轮廓收边。
const GRANITE=["786b65","776e6c","635f65","7e746e","766a63","918071","605d62"]
func power(v:float,e:float)->float:return signf(v)*pow(absf(v),e)

func block(pos:Vector3,width:float,height:float,depth:float,ang:float,key:int,snow:float)->void:
	var seed:=float(key)*7.317
	var c:=Color(GRANITE[key%GRANITE.size()])
	var count:=24 if width>.24 else 12
	var e:=.66+.18*cos(seed*.7)
	var ax:=Vector3(cos(ang),0,sin(ang))
	var az:=Vector3(-sin(ang),0,cos(ang))
	var section:=[Vector2(.19,-1),Vector2(.8,-.86),Vector2(.945,-.55),Vector2(1,-.22),Vector2(.984,.21),Vector2(.88,.6),Vector2(.72,.84),Vector2(.47,.95),Vector2(.23,.99),Vector2(.001,1)]
	for cap in range(2 if snow>0 else 1):
		var levels:Array=section if not cap else [Vector2(.985,.55),Vector2(1.,.84),Vector2(.89,1.1),Vector2(.57,1.21),Vector2(.25,1.26),Vector2(.001,1.28)]
		for j in levels.size():
			var lev:Vector2=levels[j]
			for i in count:
				var t:=TAU*i/count
				var edge:=1.+.069*sin(3*t+seed)+.054*cos(5*t-seed*.44)+.024*sin(8*t+seed)
				var r:=lev.x*(snow if cap else 1.)*edge
				var u:=power(cos(t),e)*r
				var v:=power(sin(t),e)*r
				var h:=lev.y+.12*cos(seed)*u+.17*sin(seed)*v+.056*sin(4*t+seed)*r
				if cap:
					u+=.106*cos(seed)
					v+=.085
					h+=.09*(1.-snow)
				else:
					u+=.1*lev.y*sin(seed)
					v+=.053*lev.y*cos(seed)
					h+=.039*sin(3.*j+seed+t*3.)*r
				var p:=pos+ax*u*width+az*v*depth+Vector3.UP*h*height
				point(p,Color("f6f8ff") if cap else c,Vector2(u,v),Vector2(cap,seed))
				if j and i==count-1:
					for index in count:
						var a:=pts.size()-count+index
						var b:=a+1 if index+1<count else a+1-count
						patch(a-count,a,b-count,b)
			if j==levels.size()-1:
				var top:=pts.size()-count
				for k in range(1,count-1):tri(top,top+k+1,top+k)

func bake(scene:Node3D)->void:
	var count:=25
	for i in count:
		var a:=(i+.18*sin(4.3*i))*TAU/count
		var b:=(i+1+.18*sin(4.3*(i+1 if i+1<count else 0)))*TAU/count
		var mid:=(a+b)*.5
		var normal:=Vector3(cos(mid),0,sin(mid))
		var pos:=Vector3(17.45+2.884*cos(mid),.336,-5.07+2.103*sin(mid))
		var axis:=Vector3(-2.884*sin(mid),0,2.103*cos(mid))
		var w:=axis.length()*(b-a)*.61
		var h:=.356+.073*cos(i*2.7)+.041*sin(i*1.7)
		var d:=.443+.065*sin(i*3.65)
		var snow:=.76+.055*sin(i) if i%4!=2 and (mid<.91 or mid>2.52) else 0.
		block(pos+normal*.04*sin(i),w,h,d,atan2(axis.z,axis.x)+.16*cos(i),i,snow)
		var join:=Vector3(17.45+2.884*cos(a),.335,-5.07+2.103*sin(a))
		block(join-normal*.256,.254,.21+.054*sin(i),.193,mid+.3,47+i,0.)
		block(join+normal*.37,.243,.236+.048*cos(i),.302,mid-.18,81+i,0.)
	block(Vector3(19.72,.543,-6.79),.605,.59,.53,-.61,32,.0)
	block(Vector3(19.82,1.108,-6.86),.432,.177,.378,-.32,19,.83)
	finish(scene,scene.get_node("House"),"Stones",preload("res://snow_street/granite.gdshader"))
