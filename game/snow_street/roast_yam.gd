extends RefCounted
## 烤蜜薯牛皮纸包（Full）与递给 Banban 的空瘪折纸（Empty）。+Z 朝镜头，两节点原点均为 0，显隐交主会话。
## 同色三角形合并为单 ArrayMesh，经 p.bead 取材质缓存与挂载；无灯无特效，非方块拼装。
class Batch extends RefCounted:
	var b:Dictionary={}
	func tri(h:String,p0:Vector3,p1:Vector3,p2:Vector3,n:Vector3)->void:
		var cr:=(p1-p0).cross(p2-p0)
		if cr.length_squared()<1e-20:return
		var vb:=p1;var vc:=p2
		if cr.dot(n)>0.:
			vb=p2;vc=p1
		if not b.has(h):b[h]=[PackedVector3Array(),PackedVector3Array()]
		var vs:PackedVector3Array=b[h][0];var ns:PackedVector3Array=b[h][1]
		vs.append_array(PackedVector3Array([p0,vb,vc]))
		for i in 3:ns.append(n.normalized())
		b[h]=[vs,ns]
	func quad(h:String,a:Vector3,c:Vector3,d:Vector3,e:Vector3,n:Vector3)->void:
		tri(h,a,c,d,n);tri(h,a,d,e,n)
	func flush(p,root:Node3D)->void:
		for k in b:
			var h:=str(k);var arr:=[]
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX]=b[h][0];arr[Mesh.ARRAY_NORMAL]=b[h][1]
			var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
			var mi:MeshInstance3D=p.bead(root,Vector3.ZERO,Vector3.ONE,h);mi.name="M_"+h;mi.mesh=m
static func _hash(x:float)->float:return fposmod(sin(x*12.9898+78.233)*43758.5453,1.)
static func _disc(bt:Batch,h:String,c:Vector3,rx:float,ry:float,u:Vector3,n:Vector3,seg:=8)->void:
	var v:=n.cross(u).normalized()
	for i in seg:
		var a0:=i*TAU/seg;var a1:=(i+1)*TAU/seg
		bt.tri(h,c,c+u*cos(a0)*rx+v*sin(a0)*ry,c+u*cos(a1)*rx+v*sin(a1)*ry,n)
static func _ribbon(bt:Batch,h:String,pts:PackedVector3Array,w:float,n:Vector3)->void:
	if pts.size()<2:return
	for i in pts.size()-1:
		var d:=(pts[i+1]-pts[i]).normalized().cross(n).normalized()*w*.5
		if d.length_squared()>1e-10:bt.quad(h,pts[i]-d,pts[i]+d,pts[i+1]+d,pts[i+1]-d,n)
static func _ball(bt:Batch,h:String,c:Vector3,r:Vector3,seg:=8,rings:=5)->void:
	for i in rings:
		for j in seg:
			var p:=[]
			for q in [[i,j],[i+1,j],[i+1,j+1],[i,j+1]]:
				var th:float=PI*q[0]/rings;var ph:float=TAU*q[1]/seg
				p.append(c+Vector3(sin(th)*cos(ph),cos(th),sin(th)*sin(ph))*r*(1.+.15*sin(q[1]*2.3+q[0]*4.1+th*3.)))
			var n:Vector3=(p[1]+p[2])*.5-c
			bt.tri(h,p[0],p[1],p[2],n);bt.tri(h,p[0],p[2],p[3],n)
# Full 纸袋截面：超椭圆方袋、角部内折褶、侧壁折痕与微外张折口，外包络恰为 0.19×0.14，纸底 -.065、口 .065。
static func _bp(a:float,t:float)->Vector3:
	var hx:=lerpf(.083,.0975,t);var hz:=lerpf(.057,.0725,t)
	var x:=hx*signf(cos(a))*pow(absf(cos(a)),.38);var z:=hz*signf(sin(a))*pow(absf(sin(a)),.38)
	var sm:=exp(-pow(x/.05,2.)) if z>0. else 0.
	var off:=-absf(sin(a*9.+t*3.2))*.05*(.3+.7*absf(cos(a)))*(.4+.6*t)*(1.-.8*sm)
	x*=1.+off;z*=1.+off
	if absf(x)>.055:x-=signf(x)*.0028*maxf(0.,1.-absf(z)/.018)
	var y:=lerpf(-.065,.065,t)+(t*t*(.0035*sin(a*3.+.6)+.0025*cos(a*7.-1.1)) if t>0. else 0.)
	return Vector3(clampf(x,-.095,.095),y,clampf(z,-.07,.07))
static func _on_paper(x:float,y:float)->Vector3:
	var t:=clampf((y+.065)/.13,.03,.93);var lo:=0.;var hi:=PI
	for i in 16:
		var mid:=(lo+hi)*.5
		if _bp(mid,t).x>x:lo=mid
		else:hi=mid
	return _bp((lo+hi)*.5,t)+Vector3(0,0,.0014)
static func _doodle(b:Batch,h:String,uv:Array,w:float,closed:=false)->void:
	var pts:=PackedVector3Array()
	for q in uv:pts.append(_on_paper(q[0],q[1]))
	if closed and pts.size()>1:pts.append(pts[0])
	_ribbon(b,h,pts,w,Vector3(0,0,1))
static func _bag_mesh(b:Batch)->void:
	var na:=48;var nt:=12;var ring:=[]
	for i in nt+1:
		var row:=[]
		for j in na:row.append(_bp(j*TAU/na,float(i)/nt))
		ring.append(row)
	for i in nt:
		for j in na:
			var j1:=(j+1)%na
			var a:Vector3=ring[i][j];var c:Vector3=ring[i][j1];var d:Vector3=ring[i+1][j1];var e:Vector3=ring[i+1][j]
			var ctr:=(a+c+d+e)*.25;var no:=Vector3(ctr.x/.095,.12,ctr.z/.07).normalized()
			var lit:=no.dot(Vector3(-.35,.1,.93));var hs:=_hash(i*31.+j*7.)
			var h:="9e7042" if hs<.15 else ("d8b07c" if lit>.66 else ("cfa06a" if lit>.3 else ("b0804e" if lit<=0. else "c1915b")))
			if i>=10:h="d5ab77" if lit>.35 else "ba8d59"
			b.quad(h,a,c,d,e,no)
			if i>=1:b.quad("916439",Vector3(a.x*.97,a.y,a.z*.955),Vector3(c.x*.97,c.y,c.z*.955),Vector3(d.x*.97,d.y,d.z*.955),Vector3(e.x*.97,e.y,e.z*.955),-no)
			if i==nt-1:b.quad("dfc08e",d,e,Vector3(e.x*.97,e.y,e.z*.955),Vector3(d.x*.97,d.y,d.z*.955),Vector3(0,1,0)+no*.3)
	for j in na:
		b.tri("9e7042",Vector3(0,-.065,0),ring[0][j],ring[0][(j+1)%na],Vector3.DOWN)
		var p0:Vector3=ring[1][j];var p1:Vector3=ring[1][(j+1)%na];b.tri("7f5430",Vector3(0,-.056,0),Vector3(p1.x*.97,-.056,p1.z*.955),Vector3(p0.x*.97,-.056,p0.z*.955),Vector3.UP)
	# 手绘小图案：歪头蜜薯线稿、纤维与暖香气短线、小红心与底注线。
	var oval:=[]
	for i in 18:
		var a:=i*TAU/18.;var px:=cos(a)*.0155*(1.+.08*sin(i*2.1));var py:=sin(a)*.022
		oval.append(Vector2(-.004+px*cos(-.36)-py*sin(-.36),-.028+px*sin(-.36)+py*cos(-.36)))
	_doodle(b,"7d4b2a",oval,.0023,true)
	_doodle(b,"7d4b2a",[Vector2(-.009,-.026),Vector2(-.002,-.032),Vector2(.005,-.034)],.0017)
	_doodle(b,"7d4b2a",[Vector2(-.011,-.02),Vector2(-.004,-.014),Vector2(.003,-.011)],.0018)
	_doodle(b,"7d4b2a",[Vector2(-.009,.002),Vector2(-.013,.009),Vector2(-.008,.016),Vector2(-.011,.022)],.0018)
	_doodle(b,"7d4b2a",[Vector2(.001,.004),Vector2(-.003,.012),Vector2(.002,.019)],.0018)
	_doodle(b,"7d4b2a",[Vector2(-.008,-.049),Vector2(0.,-.051),Vector2(.008,-.049)],.0018)
	var heart:=[]
	for i in 14:
		var t:=i*TAU/14.;heart.append(Vector2(.024+.0022*16.*pow(sin(t),3.),.005+.0022*(13.*cos(t)-5.*cos(2.*t)-2.*cos(3.*t)-cos(4.*t))))
	_doodle(b,"b64932",heart,.0021,true)
# 烤蜜薯本体（闭合有机曲面，薯尖精确 y=.218）+ 前上切开蜜芯椭圆与焦糖皮厚边。
static func _yam(b:Batch)->void:
	const NR:=28;const NA:=48
	for i in NR:
		for j in NA:
			var pts:=[]
			for q in [[i,j],[i+1,j],[i+1,j+1],[i,j+1]]:
				var v:float=q[0]/float(NR);var a:float=TAU*q[1]/NA
				var rf:=pow(maxf(0.,sin(PI*pow(v,.8))),.55)*(1.+.04*sin(3.*a+v*7.)+.03*cos(5.*a-v*11.))
				pts.append(Vector3(.003*sin(v*4.2)+.062*rf*cos(a),lerpf(-.058,.218,v),-.008-.008*v+.05*rf*sin(a)))
			var g:Vector3=(pts[0]+pts[1]+pts[2])/3.;var no:=Vector3(g.x,g.y*.12+.004,g.z+.01).normalized()
			var lit:=no.dot(Vector3(-.4,.15,.9))
			var h:="4f2422" if lit<.05 else ("5c2a2b" if lit<.28 else ("8c4228" if lit>.68 else "6f3227"))
			if sin(g.x*210.+g.y*95.)*cos(g.z*180.-g.y*60.)>.58 and lit>.15:h="b65c24"
			b.quad(h,pts[0],pts[1],pts[2],pts[3],no)
	var n:=Vector3(0.,.45,sqrt(1.-.2025)).normalized();var u:=Vector3(1,0,0);var vv:=Vector3(0,n.z,-n.y);var cc:=Vector3(0.,.124,.045);var na:=48
	var rim:=func(s:float)->Vector3:return cc+(u*.047*cos(s)+vv*.055*sin(s))*(1.+.03*sin(3.*s+.5))
	var flesh:=[];var fracs:=[0.,.28,.55,.78,.9,1.]
	for k in fracs.size():
		var row:=[]
		for j in na:
			var rp:Vector3=rim.call(j*TAU/na);row.append(cc+(rp-cc)*fracs[k]+n*(.004*(1.-fracs[k]*fracs[k])))
		flesh.append(row)
	var fc:=["ffd259","f9c84a","f4b736","ea9c26","c46a1c"]
	for k in fracs.size()-1:
		for j in na:b.quad(fc[k],flesh[k][j],flesh[k+1][j],flesh[k+1][(j+1)%na],flesh[k][(j+1)%na],n)
	# 焦糖皮厚边裙：外圈沿 -Z 嵌入薯皮，内圈精确接蜜芯边缘，包住切口不露缝。
	var out:=[]
	for j in na:
		var s:=j*TAU/na;var rp:Vector3=rim.call(s)
		var st:Vector3=cc+(rp-cc)+(u*cos(s)+vv*sin(s))*.016;var found:=st
		for q in 40:
			var cand:Vector3=st+Vector3(0,0,-.00225*q);var v:float=(cand.y+.058)/.276
			var cx:=.003*sin(v*4.2);var cz:=-.008-.008*v;var aa:=atan2(cand.z-cz,cand.x-cx)
			var wob:=1.+.04*sin(3.*aa+v*7.)+.03*cos(5.*aa-v*11.)
			var rf:=pow(maxf(0.,sin(PI*pow(clampf(v,.001,.999),.8))),.55)
			if pow((cand.x-cx)/(.062*rf*wob),2.)+pow((cand.z-cz)/(.05*rf*wob),2.)<.86:
				found=cand;break
		out.append(found)
	for j in na:b.quad("9c4d21" if j%3 else "7c371e",out[j],flesh[5][j],flesh[5][(j+1)%na],out[(j+1)%na],(flesh[5][j]-cc).normalized()+n)
	# 撕扯纤维束与焦糖蜜斑，各自错开高度避免共面闪烁。
	for m in 30:
		var rp:Vector3=rim.call(m*TAU/30.+.07*sin(m*3.7));var pts:=PackedVector3Array()
		for q in 4:
			var rr:=.14+.7*q/3.;pts.append(cc+(rp-cc)*rr+n*(.004*(1.-rr*rr)+.0006+m*.00007))
		_ribbon(b,["ffe08a","ffd259","f4b736"][m%3],pts,.0014+.0008*(m%3),n)
	for m in 12:
		var rp:Vector3=rim.call(m*2.399);var rr:=.2+.5*_hash(m+9.)
		_disc(b,"c46a1c" if m%2 else "b65c24",cc+(rp-cc)*rr+n*(.004*(1.-rr*rr)+.0038+m*.0002),.0018+.0013*_hash(m*2.),.0014+.0009*_hash(m*5.),u,n,7)
static func _full(b:Batch)->void:
	_bag_mesh(b);_yam(b)
	for i in 6:_ball(b,"f9c84a" if i%2 else "b65c24",Vector3(-.03+i*.012,.062,.056),Vector3(.0042,.0032,.0032),7,4)
# Empty：空瘪折纸，宽 0.19、厚 0.052、高 0.105，y∈[-0.0525,0.0525] 中点原点。
static func _ep(a:float,t:float)->Vector3:
	var pinch:=sin(PI*t);var hx:=lerpf(.082,.095,t)-.004*pinch;var hz:=lerpf(.012,.0229,t)-.0055*pinch
	var x:=hx*signf(cos(a))*pow(absf(cos(a)),.32);var z:=hz*signf(sin(a))*pow(absf(sin(a)),.32)
	var crumple:=.0025*sin(a*7.+t*9.)+.0018*cos(a*11.-t*13.)
	x+=crumple*.7*signf(x);z+=crumple*.9
	return Vector3(clampf(x,-.095,.095),lerpf(-.0525,.0495+.003*cos(a*4.),t),clampf(z,-.026,.026))
static func _empty_mesh(b:Batch)->void:
	var na:=40;var nt:=10;var ring:=[]
	for i in nt+1:
		var row:=[]
		for j in na:row.append(_ep(j*TAU/na,float(i)/nt))
		ring.append(row)
	for i in nt:
		for j in na:
			var j1:=(j+1)%na
			var a:Vector3=ring[i][j];var c:Vector3=ring[i][j1];var d:Vector3=ring[i+1][j1];var e:Vector3=ring[i+1][j]
			var ctr:=(a+c+d+e)*.25;var no:=Vector3(ctr.x/.095,.04,ctr.z/.026).normalized()
			var lit:=no.dot(Vector3(-.3,.25,.92));var hs:=_hash(i*19.+j*5.)
			var h:="d8b07c" if lit>.62 else ("a37445" if lit<.08 else ("b1804d" if hs<.18 else "c2925c"))
			if i<1:h="9e7042" if lit<=.2 else "b48450"
			var st:=pow((ctr.x-.018)/.024,2.)+pow((ctr.y+.014)/.015,2.)
			if st<1.+.3*sin(j*2.7) and ctr.z>0.:h="a97847"
			b.quad(h,a,c,d,e,no)
			if i==nt-1:b.quad("d9b37e",d,e,Vector3(c.x*.88,.03,c.z*.32),Vector3(a.x*.88,.03,a.z*.32),Vector3(0,1,0)+no*.2)
	for j in na:
		var p0:Vector3=ring[nt][j];var p1:Vector3=ring[nt][(j+1)%na]
		b.tri("6f4828",Vector3(0,.024,0),Vector3(p1.x*.88,.03,p1.z*.32),Vector3(p0.x*.88,.03,p0.z*.32),Vector3.UP)
	for i in 5:
		var a0:=.6+i*.38;var p0:=_ep(a0,.99);var p1:=_ep(a0+.32,.99)
		b.quad("cfa06a" if i%2 else "b48450",p0,Vector3(p0.x*.76,.041+i*.001,p0.z*.45),Vector3(p1.x*.76,.039+i*.001,p1.z*.45),p1,Vector3(0,.7,1.).normalized())
	for cr in [[.3,.86,.32],[.62,.92,.55],[.44,.8,.78]]:
		var pts:=PackedVector3Array()
		for s in 5:pts.append(_ep(lerpf(cr[0],cr[1],s/4.)*PI+cr[2],.12+s*.17)+Vector3(0,0,.0009))
		_ribbon(b,"9e7042" if cr[2]>.6 else "d9b37e",pts,.0018,Vector3(0,0,1))
	# 沾一点薯渣：折口与折痕上的蜜薯碎粒和焦糖小点。
	for i in 13:
		if i<6:_ball(b,["e59b2c","f5c44a","b65c24"][i%3],_ep(.9+i*.28,.93)+Vector3(0,-.001,-.0015),Vector3(.004,.0028,.0024),7,4)
		elif i<10:_ball(b,"f5c44a" if i%2 else "b65c24",_ep(1.25+(i-6)*.24,.3+(i-6)*.14)+Vector3(0,0,.002),Vector3(.0035,.0028,.002),7,4)
		else:_ball(b,"6f321f",_ep(1.05+(i-10)*.42,.68-(i-10)*.12)+Vector3(0,0,.0016),Vector3(.002,.0018,.0015),6,4)

static func build(p,root:Node3D)->void:
	var full:=Node3D.new();full.name="Full";root.add_child(full)
	var empty:=Node3D.new();empty.name="Empty";root.add_child(empty)
	var bf:=Batch.new();_full(bf);bf.flush(p,full)
	var be:=Batch.new();_empty_mesh(be);be.flush(p,empty)
