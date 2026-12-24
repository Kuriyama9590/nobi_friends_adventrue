extends RefCounted

static func _crow(i:int,j:int)->float:
	var k:=clampi(i,0,20)
	var a:=PI*(float(k)/20.0-0.5)
	var r:=cos(a)
	if j==0:
		return 7.0+65.0*sin(a)
	if j==1:
		return 83.0*r*(1.0-0.086*sin(a))
	return 78.0*r

static func _cinterp(t:float,j:int)->float:
	var fl:=clampf(t,0.0,19.999)
	var i:=floori(fl)
	var u:=fl-float(i)
	var a:=_crow(i-1,j)
	var b:=_crow(i,j)
	var c:=_crow(i+1,j)
	var d:=_crow(i+2,j)
	return b+0.5*u*(c-a+u*(2.0*a-5.0*b+4.0*c-d+u*(3.0*(b-c)+d-a)))

static func _fur_t(y:float)->float:
	var lo:=0.0
	var hi:=20.0
	for k in 24:
		var m:=(lo+hi)*0.5
		if _cinterp(m,0)*0.01<y:
			lo=m
		else:
			hi=m
	return (lo+hi)*0.5

static func _fur(y:float,phi:float)->Vector3:
	var t:=_fur_t(y)
	var yc:=_cinterp(t,0)
	var x:=_cinterp(t,1)*sin(phi)*0.01
	var z:=_cinterp(t,2)*cos(phi)*0.84
	if z>0.0:
		var t1:=(yc+23.0)/20.0
		var t2:=(yc-18.0)/20.0
		z+=minf(1.0,z/60.0)*(4.0*exp(-t1*t1)-1.8*exp(-t2*t2))
	else:
		z*=0.935
	z*=0.01
	var yl:=yc*0.01
	var ct:=cos(-0.026)
	var st:=sin(-0.026)
	return Vector3(x,yl*ct-z*st,yl*st+z*ct+0.014)

static func _fur_n(y:float,phi:float)->Vector3:
	var pa:=_fur(y,phi+0.02)-_fur(y,phi-0.02)
	var py:=_fur(minf(0.69,y+0.008),phi)-_fur(maxf(-0.54,y-0.008),phi)
	return pa.cross(py).normalized()

static func _fur_z(phi:float,z0:float)->Vector3:
	var lo:=0.23
	var hi:=0.70
	for k in 22:
		var m:=(lo+hi)*0.5
		if _fur(m,phi).z>z0:
			lo=m
		else:
			hi=m
	return _fur((lo+hi)*0.5,phi)

static func _yb(d:Vector3)->Basis:
	var y:=d.normalized()
	var ref:=Vector3(1.0,0.0,0.0) if absf(y.x)<0.9 else Vector3(0.0,0.0,1.0)
	var z:=ref.cross(y).normalized()
	var x:=y.cross(z)
	return Basis(x,y,z)

static func _fb(n:Vector3,up:Vector3=Vector3(0.0,1.0,0.0),roll:float=0.0)->Basis:
	var z:=n.normalized()
	var u:=up
	if absf(z.dot(u))>0.96:
		u=Vector3(0.0,0.0,1.0)
		if absf(z.dot(u))>0.96:
			u=Vector3(1.0,0.0,0.0)
	var y:=(u-z*u.dot(z)).normalized()
	var x:=y.cross(z)
	var bas:=Basis(x,y,z)
	return bas*Basis(Vector3(0.0,0.0,1.0),roll) if roll!=0.0 else bas

static func _disc(b,p:Vector3,n:Vector3,d:float,h:float,c:String,embed:float=0.008)->void:
	var u:=n.normalized()
	b.cyl(p+u*(h*0.5-embed),Vector3(d,h,d),c,_yb(u))

static func _mount(b,s:Vector3,n:Vector3,d:float,c:String,h:float=0.03,embed:float=0.008)->Vector3:
	_disc(b,s,n,d,h,c,embed)
	return s+n.normalized()*(h-embed)

static func _leaf(b,base:Vector3,dir:Vector3,n:Vector3,len:float,wid:float,c:String)->void:
	var z:=n.normalized()
	var y:=(dir-z*dir.dot(z))
	if y.length_squared()<0.000001:
		y=Vector3(0.0,1.0,0.0)
	y=y.normalized()
	var x:=y.cross(z)
	var rot:=Basis(x,y,z)
	b.soft(base+y*(len*0.40),Vector3(wid,len*0.82,wid*0.34),c,rot)
	b.cone(base+y*(len*0.78),Vector3(wid*0.72,len*0.36,wid*0.32),c,rot)

static func _blossom(b,s:Vector3,n:Vector3,r:float,petal:String,core:String)->void:
	var u:=n.normalized()
	var rot:=_fb(u)
	for i in 5:
		var a:=TAU*float(i)/5.0+0.3
		var lp:=Vector3(cos(a)*r*0.60,sin(a)*r*0.60,r*0.18)
		b.ball(s+rot*lp,Vector3(r*0.76,r*0.76,r*0.44),petal,rot)
	b.ball(s+u*(r*0.34),Vector3(r*0.56,r*0.56,r*0.32),core,rot)

static func _bow(b,c:Vector3,n:Vector3,w:float,col:String,knot:String,roll:float=0.0)->void:
	var rot:=_fb(n,Vector3(0.0,1.0,0.0),roll)
	b.soft(c,Vector3(w*0.26,w*0.26,w*0.22),knot,rot)
	for s in [-1.0,1.0]:
		var lr:=rot*Basis(Vector3(0.0,0.0,1.0),-s*0.28)
		b.soft(c+rot*Vector3(s*w*0.28,0.0,0.0),Vector3(w*0.44,w*0.30,w*0.18),col,lr)
		b.soft(c+rot*Vector3(s*w*0.14,-w*0.22,-w*0.03),Vector3(w*0.14,w*0.32,w*0.12),col,rot*Basis(Vector3(0.0,0.0,1.0),s*0.22))

static func _studs(b,y:float,phi:float,r:float,c:String,gem:String)->void:
	for s in [-1.0,1.0]:
		var sf:=_fur(y,s*phi)
		var nf:=_fur_n(y,s*phi)
		var top:=_mount(b,sf,nf,r*2.2,c,0.018,0.007)
		b.ball(top+nf*(r*0.45),Vector3(r*2.0,r*2.0,r*1.6),gem,_fb(nf))

static func cart(b,index:int)->void:
	match index:
		0:
			_cart0(b)
		1:
			_cart1(b)
		2:
			_cart2(b)
		3:
			_cart3(b)
		4:
			_cart4(b)
		5:
			_cart5(b)
		6:
			_cart6(b)
		7:
			_cart7(b)
		8:
			_cart8(b)
		9:
			_cart9(b)
		10:
			_cart10(b)

static func _cart0(b)->void:
	b.soft(Vector3(0.0,0.30,0.0),Vector3(1.56,0.10,1.26),"f2E2A38")
	b.soft(Vector3(0.0,0.343,0.0),Vector3(1.565,0.02,1.265),"f3D3748")
	b.soft(Vector3(0.0,0.257,0.0),Vector3(1.565,0.02,1.265),"f3D3748")
	b.ball(Vector3(0.52,0.31,-0.61),Vector3(0.15,0.13,0.14),"f2E2A38")
	b.rod(Vector3(0.54,0.30,-0.62),Vector3(0.70,0.15,-0.73),0.028,"f2E2A38")
	b.rod(Vector3(0.50,0.30,-0.62),Vector3(0.56,0.12,-0.76),0.026,"f3D3748")
	var front:=_mount(b,Vector3(-0.32,0.302,0.63),Vector3(0.0,0.0,1.0),0.145,"mD8A656",0.026,0.008)
	b.ball(front+Vector3(0.0,-0.004,0.016),Vector3(0.088,0.072,0.038),"gC83A26")
	b.cone(front+Vector3(-0.024,0.026,0.014),Vector3(0.04,0.052,0.032),"gE06030",Basis(Vector3(0.0,0.0,1.0),-0.24))
	b.cone(front+Vector3(0.022,0.024,0.014),Vector3(0.036,0.046,0.032),"gE06030",Basis(Vector3(0.0,0.0,1.0),0.2))
	b.ball(front+Vector3(0.0,-0.006,0.034),Vector3(0.042,0.044,0.02),"pF5B942")
	b.ball(front+Vector3(-0.012,0.012,0.044),Vector3(0.02,0.024,0.012),"pFFE08A")
	var a:=Vector3(0.62,0.28,0.56)
	var e:=Vector3(0.90,0.72,0.46)
	b.rod(a,e,0.013,"wC99A5E")
	for t in [0.58,0.73,0.88]:
		var p:Vector3=a.lerp(e,t)
		b.ball(p,Vector3(0.088,0.082,0.088),"gA8522B")
	for t in [0.655,0.805]:
		var q:Vector3=a.lerp(e,t)
		b.ball(q,Vector3(0.066,0.056,0.066),"g7FAE4F")
	b.ball(a.lerp(e,0.73)+Vector3(0.0,0.012,0.04),Vector3(0.028,0.02,0.018),"pE8A843")

static func _cart1(b)->void:
	var yb:=0.575
	for i in 8:
		var phi:=TAU*float(i)/8.0
		var sf:=_fur(yb,phi)
		var nf:=_fur_n(yb,phi)
		var seg:=sf+nf*0.012
		b.soft(seg,Vector3(0.42,0.095,0.11),"f274461",_fb(nf))
	b.soft(Vector3(0.0,0.72,-0.02),Vector3(0.78,0.24,0.68),"fF8F0DC")
	b.ball(Vector3(0.0,0.71,0.20),Vector3(0.56,0.26,0.46),"fF8F0DC")
	b.ball(Vector3(-0.26,0.70,0.0),Vector3(0.42,0.24,0.56),"fF8F0DC")
	b.ball(Vector3(0.26,0.70,0.0),Vector3(0.42,0.24,0.56),"fF8F0DC")
	var sf0:=_fur(yb,0.0)
	var nf0:=_fur_n(yb,0.0)
	var face0:=sf0+nf0*(0.012+0.055)
	var bp:=_fb(nf0)
	var fp:=_mount(b,face0,nf0,0.14,"mD8B052",0.022,0.01)
	for dx in [-0.064,0.0,0.064]:
		var p:Vector3=fp+bp*Vector3(dx,0.0,0.026)
		b.ball(p,Vector3(0.07,0.066,0.06),"gD9963E",bp)
		b.ball(p+bp*Vector3(0.0,0.012,0.03),Vector3(0.03,0.024,0.016),"g6E3420",bp)
	b.rod(fp+bp*Vector3(-0.09,-0.02,0.014),fp+bp*Vector3(0.09,0.036,0.014),0.006,"wC99A5E")

static func _cart2(b)->void:
	for i in 5:
		var phi:=-0.85+1.7*float(i)/4.0
		var sf:=_fur(0.60,phi)
		var nf:=_fur_n(0.60,phi)
		b.soft(sf+nf*0.014,Vector3(0.27,0.11,0.11),"fF1E4CC",_fb(nf))
	for phi in [PI-0.72,PI,PI+0.72]:
		var sb:=_fur(0.60,phi)
		var nb:=_fur_n(0.60,phi)
		b.soft(sb+nb*0.014,Vector3(0.30,0.11,0.11),"f8A3B53",_fb(nb))
	b.soft(Vector3(0.0,0.74,-0.03),Vector3(0.86,0.24,0.74),"f8A3B53")
	b.ball(Vector3(-0.08,0.86,-0.05),Vector3(0.66,0.26,0.62),"f8A3B53")
	b.ball(Vector3(-0.12,1.02,-0.05),Vector3(0.25,0.23,0.25),"fF6ECD0")
	var sfc:=_fur(0.60,0.0)
	var nfc:=_fur_n(0.60,0.0)
	var facec:=sfc+nfc*(0.014+0.055)
	var bc:=_fb(nfc)
	var fc:=_mount(b,facec,nfc,0.125,"mD8A656",0.022,0.008)
	b.ball(fc+bc*Vector3(0.0,0.0,0.016),Vector3(0.135,0.068,0.045),"p7E3F30",bc*Basis(Vector3(0.0,0.0,1.0),-0.32))
	b.ball(fc+bc*Vector3(0.024,-0.006,0.036),Vector3(0.068,0.042,0.024),"gF2B954",bc*Basis(Vector3(0.0,0.0,1.0),-0.32))
	b.ball(fc+bc*Vector3(0.026,-0.002,0.048),Vector3(0.024,0.016,0.012),"gFFD27A",bc)
	b.box(fc+bc*Vector3(-0.04,-0.006,0.037),Vector3(0.01,0.026,0.012),"p5C2B22",bc*Basis(Vector3(0.0,0.0,1.0),-0.32))
	b.box(fc+bc*Vector3(0.0,-0.04,0.022),Vector3(0.05,0.016,0.016),"f8A3B53",bc)

static func _cart3(b)->void:
	b.soft(Vector3(0.0,0.33,0.0),Vector3(1.42,0.18,1.20),"f2B4B5E")
	b.ball(Vector3(-0.60,0.28,-0.52),Vector3(0.18,0.16,0.16),"f2B4B5E")
	b.rod(Vector3(-0.62,0.26,-0.54),Vector3(-0.74,0.12,-0.62),0.03,"f2B4B5E")
	b.rod(Vector3(-0.58,0.26,-0.54),Vector3(-0.60,0.10,-0.68),0.028,"f2B4B5E")
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.27,0.35,0.60),n,0.17,"mC99A52",0.06,0.04)
	b.ball(f+Vector3(0.01,0.0,0.022),Vector3(0.23,0.11,0.045),"gC9883E",Basis(Vector3(0.0,0.0,1.0),0.12))
	b.soft(f+Vector3(-0.122,0.032,0.018),Vector3(0.075,0.05,0.034),"gBE7A32",Basis(Vector3(0.0,0.0,1.0),0.42))
	b.soft(f+Vector3(-0.122,-0.032,0.018),Vector3(0.075,0.05,0.034),"gBE7A32",Basis(Vector3(0.0,0.0,1.0),-0.2))
	for k in 3:
		var x:=-0.045+float(k)*0.045
		b.box(f+Vector3(x+0.01,0.002,0.044),Vector3(0.014,0.082,0.016),"w8F5320",Basis(Vector3(0.0,0.0,1.0),-0.22))
	b.ball(f+Vector3(0.092,0.018,0.044),Vector3(0.02,0.02,0.016),"g4A2420")
	var f2:=_mount(b,Vector3(0.33,0.35,0.60),n,0.125,"mC99A52",0.06,0.04)
	b.ball(f2+Vector3(0.0,0.0,0.02),Vector3(0.078,0.07,0.05),"pFBF4E2")
	b.ball(f2+Vector3(-0.016,0.012,0.044),Vector3(0.028,0.026,0.02),"gB5362B")
	b.ball(f2+Vector3(0.018,-0.008,0.044),Vector3(0.028,0.026,0.02),"gB5362B")
	b.soft(f2+Vector3(0.03,0.034,0.034),Vector3(0.05,0.024,0.018),"f6E9E4E",Basis(Vector3(0.0,0.0,1.0),0.45))

static func _cart4(b)->void:
	b.soft(Vector3(0.0,0.73,-0.03),Vector3(0.96,0.26,0.96),"fF2E6CC")
	b.soft(Vector3(-0.34,0.67,-0.02),Vector3(0.42,0.22,0.86),"fF2E6CC",Basis(Vector3(0.0,0.0,1.0),0.22))
	b.soft(Vector3(0.34,0.67,-0.02),Vector3(0.42,0.22,0.86),"fF2E6CC",Basis(Vector3(0.0,0.0,1.0),-0.22))
	for i in 5:
		var x:=-0.46+0.23*float(i)
		var phi:=atan2(x,0.48)
		var sf:=_fur(0.45,phi)
		var nf:=_fur_n(0.45,phi)
		b.soft(sf+nf*0.02,Vector3(0.28,0.135,0.12),"f2D625E",_fb(nf))
	b.soft(Vector3(-0.34,0.515,0.48),Vector3(0.26,0.024,0.13),"f2D625E",Basis(Vector3(0.0,1.0,0.0),-0.62))
	b.soft(Vector3(0.34,0.515,0.48),Vector3(0.26,0.024,0.13),"f2D625E",Basis(Vector3(0.0,1.0,0.0),0.62))
	for s in [-1.0,1.0]:
		b.soft(Vector3(s*0.74,0.26,0.16),Vector3(0.15,0.34,0.30),"fF2E6CC",Basis(Vector3(0.0,1.0,0.0),s*0.22))
		b.rod(Vector3(s*0.56,0.44,0.30),Vector3(s*0.72,0.36,0.22),0.045,"fF2E6CC")
		b.rod(Vector3(s*0.76,0.11,0.19),Vector3(s*0.81,-0.07,0.23),0.016,"f2D625E")
		b.ball(Vector3(s*0.82,-0.10,0.23),Vector3(0.11,0.11,0.11),"fF2E6CC")
	var sf0:=_fur(0.45,0.32)
	var nf0:=_fur_n(0.45,0.32)
	var bp:=_fb(nf0)
	var fp:=_mount(b,sf0+nf0*0.07,nf0,0.13,"mD8A656",0.022,0.008)
	b.rod(fp+bp*Vector3(-0.03,-0.04,0.012),fp+bp*Vector3(0.03,0.048,0.012),0.007,"wC99A5E")
	b.ball(fp+bp*Vector3(-0.014,0.018,0.026),Vector3(0.076,0.072,0.03),"gF5E9C8")
	b.ball(fp+bp*Vector3(0.018,-0.016,0.028),Vector3(0.062,0.056,0.032),"gC68A3A")
	b.ball(fp+bp*Vector3(0.02,-0.016,0.045),Vector3(0.024,0.022,0.014),"g8E5424")

static func _cart5(b)->void:
	b.soft(Vector3(0.0,0.285,0.0),Vector3(1.55,0.095,1.25),"fAA3021")
	b.soft(Vector3(0.0,0.34,0.0),Vector3(1.56,0.034,1.26),"fF8F0DE")
	b.ball(Vector3(-0.52,0.30,-0.60),Vector3(0.15,0.13,0.14),"fAA3021")
	b.rod(Vector3(-0.54,0.29,-0.61),Vector3(-0.68,0.14,-0.72),0.028,"fAA3021")
	b.rod(Vector3(-0.50,0.29,-0.61),Vector3(-0.55,0.12,-0.75),0.026,"fF8F0DE")
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.28,0.308,0.63),n,0.155,"mD8A656",0.028,0.008)
	b.ball(f+Vector3(0.0,-0.006,0.024),Vector3(0.145,0.10,0.085),"g2B4A6E")
	b.soft(f+Vector3(0.0,0.036,0.024),Vector3(0.152,0.026,0.09),"gF6F1E2")
	b.soft(f+Vector3(0.0,0.043,0.028),Vector3(0.126,0.018,0.064),"gE8B854")
	b.ball(f+Vector3(-0.034,0.052,0.042),Vector3(0.048,0.02,0.034),"pE8A4B8")
	b.box(f+Vector3(0.044,0.064,0.024),Vector3(0.036,0.044,0.012),"f1F3220",Basis(Vector3(1.0,0.0,0.0),-0.2))
	b.ball(f+Vector3(0.004,0.052,0.052),Vector3(0.034,0.03,0.022),"gFDF8EE")
	b.ball(f+Vector3(0.004,0.052,0.064),Vector3(0.014,0.014,0.01),"pE86A8A")
	b.ball(f+Vector3(-0.012,0.056,0.056),Vector3(0.014,0.014,0.012),"g6FA34A")
	b.rod(f+Vector3(0.03,0.04,0.012),f+Vector3(0.15,0.145,0.012),0.0065,"w8B5A34")
	b.rod(f+Vector3(0.05,0.04,0.018),f+Vector3(0.175,0.135,0.018),0.0065,"w8B5A34")

static func _cart6(b)->void:
	for i in 8:
		if i==2 or i==6:
			continue
		var phi:=TAU*float(i)/8.0
		var px:=0.55*sin(phi)
		var pz:=0.43*cos(phi)+0.014
		var rot:=Basis(Vector3(0.0,1.0,0.0),phi)
		b.soft(Vector3(px,0.575,pz),Vector3(0.40,0.095,0.12),"f5A262C",rot)
	b.soft(Vector3(0.0,0.70,-0.01),Vector3(1.0,0.24,0.88),"f9E2B3A")
	b.soft(Vector3(-0.26,0.68,-0.01),Vector3(0.52,0.20,0.82),"f9E2B3A")
	b.soft(Vector3(0.26,0.68,-0.01),Vector3(0.52,0.20,0.82),"f9E2B3A")
	b.cyl(Vector3(0.0,0.80,0.0),Vector3(0.18,0.03,0.18),"mC99A52")
	b.ball(Vector3(0.0,0.845,0.0),Vector3(0.135,0.09,0.135),"mE6AE52")
	b.cyl(Vector3(0.0,0.575,0.50),Vector3(0.115,0.024,0.115),"mE6AE52",_yb(Vector3(0.0,0.0,1.0)))
	b.box(Vector3(0.0,0.575,0.514),Vector3(0.062,0.062,0.012),"pB5362B",Basis(Vector3(0.0,0.0,1.0),0.785))
	var dc:=Vector3(0.28,0.69,0.43)
	b.ball(dc+Vector3(0.0,-0.012,0.02),Vector3(0.14,0.062,0.05),"gF0CF94",Basis(Vector3(0.0,0.0,1.0),0.06))
	b.ball(dc+Vector3(-0.062,0.012,0.018),Vector3(0.07,0.045,0.044),"gF0CF94",Basis(Vector3(0.0,0.0,1.0),0.45))
	b.ball(dc+Vector3(0.062,0.012,0.018),Vector3(0.07,0.045,0.044),"gF0CF94",Basis(Vector3(0.0,0.0,1.0),-0.3))
	for k in 4:
		b.ball(dc+Vector3(-0.042+0.028*float(k),0.004+0.004*float(k),0.042),Vector3(0.024,0.026,0.024),"gE3B265")
	b.soft(dc+Vector3(0.0,-0.036,0.022),Vector3(0.11,0.018,0.036),"gC98A3E",Basis(Vector3(0.0,0.0,1.0),0.06))

static func _cart7(b)->void:
	var z0:=0.31
	for i in 7:
		var phi:=-0.88+1.76*float(i)/6.0
		var p:=_fur_z(phi,z0)
		var y:=clampf(p.y,-0.4,0.68)
		var nf:=_fur_n(y,phi)
		var nxy:=Vector3(nf.x,nf.y,0.0).normalized()
		var zz:=Vector3(0.0,0.0,1.0)
		var xx:=nxy.cross(zz).normalized()
		var yy:=zz.cross(xx)
		var rot:=Basis(xx,yy,zz)
		b.soft(p+nxy*0.016,Vector3(0.24,0.10,0.15),"f397564",rot)
	var fdir:=_fb(Vector3(0.0,0.0,1.0))
	var clip:=Vector3(0.34,0.628,0.34)
	b.soft(clip,Vector3(0.19,0.03,0.12),"mD8B45A",Basis(Vector3(0.0,0.0,1.0),0.62))
	var a:=Vector3(0.26,0.59,0.39)
	var e:=Vector3(0.58,0.89,0.39)
	b.rod(a,e,0.011,"wC99A5E")
	var cols:=["fF2B4C6","fFF8EC","f9AC46E"]
	var ts:=[0.42,0.64,0.86]
	for k in 3:
		b.ball(a.lerp(e,ts[k]),Vector3(0.106,0.102,0.106),cols[k])
	b.ball(clip+Vector3(0.02,0.042,0.04),Vector3(0.02,0.02,0.02),"mE6AE52")
	_bow(b,Vector3(0.31,0.655,0.43),Vector3(0.25,0.2,0.95),0.16,"fF3C2C4","fFFDDE4",0.35)
	_blossom(b,Vector3(-0.43,0.535,0.37),Vector3(-0.35,0.25,0.9),0.095,"fF6B9B5","mE6AE52")
	b.soft(Vector3(-0.478,0.516,0.386),Vector3(0.062,0.028,0.028),"f397564",Basis(Vector3(0.0,0.0,1.0),-0.45))

static func _cart8(b)->void:
	var br:=Basis(Vector3(0.0,0.0,1.0),0.12)*Basis(Vector3(1.0,0.0,0.0),-0.08)
	b.soft(Vector3(0.08,0.675,-0.01),Vector3(1.14,0.19,1.02),"fBE5063",br)
	b.soft(Vector3(0.08,0.675,-0.01)+br*Vector3(0.0,-0.1,0.0),Vector3(1.08,0.045,0.98),"fA63E50",br)
	b.cyl(Vector3(0.08,0.675,-0.01)+br*Vector3(0.0,0.135,0.0),Vector3(0.10,0.08,0.10),"fA63E50",br)
	var pad_n:=(br*Vector3(0.0,1.0,0.0)).normalized()
	var pad_p:=Vector3(0.08,0.675,-0.01)+br*Vector3(-0.22,0.095,0.16)
	var pb:=_fb(pad_n)
	b.cyl(pad_p,Vector3(0.26,0.028,0.26),"fF7ECE0",_yb(pad_n))
	var top:=pad_p+pad_n*0.014
	var bc:=top+pb*Vector3(-0.035,0.036,0.02)
	b.ball(bc,Vector3(0.13,0.15,0.115),"gD93845",pb*Basis(Vector3(0.0,0.0,1.0),-0.12))
	b.cone(top+pb*Vector3(-0.03,-0.028,0.02),Vector3(0.075,0.055,0.065),"gD93845",pb*Basis(Vector3(0.0,0.0,1.0),PI-0.12))
	for sp in [[-0.028,0.032],[0.02,0.028],[-0.034,-0.01],[0.022,-0.014],[0.0,0.06]]:
		b.ball(bc+pb*Vector3(float(sp[0]),float(sp[1]),0.054),Vector3(0.016,0.022,0.012),"pF7DA8A",pb)
	for k in 4:
		var ang:=TAU*float(k)/4.0+0.4
		var ld:=(pb*Vector3(cos(ang)*0.85,0.42+maxf(0.0,sin(ang))*0.3,sin(ang)*0.35+0.25)).normalized()
		b.cone(bc+pb*Vector3(0.0,0.074,0.012)+ld*0.016,Vector3(0.028,0.048,0.018),"f4E7D3E",_yb(ld))
	b.rod(bc+pb*Vector3(0.0,0.07,0.0),bc+pb*Vector3(0.012,0.125,0.0),0.007,"f3F6B34")
	b.ball(top+pb*Vector3(0.082,-0.006,0.03),Vector3(0.096,0.086,0.08),"fFFF7E8",pb)
	b.ball(top+pb*Vector3(0.082,0.0,0.068),Vector3(0.03,0.026,0.018),"gE15D6A",pb)

static func _cart9(b)->void:
	var z0:=-0.09
	for i in 7:
		var phi:=-1.14+2.28*float(i)/6.0
		var p:=_fur_z(phi,z0)
		var nf:=_fur_n(clampf(p.y,-0.4,0.68),phi)
		var nxy:=Vector3(nf.x,nf.y,0.0).normalized()
		var zz:=Vector3(0.0,0.0,1.0)
		var xx:=nxy.cross(zz).normalized()
		var rot:=Basis(xx,nxy,zz)
		b.soft(p+nxy*0.016,Vector3(0.25,0.10,0.15),"fBA302C",rot)
		if i>=2 and i<=4:
			b.ball(p+nxy*0.072+Vector3(0.0,0.0,0.03),Vector3(0.032,0.032,0.024),"fFFF3D2")
			b.ball(p+nxy*0.072+Vector3(0.0,0.0,-0.03),Vector3(0.032,0.032,0.024),"fFFF3D2")
	_bow(b,Vector3(-0.32,0.755,-0.03),Vector3(-0.1,0.15,0.98),0.34,"fE13B45","fFFF3D2",0.18)
	var ca:=Vector3(0.49,0.725,-0.05)
	b.rod(Vector3(0.43,0.56,-0.06),Vector3(0.505,0.81,-0.05),0.014,"wC99A5E")
	b.ball(ca,Vector3(0.17,0.16,0.17),"gEE3B2E")
	b.cyl(Vector3(0.505,0.805,-0.05),Vector3(0.06,0.026,0.06),"gF5C84A")
	b.soft(Vector3(0.555,0.825,-0.05),Vector3(0.095,0.026,0.05),"f5B9C3E",Basis(Vector3(0.0,0.0,1.0),0.4))
	b.ball(ca+Vector3(-0.04,0.03,0.076),Vector3(0.036,0.046,0.022),"gFFF7E8")

static func _cart10(b)->void:
	b.soft(Vector3(0.0,0.34,0.0),Vector3(1.44,0.19,1.21),"f6E4058")
	b.soft(Vector3(0.0,0.375,0.60),Vector3(0.72,0.028,0.03),"fD9963B")
	b.rod(Vector3(0.66,0.35,0.40),Vector3(0.71,0.43,0.42),0.012,"w6E4428")
	b.ball(Vector3(0.70,0.355,0.40),Vector3(0.15,0.14,0.13),"f84566B")
	b.soft(Vector3(0.76,0.41,0.41),Vector3(0.10,0.068,0.08),"f6E4058",Basis(Vector3(0.0,0.0,1.0),0.5))
	b.soft(Vector3(0.75,0.30,0.43),Vector3(0.10,0.066,0.08),"f6E4058",Basis(Vector3(0.0,0.0,1.0),-0.45))
	b.ball(Vector3(0.665,0.455,0.445),Vector3(0.135,0.13,0.135),"gE5A32A")
	b.ball(Vector3(0.665,0.522,0.445),Vector3(0.026,0.018,0.026),"w6E4428")
	b.soft(Vector3(0.73,0.52,0.44),Vector3(0.11,0.026,0.055),"f5B9C3E",Basis(Vector3(0.0,0.0,1.0),0.42))
	b.soft(Vector3(0.615,0.525,0.46),Vector3(0.10,0.024,0.05),"f6FA34A",Basis(Vector3(0.0,0.0,1.0),-0.35))
	var gl:=_fb(_fur_n(0.48,0.0))
	for s in [-1.0,1.0]:
		var cc:=_fur(0.48,s*0.38)+_fur_n(0.48,s*0.38)*0.02
		b.soft(cc+gl*Vector3(0.0,0.082,0.0),Vector3(0.195,0.018,0.024),"mD9AE5E",gl)
		b.soft(cc+gl*Vector3(0.0,-0.082,0.0),Vector3(0.195,0.018,0.024),"mD9AE5E",gl)
		b.soft(cc+gl*Vector3(-0.092,0.0,0.0),Vector3(0.018,0.172,0.024),"mD9AE5E",gl)
		b.soft(cc+gl*Vector3(0.092,0.0,0.0),Vector3(0.018,0.172,0.024),"mD9AE5E",gl)
		var outer:float=s*0.092
		var s0:Vector3=cc+gl*Vector3(outer,0.06,0.0)
		var s1:=_fur(0.43,s*1.28)+_fur_n(0.43,s*1.28)*0.01
		b.rod(s0,s1,0.009,"mD9AE5E")
	var bl:=_fur(0.48,-0.38)+_fur_n(0.48,-0.38)*0.02
	var brc:=_fur(0.48,0.38)+_fur_n(0.48,0.38)*0.02
	b.rod(bl+gl*Vector3(0.092,0.0,0.0),brc+gl*Vector3(-0.092,0.0,0.0),0.009,"mD9AE5E")
	_studs(b,0.22,1.22,0.022,"mE6AE52","gD8892E")

static func shop(b,zone:int)->void:
	match zone:
		6:
			_s06(b)
		7:
			_s07(b)
		8:
			_s08(b)
		9:
			_s09(b)
		10:
			_s10(b)
		11:
			_s11(b)
		12:
			_s12(b)
		13:
			_s13(b)
		14:
			_s14(b)
		15:
			_s15(b)
		16:
			_s16(b)
		17:
			_s17(b)
		18:
			_s18(b)
		20:
			_s20(b)
		21:
			_s21(b)
		22:
			_s22(b)
		23:
			_s23(b)
		24:
			_s24(b)
		25:
			_s25(b)
		26:
			_s26(b)
		27:
			_s27(b)
		28:
			_s28(b)

static func _s06(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.26,0.35,0.60),n,0.145,"mD8A656",0.06,0.04)
	b.cone(f+Vector3(0.0,-0.03,0.024),Vector3(0.10,0.09,0.05),"wC9A06A",Basis(Vector3(0.0,0.0,1.0),PI))
	b.soft(f+Vector3(0.0,0.006,0.032),Vector3(0.095,0.024,0.04),"fF3E8D2")
	b.rod(f+Vector3(-0.02,0.0,0.028),f+Vector3(-0.032,0.042,0.038),0.005,"f3D6B52")
	b.rod(f+Vector3(0.02,0.0,0.028),f+Vector3(0.034,0.038,0.038),0.005,"f3D6B52")
	var fp:=[[-0.034,0.044,"fFF5E4E"],[0.036,0.04,"fF0A0B8"],[0.0,0.074,"fF6C655"]]
	for p in fp:
		b.ball(f+Vector3(float(p[0]),float(p[1]),0.042),Vector3(0.056,0.052,0.036),str(p[2]))
		b.ball(f+Vector3(float(p[0]),float(p[1]),0.062),Vector3(0.022,0.022,0.016),"mE6AE52")
	b.soft(f+Vector3(-0.055,0.022,0.034),Vector3(0.045,0.022,0.02),"f3D6B52",Basis(Vector3(0.0,0.0,1.0),0.5))
	b.soft(f+Vector3(0.055,0.02,0.034),Vector3(0.045,0.022,0.02),"f3D6B52",Basis(Vector3(0.0,0.0,1.0),-0.5))
	_studs(b,0.23,1.12,0.02,"mE6AE52","fF5E4E")

static func _s07(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.28,0.30,0.63),n,0.14,"mD6B26A",0.028,0.008)
	_disc(b,f,n,0.116,0.018,"g1E5B52",0.004)
	b.soft(f+Vector3(-0.018,0.006,0.018),Vector3(0.056,0.03,0.02),"f6FA34A",Basis(Vector3(0.0,0.0,1.0),0.5))
	b.soft(f+Vector3(0.022,0.018,0.018),Vector3(0.05,0.028,0.02),"f88C46A",Basis(Vector3(0.0,0.0,1.0),-0.45))
	b.rod(f+Vector3(-0.032,-0.022,0.024),f+Vector3(0.032,0.03,0.024),0.0045,"mE7C678")
	b.ball(f+Vector3(0.036,0.034,0.02),Vector3(0.024,0.024,0.018),"fB5D495")
	b.ball(f+Vector3(-0.028,0.024,0.018),Vector3(0.018,0.018,0.014),"mE7C678")
	var sr:=Vector3(0.78,0.30,0.20)
	var nsr:=Vector3(1.0,0.0,0.0)
	b.box(sr+nsr*0.008,Vector3(0.02,0.034,0.21),"mD6B26A")
	b.soft(sr+Vector3(0.022,0.022,0.045),Vector3(0.026,0.05,0.028),"f6FA34A",Basis(Vector3(0.0,0.0,1.0),-0.35))
	b.soft(sr+Vector3(0.022,-0.016,0.085),Vector3(0.026,0.048,0.026),"f88C46A",Basis(Vector3(0.0,0.0,1.0),0.35))
	b.ball(sr+Vector3(0.024,0.004,-0.06),Vector3(0.028,0.028,0.028),"mE7C678")
	_studs(b,0.24,1.12,0.018,"mD6B26A","f6FA34A")

static func _s08(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.25,0.35,0.60),n,0.145,"mE6AE52",0.06,0.04)
	b.soft(f+Vector3(0.0,-0.032,0.012),Vector3(0.165,0.06,0.026),"f6E9E4E",Basis(Vector3(0.0,0.0,1.0),0.08))
	b.rod(f+Vector3(-0.07,-0.038,0.026),f+Vector3(0.07,-0.024,0.026),0.004,"fB7C36A")
	b.ball(f+Vector3(0.0,-0.002,0.03),Vector3(0.11,0.076,0.06),"fF5B8C8")
	_blossom(b,f+Vector3(0.0,0.02,0.054),n,0.058,"fFFDDE4","fC95B74")
	_studs(b,0.22,1.12,0.021,"mE6AE52","fFF7EE")

static func _s09(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.19,0.485,0.63),n,0.14,"mD8A656",0.03,0.008)
	_disc(b,f,n,0.105,0.024,"wB9834E",0.004)
	for hp in [[-0.018,0.016],[0.018,0.016],[-0.018,-0.016],[0.018,-0.016]]:
		b.box(f+Vector3(float(hp[0]),float(hp[1]),0.022),Vector3(0.013,0.013,0.012),"w5A3A22")
	b.rod(f+Vector3(-0.032,0.024,0.028),f+Vector3(0.032,-0.024,0.028),0.0045,"fF3E8D2")
	b.rod(f+Vector3(-0.03,-0.026,0.029),f+Vector3(0.03,0.026,0.029),0.0045,"fF3E8D2")
	b.rod(f+Vector3(0.03,-0.04,0.014),f+Vector3(0.068,0.05,0.014),0.005,"mD7DDE2")
	b.ball(f+Vector3(0.032,-0.038,0.015),Vector3(0.016,0.016,0.016),"mD7DDE2")
	var f2:=_mount(b,Vector3(0.24,0.485,0.63),n,0.11,"mD8A656",0.03,0.008)
	b.cyl(f2+Vector3(0.0,-0.026,0.018),Vector3(0.064,0.014,0.04),"wC9A06A",_yb(n))
	b.cyl(f2+Vector3(0.0,0.026,0.018),Vector3(0.064,0.014,0.04),"wC9A06A",_yb(n))
	b.cyl(f2+Vector3(0.0,0.0,0.018),Vector3(0.048,0.044,0.04),"pB93B2E",_yb(n))
	b.rod(f2+Vector3(0.018,0.0,0.036),f2+Vector3(0.045,-0.032,0.04),0.004,"pB93B2E")

static func _s10(b)->void:
	var th:=-0.40
	var n:=Vector3(sin(th),0.0,cos(th))
	var s:=Vector3(0.475*sin(th),0.72,-0.02+0.475*cos(th))
	var f:=_mount(b,s,n,0.16,"mD8A656",0.026,0.008)
	var bp:=_fb(n)
	b.rod(f+bp*Vector3(-0.035,-0.045,0.012),f+bp*Vector3(-0.012,0.045,0.012),0.004,"mC98A3E")
	b.rod(f+bp*Vector3(0.035,-0.045,0.012),f+bp*Vector3(0.012,0.045,0.012),0.004,"mC98A3E")
	for k in 3:
		b.ball(f+bp*Vector3(-0.034+0.008*float(k),0.008+0.018*float(k),0.02),Vector3(0.024,0.034,0.02),"gE3B252",bp*Basis(Vector3(0.0,0.0,1.0),0.3))
		b.ball(f+bp*Vector3(0.034-0.008*float(k),0.008+0.018*float(k),0.02),Vector3(0.024,0.034,0.02),"gE3B252",bp*Basis(Vector3(0.0,0.0,1.0),-0.3))
	b.ball(f+bp*Vector3(0.0,-0.024,0.026),Vector3(0.075,0.052,0.034),"gC9883E",bp)
	b.box(f+bp*Vector3(-0.014,-0.022,0.044),Vector3(0.008,0.028,0.012),"pF2E2CE",bp*Basis(Vector3(0.0,0.0,1.0),-0.4))
	b.box(f+bp*Vector3(0.012,-0.022,0.044),Vector3(0.008,0.028,0.012),"pF2E2CE",bp*Basis(Vector3(0.0,0.0,1.0),-0.4))
	var th2:=0.85
	var n2:=Vector3(sin(th2),0.0,cos(th2))
	var s2:=Vector3(0.475*sin(th2),0.72,-0.02+0.475*cos(th2))
	var f2:=_mount(b,s2,n2,0.105,"mD8A656",0.026,0.008)
	var bp2:=_fb(n2)
	b.ball(f2+bp2*Vector3(0.0,0.0,0.018),Vector3(0.038,0.095,0.032),"gC9883E",bp2*Basis(Vector3(0.0,0.0,1.0),0.35))
	for k in 3:
		b.box(f2+bp2*Vector3(-0.008+0.01*float(k),-0.02+0.02*float(k),0.034),Vector3(0.02,0.007,0.01),"pF5E4C4",bp2*Basis(Vector3(0.0,0.0,1.0),0.8))

static func _s11(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.20,0.485,0.63),n,0.145,"mD9B57C",0.03,0.008)
	_disc(b,f,n,0.13,0.016,"gF4EAD8",0.004)
	b.cyl(f+Vector3(-0.008,0.034,0.018),Vector3(0.078,0.062,0.05),"gF6EFE2",_yb(n))
	b.cyl(f+Vector3(-0.008,0.058,0.018),Vector3(0.064,0.008,0.04),"g3B241A",_yb(n))
	b.rod(f+Vector3(0.03,0.048,0.02),f+Vector3(0.05,0.042,0.02),0.007,"gF6EFE2")
	b.rod(f+Vector3(0.05,0.042,0.02),f+Vector3(0.05,0.022,0.02),0.007,"gF6EFE2")
	b.rod(f+Vector3(0.05,0.022,0.02),f+Vector3(0.03,0.016,0.02),0.007,"gF6EFE2")
	b.ball(f+Vector3(-0.008,0.064,0.03),Vector3(0.026,0.012,0.022),"pD9B57C")
	b.rod(f+Vector3(-0.024,0.068,0.012),f+Vector3(-0.03,0.096,0.014),0.0045,"fEFE6CE")
	b.rod(f+Vector3(0.008,0.07,0.012),f+Vector3(0.014,0.1,0.014),0.0045,"fEFE6CE")
	var s2:=Vector3(0.49,0.49,0.40)
	var n2:=Vector3(1.0,0.0,0.0)
	var f2:=_mount(b,s2,n2,0.11,"mD9B57C",0.03,0.008)
	b.ball(f2+Vector3(0.018,0.016,0.012),Vector3(0.034,0.056,0.042),"g4A2C1E",Basis(Vector3(1.0,0.0,0.0),0.0)*Basis(Vector3(1.0,0.0,0.0),0.35))
	b.ball(f2+Vector3(0.018,-0.018,0.012),Vector3(0.034,0.056,0.042),"g5A3426")
	b.rod(f2+Vector3(0.034,-0.01,0.012),f2+Vector3(0.034,0.03,0.012),0.0035,"pC9A06A")
	b.rod(f2+Vector3(0.034,-0.036,0.012),f2+Vector3(0.034,0.0,0.012),0.0035,"pC9A06A")

static func _s12(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.26,0.30,0.63),n,0.145,"mC6D2DC",0.028,0.008)
	b.ball(f+Vector3(0.01,0.012,0.016),Vector3(0.15,0.066,0.038),"mB8C8D6",Basis(Vector3(0.0,0.0,1.0),0.12))
	b.soft(f+Vector3(-0.072,0.03,0.014),Vector3(0.052,0.042,0.028),"mA8BCCB",Basis(Vector3(0.0,0.0,1.0),0.5))
	b.soft(f+Vector3(-0.072,-0.012,0.014),Vector3(0.052,0.042,0.028),"mA8BCCB",Basis(Vector3(0.0,0.0,1.0),-0.3))
	b.soft(f+Vector3(0.0,0.04,0.014),Vector3(0.05,0.022,0.022),"mA8BCCB",Basis(Vector3(0.0,0.0,1.0),0.25))
	b.ball(f+Vector3(0.06,0.016,0.032),Vector3(0.018,0.018,0.016),"g1E2838")
	for k in 3:
		b.ball(f+Vector3(-0.05+0.05*float(k),-0.036,0.011),Vector3(0.048,0.03,0.028),"gD9EEF2")
	var sr:=Vector3(0.78,0.30,0.20)
	var nsr:=Vector3(1.0,0.0,0.0)
	var f2:=_mount(b,sr,nsr,0.115,"mC6D2DC",0.024,0.008)
	b.ball(f2+nsr*0.012+Vector3(0.0,0.014,0.0),Vector3(0.026,0.05,0.075),"gF4EFE2")
	b.ball(f2+nsr*0.012+Vector3(0.0,-0.012,0.028),Vector3(0.026,0.045,0.05),"gEFE6D4",Basis(Vector3(1.0,0.0,0.0),0.5))
	b.ball(f2+nsr*0.012+Vector3(0.0,-0.012,-0.028),Vector3(0.026,0.045,0.05),"gEFE6D4",Basis(Vector3(1.0,0.0,0.0),-0.5))
	b.ball(f2+nsr*0.028+Vector3(0.0,-0.008,0.0),Vector3(0.028,0.028,0.028),"gFFFDF6")

static func _s13(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.18,0.485,0.63),n,0.145,"mC6D2DC",0.03,0.008)
	b.box(f+Vector3(0.052,0.028,0.010),Vector3(0.044,0.078,0.024),"mD5DDE2",Basis(Vector3(0.0,0.0,1.0),-0.5))
	b.rod(f+Vector3(0.062,0.004,0.012),f+Vector3(0.098,-0.042,0.012),0.01,"w4A2E22")
	b.ball(f+Vector3(0.076,-0.016,0.020),Vector3(0.014,0.014,0.012),"mE6AE52")
	b.ball(f+Vector3(-0.016,0.002,0.018),Vector3(0.124,0.088,0.04),"pF2E2CE")
	b.ball(f+Vector3(-0.016,0.002,0.032),Vector3(0.10,0.066,0.034),"gA82C2C")
	b.rod(f+Vector3(-0.045,0.016,0.046),f+Vector3(-0.008,-0.004,0.046),0.004,"p4A2020")
	b.rod(f+Vector3(-0.03,0.03,0.046),f+Vector3(0.008,0.01,0.046),0.004,"p4A2020")
	var s2:=Vector3(0.49,0.49,0.40)
	var n2:=Vector3(1.0,0.0,0.0)
	var f2:=_mount(b,s2,n2,0.095,"mE6AE52",0.026,0.008)
	b.rod(f2+Vector3(0.004,-0.038,0.0),f2+Vector3(0.004,0.046,0.0),0.005,"mE6AE52")
	b.box(f2+Vector3(0.008,0.022,0.024),Vector3(0.012,0.04,0.052),"pB5362B")
	b.box(f2+Vector3(0.008,-0.01,0.022),Vector3(0.012,0.024,0.044),"pF2EEE6")
	b.ball(f2+Vector3(0.004,0.048,0.0),Vector3(0.02,0.02,0.02),"mE6AE52")

static func _s14(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.25,0.30,0.63),n,0.15,"mD8C8A0",0.028,0.008)
	b.soft(f+Vector3(0.0,-0.036,0.018),Vector3(0.15,0.032,0.048),"wC9A06A")
	b.soft(f+Vector3(0.0,0.008,0.026),Vector3(0.10,0.075,0.055),"pFBF7EC")
	for s in [-1.0,1.0]:
		b.box(f+Vector3(s*0.066,0.0,0.02),Vector3(0.016,0.076,0.02),"wB58B5C")
	b.ball(f+Vector3(0.0,0.048,0.03),Vector3(0.022,0.012,0.018),"gC47A2E")
	b.rod(f+Vector3(0.0,0.042,0.028),f+Vector3(0.0,0.068,0.03),0.0045,"f6FA34A")
	b.soft(f+Vector3(-0.02,0.062,0.03),Vector3(0.044,0.024,0.02),"f6FA34A",Basis(Vector3(0.0,0.0,1.0),0.45))
	b.soft(f+Vector3(0.02,0.064,0.03),Vector3(0.044,0.024,0.02),"f66B03E",Basis(Vector3(0.0,0.0,1.0),-0.45))
	var sr:=Vector3(0.78,0.30,0.20)
	var nsr:=Vector3(1.0,0.0,0.0)
	var f2:=_mount(b,sr,nsr,0.105,"wC9A06A",0.024,0.008)
	b.soft(f2+nsr*0.018,Vector3(0.034,0.064,0.068),"pFBF7EC")
	b.soft(f2+nsr*0.03+Vector3(0.0,0.04,0.012),Vector3(0.022,0.04,0.024),"f6FA34A",Basis(Vector3(1.0,0.0,0.0),-0.35))

static func _s15(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.26,0.35,0.60),n,0.15,"mD8A656",0.06,0.04)
	b.soft(f+Vector3(-0.028,-0.036,0.018),Vector3(0.036,0.06,0.036),"pF0E2C8")
	b.ball(f+Vector3(-0.028,-0.004,0.024),Vector3(0.112,0.076,0.06),"g6E4228")
	b.box(f+Vector3(-0.028,0.002,0.052),Vector3(0.01,0.056,0.012),"pF0E2C8",Basis(Vector3(0.0,0.0,1.0),0.5))
	b.box(f+Vector3(-0.028,0.002,0.053),Vector3(0.01,0.056,0.012),"pF0E2C8",Basis(Vector3(0.0,0.0,1.0),-0.5))
	b.ball(f+Vector3(0.048,-0.028,0.022),Vector3(0.052,0.068,0.044),"g9E2B24")
	b.ball(f+Vector3(0.048,0.008,0.024),Vector3(0.016,0.012,0.012),"w4F3524")
	b.rod(f+Vector3(-0.06,-0.042,0.042),f+Vector3(0.06,-0.042,0.036),0.004,"pD8C8A8")
	b.ball(f+Vector3(0.0,-0.042,0.046),Vector3(0.018,0.018,0.014),"pD8C8A8")
	var f2:=_mount(b,Vector3(0.30,0.35,0.60),n,0.115,"mD8A656",0.06,0.04)
	b.ball(f2+Vector3(0.0,0.0,0.022),Vector3(0.07,0.09,0.05),"w7A4E2E")
	for k in 4:
		var ang:=TAU*float(k)/4.0+0.78
		b.ball(f2+Vector3(cos(ang)*0.024,sin(ang)*0.03,0.044),Vector3(0.028,0.026,0.02),"w5E3B22")

static func _s16(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.25,0.35,0.60),n,0.145,"mE6CF8B",0.06,0.04)
	var bp:=_fb(n)
	var ptop:=f+bp*Vector3(-0.016,0.032,0.022)
	var dir:=(bp*Vector3(0.38,-0.92,0.0)).normalized()
	b.cone(ptop+dir*0.05,Vector3(0.056,0.12,0.046),"gE87A2C",_yb(dir))
	b.rod(ptop+dir*0.035+bp*Vector3(-0.012,0.0,0.022),ptop+dir*0.035+bp*Vector3(0.012,0.0,0.022),0.0035,"gF7B552")
	b.rod(ptop+dir*0.068+bp*Vector3(-0.008,0.0,0.016),ptop+dir*0.068+bp*Vector3(0.008,0.0,0.016),0.0035,"gF7B552")
	for ld in [Vector3(-0.45,0.9,0.0),Vector3(0.0,1.0,0.0),Vector3(0.5,0.85,0.0)]:
		var d3:Vector3=(bp*ld).normalized()
		b.cone(ptop+d3*0.03,Vector3(0.032,0.075,0.024),"f4F8A46",_yb(d3))
	b.soft(ptop+bp*Vector3(-0.04,0.03,0.016),Vector3(0.045,0.024,0.02),"f66B03E",Basis(Vector3(0.0,0.0,1.0),0.6))
	var f2:=_mount(b,Vector3(0.32,0.35,0.60),n,0.115,"mE6CF8B",0.06,0.04)
	b.ball(f2+Vector3(0.0,0.0,0.024),Vector3(0.086,0.08,0.06),"gD93B2B")
	b.box(f2+Vector3(0.0,0.022,0.052),Vector3(0.078,0.016,0.014),"f4F8A46",Basis(Vector3(0.0,0.0,1.0),0.3))
	b.box(f2+Vector3(0.0,0.022,0.052),Vector3(0.016,0.068,0.014),"f4F8A46",Basis(Vector3(0.0,0.0,1.0),-0.25))
	b.rod(f2+Vector3(0.0,0.03,0.052),f2+Vector3(0.006,0.05,0.048),0.005,"f3D6B52")
	b.ball(f2+Vector3(-0.018,0.008,0.054),Vector3(0.022,0.016,0.012),"gF57A6E")

static func _s17(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.20,0.485,0.63),n,0.15,"mF6D48B",0.03,0.008)
	_disc(b,f,n,0.118,0.022,"gE8832A",0.004)
	_disc(b,f+n*0.018,n,0.098,0.012,"pFDEBA8",0.004)
	for k in 4:
		var a:=0.4+1.57*float(k)
		b.ball(f+Vector3(cos(a)*0.024,sin(a)*0.024,0.028),Vector3(0.034,0.046,0.016),"gF39E3E",Basis(Vector3(0.0,0.0,1.0),a))
	_leaf(b,f+Vector3(0.04,0.042,0.012),Vector3(0.7,0.7,0.0),n,0.08,0.04,"f5B9C3E")
	b.ball(f+Vector3(0.042,0.048,0.03),Vector3(0.024,0.024,0.016),"fFFF7E8")
	var f2:=_mount(b,Vector3(0.24,0.485,0.63),n,0.105,"mF6D48B",0.03,0.008)
	b.ball(f2+Vector3(0.0,0.0,0.018),Vector3(0.072,0.066,0.045),"gC8322B")
	b.rod(f2+Vector3(0.0,0.026,0.018),f2+Vector3(0.008,0.048,0.018),0.005,"w6E4428")
	b.soft(f2+Vector3(0.024,0.038,0.018),Vector3(0.042,0.02,0.018),"f5B9C3E",Basis(Vector3(0.0,0.0,1.0),0.35))

static func _s18(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var gold:="mD8A656"
	var f:=_mount(b,Vector3(-0.28,0.302,0.63),n,0.145,gold,0.03,0.008)
	for k in 10:
		var a:=TAU*float(k)/10.0
		b.ball(f+Vector3(cos(a)*0.062,sin(a)*0.062,0.004),Vector3(0.021,0.021,0.02),"mE7C678")
	b.soft(f+Vector3(-0.048,0.03,0.004),Vector3(0.062,0.026,0.018),"f5E6B3E",Basis(Vector3(0.0,0.0,1.0),0.55))
	b.soft(f+Vector3(-0.022,0.044,0.004),Vector3(0.052,0.022,0.016),"mB98A42",Basis(Vector3(0.0,0.0,1.0),0.95))
	b.ball(f+Vector3(0.0,-0.004,0.018),Vector3(0.082,0.07,0.046),"g834222",Basis(Vector3(0.0,0.0,1.0),-0.12))
	b.cone(f+Vector3(-0.003,0.03,0.014),Vector3(0.044,0.034,0.036),"g6E341D",Basis(Vector3(0.0,0.0,1.0),-0.12))
	b.soft(f+Vector3(0.002,-0.026,0.032),Vector3(0.05,0.022,0.024),"fE4C696",Basis(Vector3(0.0,0.0,1.0),-0.08))
	b.ball(f+Vector3(-0.022,0.012,0.04),Vector3(0.016,0.02,0.012),"gF4D8A6")
	b.ball(f+Vector3(-0.012,0.022,0.038),Vector3(0.01,0.012,0.01),"gFFF0C8")
	var f2:=_mount(b,Vector3(0.78,0.30,0.18),Vector3(1.0,0.0,0.0),0.078,gold,0.024,0.008)
	b.ball(f2+Vector3(0.014,-0.002,0.0),Vector3(0.03,0.04,0.04),"g834222")
	b.soft(f2+Vector3(0.026,-0.012,0.0),Vector3(0.016,0.014,0.026),"fE4C696")

static func _s20(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.26,0.35,0.60),n,0.13,"mE6AE52",0.06,0.04)
	b.ball(f+Vector3(0.0,0.0,0.022),Vector3(0.086,0.068,0.05),"gE94E7A")
	b.box(f+Vector3(-0.016,0.0,0.048),Vector3(0.014,0.062,0.012),"gFFF3D8",Basis(Vector3(0.0,0.0,1.0),0.3))
	b.box(f+Vector3(0.016,0.0,0.048),Vector3(0.014,0.062,0.012),"gFFF3D8",Basis(Vector3(0.0,0.0,1.0),0.3))
	for s in [-1.0,1.0]:
		var d:=(Vector3(s,0.0,0.0))
		b.cone(f+Vector3(s*0.062,0.0,0.018),Vector3(0.075,0.055,0.03),"gFBF2D8",_yb(d))
	b.ball(f+Vector3(0.0,0.026,0.048),Vector3(0.018,0.018,0.014),"mE6AE52")
	var f2:=_mount(b,Vector3(0.32,0.35,0.60),n,0.105,"mE6AE52",0.06,0.04)
	b.soft(f2+Vector3(0.0,0.0,0.013),Vector3(0.045,0.13,0.028),"fFFF3D2")
	var ca:=f2+Vector3(-0.012,-0.052,0.026)
	var cb:=f2+Vector3(-0.012,0.044,0.026)
	b.rod(ca,ca.lerp(cb,0.34),0.012,"gD63A48")
	b.rod(ca.lerp(cb,0.34),ca.lerp(cb,0.68),0.012,"gFFF8EE")
	b.rod(ca.lerp(cb,0.68),cb,0.012,"gD63A48")
	var c0:=Vector3(0.016,0.044,0.026)
	var p1:=f2+c0+Vector3(-0.026*cos(1.047),0.026*sin(1.047),0.0)
	var p2:=f2+c0+Vector3(0.0,0.026,0.0)
	var p3:=f2+c0+Vector3(0.026*cos(1.047),0.026*sin(1.047),0.0)
	var endp:=f2+c0+Vector3(0.026,-0.008,0.0)
	b.rod(cb,p1,0.012,"gFFF8EE")
	b.rod(p1,p2,0.012,"gD63A48")
	b.rod(p2,p3,0.012,"gFFF8EE")
	b.rod(p3,endp,0.012,"gD63A48")

static func _s21(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.26,0.30,0.63),n,0.145,"mD8C79C",0.028,0.008)
	var bp:=_fb(n,Vector3(0.0,1.0,0.0),-0.22)
	b.cyl(f+bp*Vector3(0.0,-0.024,0.016),Vector3(0.034,0.05,0.034),"wC9A86A",bp)
	b.box(f+bp*Vector3(0.0,0.0,0.016),Vector3(0.042,0.014,0.034),"mC9A86A",bp)
	for k in 5:
		var off:=-0.036+0.018*float(k)
		b.rod(f+bp*Vector3(0.0,0.004,0.02),f+bp*Vector3(off,0.052,0.022),0.0045,"fF0E6D2")
	b.soft(f+Vector3(0.046,-0.022,0.009),Vector3(0.05,0.028,0.022),"f4F8A46",Basis(Vector3(0.0,0.0,1.0),0.5))
	b.ball(f+Vector3(0.048,-0.02,0.02),Vector3(0.014,0.014,0.012),"mD8C79C")
	b.box(Vector3(0.78,0.30,0.20),Vector3(0.024,0.036,0.20),"w6E4A32")
	b.rod(Vector3(0.788,0.30,0.12),Vector3(0.788,0.308,0.28),0.007,"w6E4A32")
	for dz in [0.16,0.245]:
		b.ball(Vector3(0.798,0.312,dz),Vector3(0.026,0.048,0.048),"fFBF3E8")
		b.ball(Vector3(0.81,0.312,dz),Vector3(0.02,0.022,0.022),"mE6AE52")

static func _s22(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.25,0.35,0.60),n,0.145,"mD8B45A",0.06,0.04)
	b.box(f+Vector3(-0.048,0.018,0.024),Vector3(0.12,0.014,0.085),"fF6F5EC",Basis(Vector3(1.0,0.0,0.0),-0.45)*Basis(Vector3(0.0,0.0,1.0),0.28))
	b.box(f+Vector3(0.048,0.018,0.024),Vector3(0.12,0.014,0.085),"fF1EFE6",Basis(Vector3(1.0,0.0,0.0),-0.45)*Basis(Vector3(0.0,0.0,1.0),-0.28))
	b.box(f+Vector3(0.0,-0.004,0.02),Vector3(0.055,0.045,0.05),"fF7F8F0",Basis(Vector3(0.0,0.0,1.0),0.785))
	b.rod(f+Vector3(-0.012,0.006,0.024),f+Vector3(-0.052,0.068,0.034),0.008,"fF6F5EC")
	b.box(f+Vector3(-0.058,0.072,0.034),Vector3(0.03,0.022,0.024),"fF6F5EC",Basis(Vector3(0.0,0.0,1.0),0.4))
	b.rod(f+Vector3(0.014,0.004,0.022),f+Vector3(0.078,0.054,0.02),0.009,"fF1EFE6")
	b.ball(f+Vector3(-0.03,0.036,0.052),Vector3(0.016,0.016,0.012),"pC4512D")
	var f2:=_mount(b,Vector3(0.33,0.35,0.60),n,0.105,"mD8B45A",0.06,0.04)
	var bp2:=Basis(Vector3(0.0,0.0,1.0),-0.32)
	b.soft(f2+bp2*Vector3(0.0,-0.005,0.012),Vector3(0.032,0.13,0.028),"pF1D79B",bp2)
	b.cone(f2+bp2*Vector3(0.0,0.074,0.012),Vector3(0.03,0.036,0.028),"wD8B078",bp2)
	b.ball(f2+bp2*Vector3(0.0,0.092,0.012),Vector3(0.014,0.016,0.014),"p3B3A44",bp2)
	b.box(f2+bp2*Vector3(0.0,-0.062,0.012),Vector3(0.033,0.014,0.028),"mD5DDE2",bp2)
	b.soft(f2+bp2*Vector3(0.0,-0.078,0.012),Vector3(0.032,0.026,0.028),"pE89AA0",bp2)

static func _s23(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.25,0.35,0.60),n,0.145,"mE4C88B",0.06,0.04)
	b.cyl(f+Vector3(0.0,-0.026,0.024),Vector3(0.08,0.055,0.05),"wC4783E",_yb(n))
	b.soft(f+Vector3(0.0,0.002,0.024),Vector3(0.098,0.022,0.056),"pB86834")
	for k in 5:
		var a:=TAU*float(k)/5.0+0.2
		b.ball(f+Vector3(cos(a)*0.028,0.034+sin(a)*0.016,0.026+sin(a)*0.004),Vector3(0.044,0.036,0.032),"g7BB8A6")
	b.ball(f+Vector3(0.0,0.044,0.03),Vector3(0.036,0.034,0.032),"gB5E0CC")
	var f2:=_mount(b,Vector3(0.32,0.35,0.60),n,0.095,"mE4C88B",0.06,0.04)
	_blossom(b,f2,n,0.072,"g4BA89C","mE6AE52")

static func _s24(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.20,0.485,0.63),n,0.135,"mD5DDE2",0.03,0.008)
	_disc(b,f,n,0.11,0.018,"gF7FBF2",0.004)
	b.soft(f+Vector3(0.0,0.028,0.017),Vector3(0.086,0.018,0.012),"p14705C")
	b.soft(f+Vector3(0.0,0.004,0.017),Vector3(0.086,0.014,0.012),"pE88A2E")
	b.soft(f+Vector3(-0.022,-0.022,0.017),Vector3(0.026,0.024,0.012),"p14705C")
	b.soft(f+Vector3(0.022,-0.022,0.017),Vector3(0.026,0.024,0.012),"p14705C")
	var f2:=_mount(b,Vector3(0.24,0.485,0.63),n,0.115,"mD5DDE2",0.03,0.008)
	for rp in [Vector3(-0.022,-0.016,0.018),Vector3(0.022,-0.016,0.018),Vector3(0.0,0.022,0.018)]:
		b.ball(f2+rp,Vector3(0.06,0.056,0.042),"fFAF9EE")
	b.box(f2+Vector3(0.0,-0.026,0.038),Vector3(0.05,0.034,0.016),"f1F3220")
	b.ball(f2+Vector3(-0.012,0.02,0.038),Vector3(0.01,0.01,0.01),"p3B2A26")
	b.ball(f2+Vector3(0.012,0.012,0.038),Vector3(0.01,0.01,0.01),"p3B2A26")

static func _s25(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.19,0.485,0.63),n,0.13,"mC98A3E",0.03,0.008)
	_disc(b,f,n,0.088,0.024,"mD9A844",0.004)
	for k in 8:
		var a:=TAU*float(k)/8.0
		b.box(f+Vector3(cos(a)*0.046,sin(a)*0.046,0.012),Vector3(0.022,0.022,0.024),"mD9A844",Basis(Vector3(0.0,0.0,1.0),a))
	b.ball(f+Vector3(0.0,0.0,0.026),Vector3(0.034,0.034,0.016),"mE7C678")
	b.ball(f+Vector3(0.0,0.0,0.034),Vector3(0.016,0.016,0.012),"p3B2A26")
	var f2:=_mount(b,Vector3(0.24,0.485,0.63),n,0.105,"mC98A3E",0.03,0.008)
	b.box(f2+Vector3(0.0,-0.012,0.016),Vector3(0.052,0.048,0.036),"p3D78B8")
	b.box(f2+Vector3(0.004,0.024,0.016),Vector3(0.044,0.04,0.034),"pF2C14E",Basis(Vector3(0.0,0.0,1.0),0.14))
	b.cyl(f2+Vector3(0.006,0.048,0.016),Vector3(0.024,0.014,0.024),"pD93B32")

static func _s26(b)->void:
	var bb:=Basis(Vector3(1.0,0.0,0.0),0.12)
	var cb:=Vector3(0.08,0.62,0.02)
	var nb:=(bb*Vector3(0.0,0.0,1.0)).normalized()
	var s:=cb+bb*Vector3(-0.28,-0.005,0.51)
	var f:=_mount(b,s,nb,0.145,"mB7C2CC",0.05,0.025)
	b.soft(f+bb*Vector3(0.0,0.0,0.02),Vector3(0.135,0.082,0.042),"p33353D",bb)
	b.box(f+bb*Vector3(0.0,0.042,0.021),Vector3(0.14,0.024,0.044),"mC6CED6",bb)
	b.cyl(f+bb*Vector3(0.012,-0.004,0.048),Vector3(0.062,0.032,0.062),"m9AA4AE",_yb(nb))
	b.cyl(f+bb*Vector3(0.012,-0.004,0.066),Vector3(0.044,0.012,0.044),"g3E5A72",_yb(nb))
	b.ball(f+bb*Vector3(0.002,0.006,0.072),Vector3(0.014,0.014,0.01),"gDFF4FA")
	b.box(f+bb*Vector3(-0.044,0.044,0.046),Vector3(0.026,0.018,0.012),"mE3E8EC",bb)
	b.cyl(f+bb*Vector3(0.045,0.058,0.021),Vector3(0.018,0.014,0.018),"mE6AE52",_yb(bb*Vector3(0.0,1.0,0.0)))
	b.ball(f+bb*Vector3(-0.05,-0.022,0.042),Vector3(0.014,0.014,0.012),"gC43C32")
	var nt:=(bb*Vector3(0.0,1.0,0.0)).normalized()
	var st:=cb+bb*Vector3(-0.22,0.085,0.14)
	var ft:=_mount(b,st,nt,0.075,"mB7C2CC",0.024,0.012)
	var sp:=_fb(Vector3(0.1,0.4,0.9))
	b.soft(ft+Vector3(0.0,0.03,0.014),Vector3(0.026,0.12,0.024),"mDCE2E8",sp)
	b.soft(ft+Vector3(0.0,0.03,0.014),Vector3(0.095,0.026,0.024),"mDCE2E8",sp)
	b.ball(ft+Vector3(0.0,0.03,0.028),Vector3(0.03,0.03,0.024),"mE6AE52")
	b.ball(ft+Vector3(0.0,0.03,0.014)+sp*Vector3(0.0,0.048,0.008),Vector3(0.034,0.034,0.026),"mDCE2E8")

static func _s27(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.25,0.35,0.60),n,0.135,"mD8E2EA",0.06,0.04)
	var br:=Basis(Vector3(0.0,0.0,1.0),0.35)
	b.box(f+br*Vector3(-0.011,-0.012,0.012),Vector3(0.022,0.11,0.028),"wC9A06A",br)
	b.box(f+br*Vector3(0.013,-0.012,0.012),Vector3(0.022,0.11,0.028),"wB58B5C",br)
	b.cyl(f+br*Vector3(0.0,0.004,0.026),Vector3(0.028,0.016,0.028),"mC6CED6",_yb(n))
	b.ball(f+Vector3(0.042,0.028,0.022),Vector3(0.064,0.064,0.048),"gD8F2FC")
	b.ball(f+Vector3(0.082,0.06,0.022),Vector3(0.048,0.048,0.04),"gE6F7FD")
	b.ball(f+Vector3(0.102,0.088,0.022),Vector3(0.038,0.038,0.034),"gD8F2FC")
	b.ball(f+Vector3(0.03,0.042,0.042),Vector3(0.016,0.018,0.012),"gFFFFFF")
	b.ball(f+Vector3(0.074,0.07,0.04),Vector3(0.012,0.014,0.01),"gFFFFFF")
	var f2:=_mount(b,Vector3(0.31,0.35,0.60),n,0.12,"mD8E2EA",0.06,0.04)
	b.soft(f2+Vector3(0.0,0.0,0.017),Vector3(0.095,0.074,0.036),"f5E9F6F")
	b.box(f2+Vector3(0.0,-0.014,0.034),Vector3(0.095,0.012,0.012),"p3D6F86")
	b.box(f2+Vector3(0.0,-0.028,0.034),Vector3(0.095,0.012,0.012),"p3D6F86")
	b.soft(f2+Vector3(0.0,0.032,0.032),Vector3(0.09,0.012,0.016),"f4B8FA8")

static func _s28(b)->void:
	var n:=Vector3(0.0,0.0,1.0)
	var f:=_mount(b,Vector3(-0.18,0.485,0.63),n,0.145,"mE6AE52",0.03,0.008)
	b.cyl(f+Vector3(0.0,-0.005,0.024),Vector3(0.078,0.095,0.06),"gC99B6E",_yb(Vector3(0.0,1.0,0.0)))
	b.cyl(f+Vector3(0.0,-0.038,0.024),Vector3(0.08,0.032,0.06),"g3A2420",_yb(Vector3(0.0,1.0,0.0)))
	b.cyl(f+Vector3(0.0,0.046,0.024),Vector3(0.088,0.02,0.06),"pF7EED8",_yb(Vector3(0.0,1.0,0.0)))
	for pp in [Vector3(-0.022,-0.032,0.056),Vector3(0.0,-0.038,0.056),Vector3(0.022,-0.03,0.056),Vector3(-0.01,-0.022,0.056)]:
		b.ball(f+pp,Vector3(0.025,0.025,0.022),"g24181C")
	var s0:=f+Vector3(0.015,0.03,0.016)
	var sm:=f+Vector3(0.026,0.072,0.016)
	var s1:=f+Vector3(0.038,0.114,0.016)
	b.rod(s0,sm,0.009,"pD94A45")
	b.rod(sm,s1,0.009,"pF7EED8")
	b.box(f+Vector3(-0.026,0.012,0.055),Vector3(0.018,0.018,0.01),"pB37442")
	var f2:=_mount(b,Vector3(0.26,0.485,0.63),n,0.085,"mE6AE52",0.028,0.008)
	b.ball(f2+Vector3(0.0,0.0,0.016),Vector3(0.05,0.05,0.036),"g24181C")
	b.ball(f2+Vector3(-0.01,0.012,0.032),Vector3(0.014,0.014,0.01),"pB98A5E")
