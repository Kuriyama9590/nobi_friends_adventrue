extends SceneTree
const Fruit=preload("res://snow_street/citrus.gd")
const Bath=preload("res://snow_street/bath_motion.gd")
var bad:=0
var frames:=0
var gap:=INF
var stride:=0.
var details:=""
func _initialize():run.call_deferred()

func run():
	for phase in 24:
		var fruit:=Fruit.new()
		var hz:=60 if phase%2==0 else 24
		var last:=PackedVector2Array()
		for frame in range(hz*14+1):
			var t:=float(frame)/hz
			var now:=phase*2.47+t
			var bodies:=PackedVector3Array()
			for slot in 5:
				var i:=(phase+slot)%5
				var scale:float=[1.,1.,1.,.75,.58][i]
				var pos:Vector3=Bath.sample(Vector3(13.75,0,-5.),t,slot,false,scale,{}).p
				bodies.append(Vector3(pos.x,pos.z,((.65 if i==2 else .58)*scale+.14)*(1.-smoothstep(.49,.695,pos.y))))
			fruit.step(now,bodies)
			var before:=fruit.points.duplicate()
			fruit.step(now,bodies)
			if before!=fruit.points:bad+=1
			for i in 6:
				var p:Vector2=fruit.points[i]
				if (p/Fruit.BANK).length()>1.0001 or p.distance_to(Vector2(1.77,-.96))<.3499:bad+=1
				for j in i:
					if p.distance_to(fruit.points[j])<.2649:bad+=1
				for b in bodies:
					var dist:=p.distance_to(Vector2(b.x,b.y)-Fruit.CENTER)-b.z
					if dist<-.0001:bad+=1
					gap=minf(gap,dist)
				if last.size():
					var travel:=p.distance_to(last[i])
					if travel>stride:
						stride=travel
						details=str(phase," @",t," #",i," ",last[i]," -> ",p)
				frames+=1
			last=before
	print("Citrus ",frames," samples, margin ",gap,", maximum frame step ",stride," ",details,", failures ",bad)
	quit(int(bad!=0))
