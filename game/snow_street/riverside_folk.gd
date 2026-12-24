extends RefCounted
## 河畔全新街坊：9 企鹅、10 水獭、11 小鹿的头部附属立体轮廓与尾巴。
## head 的 b.frame 已等比乘 k 并移到头部原点：头椭球中心 (0,.07,0)，半径 (.83,.65,.78)，正面 +Z。
## 不建头脸底球、不画眼口鼻（仅企鹅做圆润分层小橘喙），不做衣帽手脚或职业装饰。
## 山毛、羽片和绒毛的材质随物种选取。

const HRX := 0.83
const HRY := 0.65
const HRZ := 0.78
const HCY := 0.07

static func head(b, species: int, style: int, coat: String, shade: String) -> void:
    var s = abs(style) % 5
    if species == 9:
        _penguin_head(b, s, coat, shade)
    elif species == 10:
        _otter_head(b, s, coat, shade)
    elif species == 11:
        _deer_head(b, s, coat, shade)

static func tail(b, species: int, style: int, coat: String, shade: String) -> void:
    var s = abs(style) % 5
    if species == 9:
        _penguin_tail(b, s, coat, shade)
    elif species == 10:
        _otter_tail(b, s, coat, shade)
    elif species == 11:
        _deer_tail(b, s, coat, shade)

# ---------- 基础几何辅助 ----------

static func _hnrm(p: Vector3) -> Vector3:
    return Vector3(p.x / (HRX * HRX), (p.y - HCY) / (HRY * HRY), p.z / (HRZ * HRZ)).normalized()

# 从头椭球中心沿方向 d 投射到头面，再沿外法线偏移 out（负值即浅嵌绒毛）
static func _hsurf(d: Vector3, out: float = 0.0) -> Vector3:
    var n = d.normalized()
    var k = sqrt((n.x * n.x) / (HRX * HRX) + (n.y * n.y) / (HRY * HRY) + (n.z * n.z) / (HRZ * HRZ))
    var p = Vector3(0.0, HCY, 0.0) + n * (1.0 / k)
    return p + _hnrm(p) * out

static func _hz(x: float, y: float) -> float:
    var q = maxf(0.0, 1.0 - (x * x) / (HRX * HRX) - ((y - HCY) * (y - HCY)) / (HRY * HRY))
    return HRZ * sqrt(q)

# 局部 Y 沿长轴 u，局部 Z 沿朝向 n，局部 X 为宽度方向（正交右手系）
static func _along(u: Vector3, n: Vector3) -> Basis:
    var y = u.normalized()
    var raw = n - y * n.dot(y)
    if raw.length_squared() < 0.0001:
        raw = Vector3(1.0, 0.0, 0.0) - y * y.x
    var z = raw.normalized()
    var x = y.cross(z).normalized()
    return Basis(x, y, z)

# 扁片厚度沿法线 n、高沿 up_t 的耳垫基（size.x 宽、size.y 高、size.z 厚）
static func _pad_basis(n: Vector3) -> Basis:
    var z = n.normalized()
    var raw = Vector3(0.0, 1.0, 0.0) - z * z.y
    var y = raw.normalized()
    var x = y.cross(z).normalized()
    return Basis(x, y, z)

# 一根圆钝毛簇/羽片：根部浅嵌进 skin 点，沿 dir 伸展 length，末端为椭球圆头
static func _lock(b, root: Vector3, dir: Vector3, length: float, width: float, thick: float, col: String, face_n: Vector3) -> void:
    var u = dir.normalized()
    var c = root + u * (length * 0.28)
    b.oval(c, Vector3(width, length, thick), col, _along(u, face_n))

# 圆润的锥形弧线，亮面和轮廓从根部连续过渡到顶端。
static func _antler(b, key: String, controls: Array, r: float, origin: Vector3, side: float, tall: float) -> void:
    const N:=12
    var pts:=PackedVector3Array()
    for j in 17:
        var t:=float(j)/16.
        var root:Vector3=controls[0]
        var p:=root.bezier_interpolate(controls[1],controls[2],controls[3],t)
        var tangent:=root.bezier_derivative(controls[1],controls[2],controls[3],t).normalized()
        var x:=tangent.cross(Vector3.BACK).normalized()
        var z:=x.cross(tangent)
        var radius:=r*(1.-.29*t)*sqrt(1.-.997*pow(maxf(t-.885,0.)/.115,2.))
        for i in N:
            var angle:=TAU*i/N
            pts.append(p+radius*(sin(angle)*x+cos(angle)*z))
    b.part(b.loft("antler-"+key,pts,N),origin,"jdfbc8d",Basis.from_scale(Vector3(side,tall,1.)))

# ---------- 9 企鹅：圆胖无耳、大头、额顶小撮毛、分层橘喙 ----------

static func _penguin_head(b, s: int, coat: String, shade: String) -> void:
    var fur = "j" + coat
    var dark = "j" + shade
    # 微笑分层小橘喙：中心约 (0,-.092,.763)，整体宽约 .245、高约 .12、深约 .19
    var tilt_up = Basis(Vector3(1.0, 0.0, 0.0), -0.045)
    b.oval(Vector3(0.0, -0.082, 0.762), Vector3(0.245, 0.092, 0.19), "jEA8A38", tilt_up)
    b.oval(Vector3(0.0, -0.058, 0.770), Vector3(0.185, 0.048, 0.145), "jF2A64B", Basis(Vector3(1.0, 0.0, 0.0), -0.06))
    b.oval(Vector3(0.0, -0.119, 0.756), Vector3(0.198, 0.062, 0.165), "jD97C2C", Basis(Vector3(1.0, 0.0, 0.0), 0.05))
    b.oval(Vector3(0.0, -0.104, 0.802), Vector3(0.142, 0.014, 0.05), "jC96A24", Basis(Vector3(1.0, 0.0, 0.0), 0.02))

    # 额顶一小撮毛：根部绒球贴住头顶，6 片圆头羽毛前后层次错开（随 style 微调倾侧）
    var lean = (s - 2) * 0.028
    b.oval(Vector3(0.0, 0.70, 0.27), Vector3(0.20, 0.09, 0.18), fur)
    var tuft_dirs = [
        Vector3(0.03 + lean, 0.94, -0.34), Vector3(-0.24 + lean, 0.90, -0.30),
        Vector3(0.28 + lean, 0.86, -0.34), Vector3(-0.15 + lean, 0.80, 0.35),
        Vector3(0.20 + lean, 0.85, -0.42), Vector3(-0.05 + lean, 0.96, -0.12)
    ]
    var tuft_roots = [
        Vector3(0.0, 0.69, 0.28), Vector3(-0.055, 0.69, 0.27), Vector3(0.055, 0.69, 0.27),
        Vector3(-0.04, 0.68, 0.33), Vector3(0.05, 0.68, 0.24), Vector3(0.01, 0.70, 0.25)
    ]
    var tuft_lens = [0.24, 0.20, 0.19, 0.15, 0.16, 0.18]
    for i in range(6):
        var col = fur if i % 3 != 1 else dark
        _lock(b, tuft_roots[i], tuft_dirs[i], tuft_lens[i], 0.085, 0.07, col, Vector3(0.0, 0.2, 1.0))

# ---------- 10 水獭：偏低靠侧小圆耳奶油内耳、顺滑背轮廓、软扁长尾 ----------

static func _otter_head(b, s: int, _coat: String, shade: String) -> void:
    var dark = "j" + shade
    var cream = "jE4AE83"
    var yoff = (s - 2) * 0.013
    for sd in [-1.0, 1.0]:
        var dir = Vector3(sd * 1.0, 0.24 + yoff - 0.07, 0.12)
        var sp = _hsurf(dir, 0.0)
        var n = Vector3(sd * 0.62, 0.20 + yoff, 0.78).normalized()
        var c = sp + n * 0.012
        var rot = _pad_basis(n)
        # 外耳深棕圆垫、奶油内耳贴合在外表面上
        b.oval(c, Vector3(0.311, 0.292, 0.167), dark, rot)
        b.oval(c + n * 0.071, Vector3(0.195, 0.19, 0.05), cream, rot)

# ---------- 11 小鹿：大叶白茸边耳、稚嫩短分叉鹿角、额前刘海、白尾尖 ----------

static func _deer_head(b, s: int, coat: String, shade: String) -> void:
    var fur = "j" + coat
    var dark = "j" + shade
    var white = "jFAF5EA"
    var inner_col = "jF0D5C4"
    var spread_list = [0.0, 0.06, -0.05, 0.04, -0.03]
    var spread = spread_list[s]
    for sd in [-1.0, 1.0]:
        var root = _hsurf(Vector3(sd * 0.95, 0.55, -0.05), -0.03)
        var u = Vector3(sd * (0.78 + spread), 0.58, -0.14).normalized()
        var n = Vector3(sd * 0.32, 0.12, 0.94)
        n = (n - u * n.dot(u)).normalized()
        var rb = _along(u, n)
        # 单片耳壳顺着低矮的耳根向外舒展，粉色耳心凹在奶油滚边内。
        const N:=16
        for layer in 3:
            var points:=PackedVector3Array()
            for row in 15:
                var t:=float(row)/14.
                var arc:float=pow(maxf(.001,sin(t*PI)),.72)
                var w:float=arc*(.154-.017*layer)*(.936+.15*sin(TAU*t))
                var length:=.496-.07*layer
                for n_i in N:
                    var a:=TAU*n_i/N
                    var dip:=arc*(.076-.023*layer)*sin(a)
                    points.append(Vector3(w*cos(a),-.036+.036*layer+t*length,.015*layer+.017*layer*arc+dip-.047*t*t))
            b.part(b.loft("deer"+str(layer),points,N),root,[fur,white,inner_col][layer],rb)

    for sd in [-1.,1.]:
        var base:=Vector3(sd*.28,.618,.059)
        var tall:float=1.+spread
        _antler(b,"beam",[Vector3.ZERO,Vector3(.032,.135,.02),Vector3(.069,.254,-.055),Vector3(.177,.341,-.087)],.057,base,sd,tall)
        _antler(b,"tip",[Vector3(.077,.207,-.017),Vector3(.045,.249,-.028),Vector3(.065,.303,-.058),Vector3(.055,.362,-.049)],.036,base,sd,tall)
        _antler(b,"brow",[Vector3(.037,.135,.014),Vector3(.069,.188,.045),Vector3(.105,.174,.079),Vector3(.136,.206,.099)],.037,base,sd,tall)

    # 额头一撮毛（刘海）：贴在额头表面向下弯，最低端远高于 y=.23
    var tuft_x = [-0.17, -0.085, 0.01, 0.095, 0.18]
    var tuft_l = [0.24, 0.21, 0.26, 0.22, 0.23]
    for i in range(5):
        var x = tuft_x[i]
        var rt = Vector3(x, 0.635, _hz(x, 0.635) - 0.015)
        var dir = Vector3(x * 0.75 + (s - 2) * 0.02, -0.85, 0.42).normalized()
        _lock(b, rt, dir, tuft_l[i], 0.095, 0.075, dark if i == 1 or i == 3 else fur, Vector3(0.0, 0.0, 1.0))
    b.oval(Vector3(0.0, 0.665, _hz(0.0, 0.665) + 0.005), Vector3(0.22, 0.11, 0.08), fur, Basis.IDENTITY)

# ---------- 尾巴（body 原点，肚皮中心 (0,.418,0)，脚底 y=0，不落地、不超过 z=-.98） ----------

static func _penguin_tail(b, s: int, coat: String, shade: String) -> void:
    var fur = "j" + coat
    var dark = "j" + shade
    var yaw = (s - 2) * 0.05
    var root = Vector3(0.0, 0.255, -0.31)
    # 三层圆钝羽片叠出短短的小企鹅尾扇，根部托在臀背绒毛里，尾尖远高于地面
    var row1_x = [-0.13, -0.065, 0.0, 0.065, 0.13, 0.185]
    for i in range(row1_x.size()):
        var fx = row1_x[i] + (s - 2) * 0.004
        var p = root + Vector3(fx * 0.5, -0.025 + (i % 2) * 0.012, -0.10)
        var u = Vector3(fx * 1.2 + yaw, -0.45 + (i % 2) * 0.05, -1.0).normalized()
        b.oval(p, Vector3(0.10, 0.25 - (i % 3) * 0.012, 0.06), dark if i % 3 == 1 else fur, _along(u, Vector3(0.0, 1.0, -0.3)))
    for i in range(5):
        var f2 = (i - 2) * 0.068
        var p2 = root + Vector3(f2 * 0.5, 0.03, -0.055)
        var u2 = Vector3(f2 * 0.9 + yaw, -0.28, -1.0).normalized()
        b.oval(p2, Vector3(0.105, 0.20, 0.062), fur if i % 2 == 0 else dark, _along(u2, Vector3(0.0, 1.0, -0.2)))
    for i in range(4):
        var f3 = (i - 1.5) * 0.075
        var pc = root + Vector3(f3 * 0.45, 0.075, -0.015)
        b.oval(pc, Vector3(0.115, 0.15, 0.068), fur, _along(Vector3(f3 + yaw, 0.25, -1.0), Vector3(0.0, 1.0, 0.2)))
    b.oval(root + Vector3(-0.06, 0.03, 0.03), Vector3(0.13, 0.12, 0.12), fur)
    b.oval(root + Vector3(0.06, 0.03, 0.03), Vector3(0.13, 0.12, 0.12), fur)
    b.oval(root + Vector3(0.0, 0.07, 0.02), Vector3(0.14, 0.11, 0.11), dark)

# 顺着连续的脊线做出厚尾根、扁尾腹和微微抬起的尾端。
static func _otter_tail(b, s: int, coat: String, _shade: String) -> void:
    const N:=16
    var points:=PackedVector3Array()
    var root:=Vector3(0.,.341,-.265)
    var a:=Vector3(-.048,.262,-.544)
    var c:=Vector3(.103,.136,-.826)
    var end:=Vector3(.251,.212,-.941)
    for i in 25:
        var t:=float(i)/24.
        var p:=root.bezier_interpolate(a,c,end,t)
        var tangent:=root.bezier_derivative(a,c,end,t).normalized()
        var x:=tangent.cross(Vector3.UP).normalized()
        var z:=x.cross(tangent)
        var w:=(.18-.091*t)*sqrt(1.-.998*pow(t,7.))
        for j in N:
            var angle:=TAU*j/N
            points.append(p+w*(sin(angle)*x+cos(angle)*z*.694))
    b.part(b.loft("otter-tail",points,N),Vector3.ZERO,"j"+coat,Basis(Vector3.UP,(s-2)*.119))

# 白尾下半部一直连到臀部，露出翘起的一抹白色尾尖。
static func _deer_tail(b, s: int, coat: String, _shade: String) -> void:
    const N:=16
    var tilt:=Basis(Vector3.UP,(s-2)*.085)*Basis(Vector3.RIGHT,.51+(s-2)*.086)
    for layer in 2:
        var points:=PackedVector3Array()
        for i in 17:
            var t:=float(i)/16.
            var radius:=sqrt(maxf(.00008,sin(PI*pow(t,.857))))*(.132-.019*layer)
            for j in N:
                var a:=TAU*j/N
                points.append(Vector3(radius*sin(a),.037*t*t+radius*.72*cos(a)-.027+.068*layer,-(.353-.071*layer)*t))
        b.part(b.loft("doe-tail"+str(layer),points,N),Vector3(0.,.294,-.305),["jfff4dd","j"+coat][layer],tilt)
