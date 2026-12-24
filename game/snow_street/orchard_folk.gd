extends RefCounted
## 果园/林地新街坊：6 刺猬、7 绵羊、8 浣熊的头部附属立体外形与尾巴。
## head 的 b.frame 已等比乘 k 并移到头部原点：头椭球中心 (0,.07,0)，半径 (.83,.65,.78)，正面 +Z。
## 不建头脸底球、不画眼口鼻与脸谱（刺猬桃心脸、绵羊米咖脸、浣熊黑眼罩均由主会话绘制），不做衣帽手脚。
## 脸谱和毛流由共用着色器生成，轮廓、刺尖、耳根和尾巴随头和身体分别运动。

const HRX := 0.83
const HRY := 0.65
const HRZ := 0.78
const HCY := 0.07

static func head(b, species: int, style: int, coat: String, shade: String) -> void:
    var s = abs(style) % 5
    if species == 6:
        _hedgehog_head(b, s, coat, shade)
    elif species == 7:
        _sheep_head(b, s, coat, shade)
    elif species == 8:
        _raccoon_head(b, s, coat, shade)

static func tail(b, species: int, style: int, coat: String, shade: String) -> void:
    var s = abs(style) % 5
    if species == 6:
        _hedgehog_tail(b, s, coat, shade)
    elif species == 7:
        _sheep_tail(b, s, coat, shade)
    elif species == 8:
        _raccoon_tail(b, s, coat, shade)

# ---------- 基础几何辅助 ----------

static func _hnrm(p: Vector3) -> Vector3:
    return Vector3(p.x / (HRX * HRX), (p.y - HCY) / (HRY * HRY), p.z / (HRZ * HRZ)).normalized()

static func _hsurf(d: Vector3, out: float = 0.0) -> Vector3:
    var n = d.normalized()
    var k = sqrt((n.x * n.x) / (HRX * HRX) + (n.y * n.y) / (HRY * HRY) + (n.z * n.z) / (HRZ * HRZ))
    var p = Vector3(0.0, HCY, 0.0) + n * (1.0 / k)
    return p + _hnrm(p) * out

static func _along(u: Vector3, n: Vector3) -> Basis:
    var y = u.normalized()
    var raw = n - y * n.dot(y)
    if raw.length_squared() < 0.0001:
        raw = Vector3(1.0, 0.0, 0.0) - y * y.x
    var z = raw.normalized()
    var x = y.cross(z).normalized()
    return Basis(x, y, z)

static func _pad_basis(n: Vector3) -> Basis:
    var z = n.normalized()
    var raw = Vector3(0.0, 1.0, 0.0) - z * z.y
    var y = raw.normalized()
    var x = y.cross(z).normalized()
    return Basis(x, y, z)

# 一根短刺的截面是扁水滴。根部压在上一层下面，尖端随着毛流向后弯。
static func _hedgehog_head(b, s: int, coat: String, shade: String) -> void:
    const N:=10
    var points:=PackedVector3Array()
    for row:Vector2 in [Vector2(-.08,.041),Vector2(-.036,.097),Vector2(.015,.128),
        Vector2(.079,.106),Vector2(.124,.071),Vector2(.161,.033),Vector2(.175,.008)]:
        for j in N:
            var a:=j*TAU/N
            points.append(Vector3(row.y*sin(a),row.x,row.y*.664*cos(a)+2.35*row.x*row.x))
    var mesh:Mesh=b.loft("quill",points,N)
    var colors:=["q"+coat,"q"+shade,"q975f40","q825038"]
    # 以面颊中心为极轴，刘海起点落在心形脸谱以外，侧颊和枕部依次错开。
    for ring in 10:
        var count:int=[28,27,25,25,21,20,17,13,9,4][ring]
        for j in count:
            var a:float=TAU*(j+.42*ring+.12*sin(j*5.23+s))/count
            var edge:float=1.19-.417*maxf(0.,cos(a))+.074*cos(4.*a)
            var arc:=lerpf(edge,2.993,ring/9.)+.030*sin(j*3.17+ring+s)
            var direction:=Vector3(sin(arc)*sin(a),sin(arc)*cos(a),cos(arc))
            if direction.y<-.403:continue
            var p:=_hsurf(direction,-.021)
            var normal:=_hnrm(p)
            var comb:=Vector3(cos(arc)*sin(a),cos(arc)*cos(a),-sin(arc))
            var tip:Vector3=(normal*.456+comb*.809+Vector3(.078*cos(17.*a),.052*sin(7.*a),-.051)).normalized()
            var width:=.88+.136*cos(5.47*j+.97*ring)
            var height:=.88+.18*sin(3.47*j+ring+s)
            if ring>7:height*=.66
            var basis:=_along(tip,normal).scaled_local(Vector3(width,height,1.))
            b.part(mesh,p,colors[(j*3+ring+s)%colors.size()],basis)
    for side in [-1,1]:
        var at:=Vector3(side*.611,.249,.344)
        var ear:=Basis(Vector3.UP,side*.55)
        b.oval(at,Vector3(.219,.237,.128),"j"+shade,ear)
        b.oval(at+ear.z*.054,Vector3(.144,.146,.058),"jdf996f",ear)

# ---------- 7 绵羊：乳白云团环头、小下垂耳、卷卷发与淡咖小羊角 ----------

static func _sheep_head(b, s: int, coat: String, shade: String) -> void:
    # 顺脸颊剪出一圈弯曲的发际，后脑为一整块连续的卷毛表面。
    const N:=112
    const R:=48
    var hair:=PackedVector3Array()
    for row in R+1:
        for i in N:
            var a:float=TAU*i/N
            var edge:float=.623+.573*pow(absf(sin(a)),1.52)+.916*maxf(-cos(a),0.)+.079*cos(14.*a+.462*sin(4.*a))
            var arc:=lerpf(PI-.003,float(edge),float(row)/R)
            var d:=Vector3(sin(arc)*sin(a),sin(arc)*cos(a),cos(arc))
            var p:=_hsurf(d)
            var curls:=sin(11.*a+.9*cos(arc*8.))*sin(arc*12.+.24*cos(a*11.))+.74*sin(9.*a+.831*sin(arc*10.))*sin(arc*8.14+1.28)
            var bulk:=.127+.038*curls*smoothstep(.25,.61,sin(arc))+.051*maxf(0.,p.y)
            bulk+=.038*sin(p.y*18.+sin(p.x*5.))*cos(p.x*17.+p.y*5.)*(1.-smoothstep(.25,.714,sin(arc)))
            if row==R:bulk=-.044
            elif row==R-1:bulk=.041
            elif row==R-2:bulk*=.72
            elif row==R-3:bulk*=.934
            hair.append(p+_hnrm(p)*bulk)
    b.part(b.loft("sheep-fleece",hair,N),Vector3.ZERO,"vebdeca")

    # 小下垂耳：从头侧云团下缘向外下垂的小圆耳片（|x|>.62，远离脸）
    for sd in [-1.0, 1.0]:
        var root = Vector3(sd * 0.786, 0.209, 0.342)
        var u = Vector3(sd * 0.686, -0.746, 0.23).normalized()
        var n = Vector3(sd * 0.30, 0.10, 0.95)
        b.oval(root + u * 0.126, Vector3(0.204, 0.413, 0.135), "jD9AC7F", _along(u, n))
        b.oval(root + u * 0.136 + n.normalized() * 0.049, Vector3(0.128, 0.285, 0.061), "jFBC79F", _along(u, n))

    # 角根藏在毛里，顺着耳朵上方向后卷。压低远端，避免与耳廓相交。
    const C:=12
    var curl:=PackedVector3Array()
    for i in 23:
        var t:=float(i)/22.
        var a:=t*4.77-.37
        var p:=Vector3(.732+.185*sin(a),.421+.13*cos(a),.282-.181*t)
        var tangent:=Vector3(.159*cos(a),-.13*sin(a),-.196/4.77).normalized()
        var x_axis:=tangent.cross(Vector3.BACK).normalized()
        var z_axis:=x_axis.cross(tangent)
        var r:=(.083-.053*t+.0035*sin(t*TAU*7.))*(1.-.88*smoothstep(.918,1.,t))
        for j in C:
            var u:=TAU*j/C
            curl.append(p+(x_axis*sin(u)+z_axis*cos(u))*r)
    for side in [-1.,1.]:
        b.part(b.loft("lamb-curl",curl,C),Vector3(0.,(s-2)*.009,.02),"jbb8957",Basis.from_scale(Vector3(side,1.,1.)))

# ---------- 8 浣熊：灰褐圆耳奶油耳缘、侧颊柔毛轮廓（黑眼罩由脸谱绘制） ----------

static func _raccoon_head(b, s: int, coat: String, shade: String) -> void:
    var fur = "j" + coat
    var dark = "j" + shade
    var cream = "jF3E8D4"
    # 上侧圆耳：灰褐圆底＋奶油耳缘环＋内耳圆片
    for sd in [-1.0, 1.0]:
        var dir = Vector3(sd * 0.76, 0.68 + (s - 2) * 0.02, -0.06)
        var sp = _hsurf(dir, 0.0)
        var n = Vector3(sd * 0.44, 0.30, 0.82).normalized()
        var c = sp + n * 0.012
        var rot = _pad_basis(n)
        b.oval(c, Vector3(0.363, 0.367, 0.184), dark, rot)
        b.oval(c + n * 0.069, Vector3(0.30, 0.30, 0.06), cream, rot)
        b.oval(c + n * 0.09, Vector3(0.18, 0.18, 0.05), "j5A5250", rot)

    # 贴着侧颊的两撮毛沿颌骨掠向后方。
    var hair:=PackedVector3Array()
    for j in 13:
        var t:=float(j)/12.
        var radius:=sqrt(maxf(.0001,sin(PI*pow(t,.76))))
        for k in 12:
            var u:=TAU*k/12.
            hair.append(Vector3(.691+.215*t+.054*radius*sin(u),.027-.13*t+.115*radius*cos(u),.247-.337*t))
    var trim:Mesh=b.loft("mask-ruff",hair,12)
    for side in [-1.,1.]:
        b.part(trim,Vector3.ZERO,"j"+coat,Basis.from_scale(Vector3(side,1.,1.)))
        b.part(trim,Vector3(.005,.095,-.058),"j"+coat,Basis.from_scale(Vector3(.98*side,.96,1.)))

    # 发旋只收在耳朵之间，保持面罩在侧面也有清楚的轮廓。
    for i in 3:
        var p := Vector3(-.112+.109*i,.678,-.016)
        b.oval(p,Vector3(.148,.149,.298),fur,Basis(Vector3.RIGHT,.22+i*.117))

static func _hedgehog_tail(b, _s: int, coat: String, _shade: String) -> void:
    b.oval(Vector3(0.,.281,-.394), Vector3(.177,.141,.201), "j"+coat, Basis(Vector3.RIGHT,-.53))

static func _sheep_tail(b, s: int, _coat: String, _shade: String) -> void:
    const N:=28
    var wool:=PackedVector3Array()
    for i in 17:
        var a:=.002+float(i)/16.*(PI-.004)
        for j in N:
            var u:=float(j)/N*TAU
            var r:=sin(a)*(.172+.011*sin(5.*u+.42*cos(7.*a))+.016*cos(7.*a+.56*sin(4.*u)))
            wool.append(Vector3(sin(u)*r,-.168*cos(a),r*cos(u)*.857))
    b.part(b.loft("lamb-tail",wool,N),Vector3(.011*(s-2),.333,-.423),"vfff3d9")

static func _raccoon_tail(b, s: int, coat: String, shade: String) -> void:
    # 连续弯曲的尾管，色环跟随尾部的局部坐标，避免一颗颗叠球的接缝。
    var points:=PackedVector3Array()
    const N:=16
    for i in 25:
        var t:=float(i)/24.
        var center:=Vector3(.321*t,.339+.205*t*t,-.302-.584*t+.069*t*t*t)
        var r:=.102+.088*sin(2.42*t)
        r*=sqrt(maxf(.0005,1.-pow(maxf(t-.704,0.)/.296,2.)))
        var axis:=Vector3(.321,.41*t,-.584+.207*t*t).normalized()
        var x:=axis.cross(Vector3.UP).normalized()
        var y:=axis.cross(x)
        for q in N:
            var a:=TAU*q/N
            points.append(center+r*(x*cos(a)+y*sin(a)*.89))
    b.part(b.loft("raccoon",points,N),Vector3.ZERO,"r"+coat,Basis(Vector3.UP,.094*(s-2)))
