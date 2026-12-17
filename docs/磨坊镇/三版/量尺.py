"""磨坊镇第三版图纸提案。坐标为米，西北角原点。只读取既有编号，不写入游戏。
在本目录执行 python 量尺.py 检查图面。依赖 Python 3.12、Shapely 2。
"""
from pathlib import Path
import json
from itertools import combinations
from math import dist
from shapely import LineString, Point, box, union_all

folder = Path(__file__).resolve().parent
source = (folder / "../../../game/mill_3d/town/plan.gd").read_text(encoding="utf-8")
sites = {}
for line in source.split("const SITES := [", 1)[1].split("\n]", 1)[0].strip().splitlines():
    key, name, x, y, w, d, levels, side, kind = json.loads(line.strip().rstrip(","))
    sites[key] = dict(name=name, old=[x,y], w=w, d=d, levels=levels, side=side, kind=kind)

# 左上角、入口标高、门前用途。沿用二版占地、开门方向与室内分区。
positions = {
    "01": (26,28,4,"接粮、开进水柄"), "02": (21,3,7.4,"辨钟绳、登楼远眺"),
    "03": (19,63,3,"登记小队、合影"), "04": (37,66,2.8,"认领围巾"),
    "05": (69,65,1.6,"试吃、回阁楼看信"), "06": (127,5,2.1,"旅客名册、交信"),
    "07": (70,90,1.25,"临渠吃饭、学绳结"), "08": (99,78,1.05,"西侧短板上船、掀帘进舱"),
    "09": (7,31,4,"称麦、卸车"), "10": (155,8,2.5,"换马、装行李"),
    "11": (128,39,1.8,"卷苹果春饼"), "12": (129,64,1.3,"拓印芽纹、晾纸"),
    "13": (148,41,2.2,"听三只风铃"), "14": (132,82,1.2,"模拟找零"),
    "15": (142,84,1.2,"装五袋栗子"), "16": (151,81,1.2,"用栗子换玩具"),
    "17": (134,100,1.2,"查冰市名册、单独回铃"), "18": (157,117,1.5,"捡落果"),
    "19": (28,122,2.5,"松荫围坐分春饼"), "20": (10,16,6.2,"离开山路听泉"),
    "21": (95,65,1.35,"跳上钓凳、收线"), "22": (67,102,1.2,"观察旧渠流速"),
    "23": (77,119,1.2,"读树洞里的信"),
    "H01": (52,7,4,"磨坊工去粮仓"), "H02": (67,2,3.7,"织工去失物接待处"),
    "H03": (83,10,2.7,"邮车夫去车棚"), "H04": (54,27,3,"守钟人上山"),
    "H05": (68,24,2.8,"送货人去面包房"), "H06": (83,31,2.3,"修渠人去小闸"),
    "H07": (2,66,3.4,"木匠过北桥去木刻坊"), "H08": (22,91,2.7,"老奶奶去公会"),
    "H09": (39,96,2.2,"花农去面包房"), "H10": (146,63,1.5,"摊主去公摊"),
    "H11": (168,67,1.95,"果农去果园棚"), "H12": (168,100,1.55,"船户去冰市回铃"),
    "F1": (134,120,1.2,"摘红苹果"), "F2": (58,68,2.45,"翻看邮旗"),
    "F3": (11,8,7.1,"揉薄荷叶"), "F4": (95.2,87,1.2,"捞漂流瓶"),
    "F5": (4,50,4.3,"看邮路背面"), "F6": (21,127,2.6,"数年轮"),
    "Y1": (128.3,101,1.2,"核冰市名册"), "Y2": (147,100,1.2,"看排班"),
    "Y3": (149,105,1.2,"取失物"), "Y4": (154.5,103,1.2,"坐等伙伴"),
    "Y5": (149,12,2.3,"核驿站旅客"),
}
assert set(positions)==set(sites)
def rect(x,y,w,h):
    return box(x,y,x+w,y+h)

def pad(x,y,w=3,h=2):
    return rect(x-w/2,y-h/2,w,h)

blocks, stops, doors = {}, {}, {}
for key, (x,y,z,use) in positions.items():
    s = sites[key]
    w,d = s["w"],s["d"]
    blocks[key] = rect(x,y,w,d)
    a,b = {"南":(x+w/2,y+d+1.65),"北":(x+w/2,y-1.65),"西":(x-1.7,y+d/2)}[s["side"]]
    a,b = round(a,3),round(b,3)
    doors[key]=(a,b)
    sw,sd = (2,3) if key=="08" else (3,2)
    if s["kind"]=="物":
        sw,sd = 1.6,1.2
    stops[key]=pad(a,b,sw,sd)
    s.update(x=x,y=y,z=z,use=use,door=[a,b],stand=[sw,sd])

# 道路逐点为 x、y、路面 z；转角净宽取线段的圆头并集。桥头两端同高。
roads={}
def way(name,width,*points):
    roads[name]=(width,points)
way("主街",6,(0,55,4),(13,53,4),(22,52,4),(28,52,4),(43,57,3.15),
    (54,57,2.65),(61,55,2.4),(67,55,2.4),(80,52,1.95),(90,53,1.65),
    (98,55,1.5),(123,55,1.5),(132,56,1.8),(146,59,2.2),(162,54,2.5),(180,54,2.8))
way("卸粮口",3.6,(22,52,4),(22,46,4))
way("院前路",3.6,(33.5,46,4),(22,46,4),(12.5,46,4))
way("西坡",2.4,(12.5,46,4),(8,46,4),(4,43,4.4),(3,33,5.3),(4,28,5.7),
    (6,26,5.7),(8,25,5.7),(13,25,6.2),(17,25,6.6),(23,21,7.1),(26,19,7.4))
way("石阶",2.4,(22,46,4),(22,41,4),(22,35,5.5),(22,32,5.5),(22,26,7),(23,21,7.1))
way("望台",2.4,(26,19,7.4),(36,18,7.4))
way("采叶小径",2.4,(6,26,5.7),(6,19,6.3),(8,12,7),(9,11,7.1))
way("磨渠巷",3.6,(54,57,2.65),(50,50,2.65),(50,41,2.65),(49.9,40,2.72),(49,31,3.3),(51,21,4))
way("北巷",3.6,(51,21,4),(57,21,4),(63,18,3.85),(72,16,3.7),(80,21,3.05),(87.5,24,2.7),(96,24,2.3))
way("山谷口",3.6,(63,18,3.85),(63,11,4.3),(65,0,5.2))
way("染布巷",2.8,(49.9,40,2.72),(58.5,40,3),(66,39,2.9),(74,37,2.8),(80.5,39,2.5),(80,21,3.05))
way("河弯巷",3.6,(96,24,2.3),(97,40,1.8),(97,49,1.8),(98,55,1.5))
way("修渠巷",2.4,(97,40,1.8),(92.8,41,2.15))
way("麦田街",4,(13,53,4),(14,68,3.55),(13,80,3.2),(15,86,3.05),(16,102,2.7),(14,114,2.6))
way("街心路",4,(54,57,2.65),(51,66,2.55),(53,75,2.4),(55,85,2.25),(57,96,2),(55,106,1.8),(52,112,1.7))
way("南巷",4,(15,86,3.05),(26.5,82,3),(41,84,2.8),(55,85,2.25),
    (61,85,2),(67,85,2),(77,85,1.6),(90,85,1.35))
way("花圃巷",2.8,(16,102,2.7),(27,105,2.7),(35,108,2.4),(44,109,2.2),(55,106,1.8))
way("西堤",4,(90,53,1.65),(90,64,1.4),(91,71,1.35),(90,79.75,1.35),(90,85,1.35),
    (92,96.5,1.25),(92,103,1.25),(94,113,1.1))
way("南桥街",5,(14,114,2.6),(25,115,2.55),(37,116,2.4),(52,112,1.7),(67,113,1.25),
    (81,112,1.2),(94,113,1.1),(98,113,1.1),(125,113,1.1),(141,114,1.2),(161,114,1.3),(180,114,1.7))
way("南山口",3.6,(52,112,1.7),(54,121,2.1),(51,128,2.5),(47,136,3))
way("东堤",4,(123,55,1.5),(124,68,1.35),(123,78,1.3),(121,86,1.2),(122,94,1.2),(124,105,1.2),(125,113,1.1))
way("高地路",4,(122,94,1.2),(161,94,1.2),(164,94,1.2),(179.5,94,2.7),(180,94,2.7))
way("管事房外街",4,(161,114,1.3),(161,111,1.2),(161,94,1.2))
way("果园街",4,(162,54,2.5),(161,65,2),(163,77,1.65),(161,94,1.2))
way("木刻街",3,(123,78,1.3),(135,78,1.3),(142,78,1.35),(150.5,76,1.5),(163,77,1.65))
way("驿桥路",3.6,(162,54,2.5),(162,44,2.3),(157,36,2.15),(146,35,2),(139,33,1.9),(139,23,1.9),(139,21,2.05))
way("驿站街",3.6,(122,21,1.85),(136,21,2.1),(139,21,2.05),(151,22,2.3),(161,23,2.5),(176,21,2.7))
way("果园小径",2.4,(141,114,1.2),(142,122,1.25),(147,128,1.3),(154,129,1.5),(162,129,1.5))
way("柳岸",2.4,(141,114,1.2),(129,119,1.05),(124,127,.9))

# 水面用二版实测的曲线离散方式。轮渠在厂墙东留 0.25 米岸肩。
water={}
for name,s in zip(("主河","磨渠","旧渠","驿汊"), source.split("\n\t_river(")[1:]):
    width,data=s.split(")",1)[0].split(",",1)
    coords=json.loads(data)
    if name=="磨渠":
        coords=[43 if v==42.5 else v for v in coords]
    points=list(zip(coords[::2],coords[1::2]))
    curve=[points[0]]
    for k in range(0,len(points)-1,3):
        for i in range(1,21):
            t=i/20
            weights=[(1-t)**3,3*t*(1-t)**2,3*t*t*(1-t),t**3]
            curve.append(tuple(sum(p[j]*a for p,a in zip(points[k:],weights)) for j in (0,1)))
    water[name]=(float(width),curve)
bridges={
    "北桥":(98,52,25,6,1.5,0),"南桥":(98,110.5,27,5,1.1,-.45),
    "驿桥":(136.5,24.5,5,7,1.9,.35),"磨渠西桥":(47.7,41.5,4.6,7,2.65,1.55),
    "磨渠东桥":(94.7,37,4.6,12,1.8,.45),"主街渠桥":(61,52,6,6,2.4,1.2),
    "南巷渠桥":(61,83,6,4,2,.55),"堤桥":(90,96.5,4,6.5,1.25,-.1),
    "船娘木廊":(67.4,96.6,19.2,4.5,1.25,.05),"短板":(95.5,77.8,3.5,3.9,1.05,-.2),
}
decks={k:rect(*v[:4]) for k,v in bridges.items()}
wet=union_all([LineString(p).buffer(w/2) for w,p in water.values()])
openwater=wet.difference(union_all(list(decks.values())))
area=box(0,0,180,136)
lines={k:LineString([p[:2] for p in pts]) for k,(w,pts) in roads.items()}
belts={k:lines[k].buffer(w/2).intersection(area) for k,(w,pts) in roads.items()}
street=union_all(list(belts.values()))

# 明示从门口到路心的支线，船娘家的木廊有两条走法。
access={
    "01":[(33.5,46)], "02":[(26,19)], "03":[(26.5,82)], "04":[(41,84)],
    "05":[(77,85)], "06":[(136,21)], "07":[(68.8,99.65),(68.8,89),(70,85)],
    "07东":[(85.5,99.65),(85.5,92),(90,85)], "08":[(90,79.75)],
    "09":[(12.5,46)], "10":[(161,23)], "11":[(132,56)], "12":[(135,78)],
    "13":[(151,54),(146,59)], "14":[(135,94)], "15":[(144.5,94)], "16":[(153.5,94)],
    "17":[(139.5,113.925)], "18":[(162,129)], "19":[(33,115.67)], "20":[(13,25)],
    "21":[(91,71)], "22":[(69.5,112.82)], "23":[(81,112)],
    "H01":[(57,21)], "H02":[(72,16)], "H03":[(87.5,24)], "H04":[(58.5,40)],
    "H05":[(74,37)], "H06":[(92.8,41)], "H07":[(13,80)], "H08":[(27,105)],
    "H09":[(44,109)], "H10":[(150.5,76)], "H11":[(163,77)], "H12":[(172.5,114)],
    "F1":[(140,127),(142,122)], "F2":[(52,70.5)], "F3":[(9,11)], "F4":[(90.7,89)],
    "F5":[(4.8,45),(5,43.75)], "F6":[(24.5,130),(25,115)],
    "Y1":[(124,105)], "Y2":[(152,102.55),(152,94)], "Y3":[(149.75,114)],
    "Y4":[(161,106)], "Y5":[(151,22)]
}
assert set(access)==set(sites)|{"07东"}
entrypaths={k:LineString([doors[k[:2] if k=="07东" else k]]+p) for k,p in access.items()}
links={k:s.buffer(2 if k=="17" else .8 if k.startswith(("F","Y")) else .9,cap_style="flat")
       for k,s in entrypaths.items()}

# 门廊、停靠区、桥板与道路各自铺平。余下的门径按里程插值。
def branch_profile(key):
    route=entrypaths[key]
    site="07" if key=="07东" else key
    flat=stops[site]
    if site=="07":
        flat=decks["船娘木廊"]
    if site=="08":
        flat=decks["短板"]
    center=Point(route.coords[-1])
    road=min(lines,key=lambda k:lines[k].distance(center))
    pts=roads[road][1]
    a,b=min(zip(pts,pts[1:]),key=lambda ab:LineString([ab[0][:2],ab[1][:2]]).distance(center))
    seg=LineString([a[:2],b[:2]])
    z1=a[2]+(b[2]-a[2])*seg.project(center,normalized=True)
    z0=sites[site]["z"]
    start=route.intersection(flat).length
    end=route.length-route.intersection(street).length
    return start,end,z0,z1,road

profiles={k:branch_profile(k) for k in links}

# 静止时的留位，不沿用旧通勤折线。
shifts=["09","04","10","02","05","22","12","03","05","14","18","Y1"]
jobs=[(14.6,41.65),(43.2,75.65),(158.8,18.65),(28.2,14.65),(79.3,78.65),
      (71.7,107.65),(132.8,74.65),(24.3,76.65),(74.7,78.65),(132.8,88.65),
      (159.8,125.65),(131.35,104.25)]
guests=[(32.5,77),(146.7,89.65),(147.5,90.7),(140.4,18.4),(74.1,79.85),(74.05,81.5),(96,82)]
people={f"H{i+1:02}":p for i,p in enumerate(jobs)}|{f"G{i+1}":p for i,p in enumerate(guests)}
occupied={"人"+k:Point(p).buffer(.4) for k,p in people.items()}
extras={
    "粮车":rect(18.4,36,2.2,4.8), "路灯":pad(140,90,.45,.45),"木桶":pad(149,88,.8,.8),
    "晾架":rect(63.5,25,3,1), "柴垛":rect(32,7,2,4), "花圃":rect(34,92,3,5),
    "柴棚":rect(3,82,5,3), "晒谷架":rect(35,48.6,4,1.4), "菜畦":rect(170,82,6,5)
}
pockets={"西坡回转":pad(6,26,4,4),"塔东望台":pad(36,18,5,4),
         "北巷错身":pad(63,18,5,5),"街心院":pad(51,66,7,6),"河畔看台":pad(119,94,6,5)}
queue={"公摊":rect(131.5,87.5,1.9,3.8),"栗子摊":rect(146.3,88.5,1.8,3),
       "杂货摊":rect(155.3,85.5,1.6,4),"面包房":rect(73.3,79.3,1.8,2.9)}
riverpoints={"黄珠":(96.35,95),"蓝珠":(117.4,105),"红珠":(102.4,130),
             "纸船":(102.7,121.8),"野花坡":(142,131)}
walls=[
    [(8,29.8),(18.4,29.8),(19.6,27.3)],[(24.6,26.5),(35,26.5),(39,23.5)],
    [(8.6,22.8),(11.3,23.15)],[(54,25),(61,25),(63,23)],[(74,48),(79,48.5),(84,47.7)],
    [(166,90),(173,90),(178,89)],[(126,82),(129,83),(130.5,88),(130.5,91.8)],
    [(50.5,11),(50.5,17),(53,18)],[(66.65,4),(66.65,11),(68,13.6)],[(81,10),(81,17),(84,19)],
    [(64,30),(64,35),(61.7,36.6)],[(83,29),(91,29),(93,31),(93,36)],
    [(2,78),(2,80),(5,80)],[(19,91),(19,99),(21,101)],[(34,90),(47,90),(50,93)],
    [(51,96),(51,102),(49.2,105)],[(18,64),(17,72),(19,76)],[(46.7,64),(47.6,72),(46,77)],
    [(142,65),(143,67),(143,74)],[(155,74.5),(157,73),(157,67)],
    [(166,67),(166,71),(167.5,74)],[(166,102),(166,107),(169,109)],[(154,117),(154,122),(157,125)],
    [(26,121),(25.9,124),(26.4,128)],[(73,121),(74,125),(77,127)]]
fences={f"墙{i}":LineString(p).buffer(.2) for i,p in enumerate(walls)}
sights=[[(6,26),(77,71)],[(36,18),(77,71)],[(144.5,94),(113.68,94)]]
# 叠加的步行示意，不自动寻路。
def points(k):
    return [p[:2] for p in roads[k][1]]
climb=[doors["01"]]+points("院前路")[:-1]+points("西坡")+[doors["02"]]
approach=[doors["05"],(77,85),(67,85),(61,85),(55,85),(53,75),(51,66),(54,57),
          (43,57),(28,52),(22,52),(22,46),(33.5,46),doors["01"]]
escape=[doors["17"],(139.5,113.925),(141,114),(161,114),(161,111),(161,94),(164,94),(179.5,94)]
market=[doors["15"],(144.5,94),(122,94),(118,94)]
alternative=climb[:7]+[(4,4),(11,2),(18.5,4),(18.5,24),(8,24.8),(8,28.5),
                      (22,28.5),(22,23),(26,19),doors["02"]]
routes={"面包房上山":approach+climb[1:], "回望面包房":[(26,14.65),(26,19),(36,18)],
        "栗子摊到河边":market, "管事房上高地":escape}
def length(p):
    return LineString(p).length

def check():
    problems=[]
    def test(cond,msg):
        if not cond:
            problems.append(msg)
    def avoid(A,B):
        for a,g in A.items():
            for b,h in B.items():
                if g.intersects(h) and g.intersection(h).area>1e-6:
                    problems.append((a,b,round(g.intersection(h).area,3)))
    static=blocks|extras|fences|{'站'+j:v for j,v in stops.items()}|occupied
    test(len(static)==2*len(sites)+len(extras)+len(fences)+len(people),"同名覆盖")
    for (a,g),(b,h) in combinations(static.items(),2):
        avoid({a:g},{b:h})
    test(street.geom_type=="Polygon","路网断开")
    avoid(belts,static|queue|{"水":openwater})
    avoid(links,blocks|extras|occupied|queue|{"水":openwater})
    avoid(queue,blocks|extras|stops|{"水":openwater})
    avoid({**pockets,"水":openwater},{k:g for k,g in static.items() if k!="08"})
    avoid(pockets,{"水":openwater})
    avoid(fences,links|queue|pockets)
    for k,link in links.items():
        test(link.intersects(street),k+"支线断开")
    for key,p in riverpoints.items():
        avoid({key:Point(p).buffer(.4)},static|{"水":openwater,"路":street})
        start,end,z,h,road=profiles[k]
        test(end>start and abs(h-z)<=.1*(end-start),k+"门径超坡")
        test(lines[road].distance(Point(entrypaths[k].coords[-1]))<.01,k+"未到路心")
    for k,(width,pts) in roads.items():
        for a,b in zip(pts,pts[1:]):
            if k!="石阶":
                test(abs(a[2]-b[2])<=dist(a[:2],b[:2])*.10001,k+"超坡")
    for (a,l),(b,m) in combinations(lines.items(),2):
        if l.intersects(m):
            test(bool(set(roads[a][1]) & set(roads[b][1])),(a,b,"交点高差"))
    for k,(x,y,w,d,z,h) in bridges.items():
        test(z-.4-h>=.5,k+"桥下不足")
    walk=union_all([street,*links.values(),*pockets.values(),*stops.values()])
    test(walk.geom_type=="Polygon","门前支线没有连通")
    for k in ("07","08"):
        test(stops[k].distance(openwater)>=.4,k+"临水站位余量不足")
    for k,p in routes.items():
        track=LineString(p).buffer(.4)
        test(walk.covers(track),k+"越出图上通路")
        avoid({k:track},blocks|extras|fences|occupied|{"水":openwater})
    for i,p in enumerate(sights):
        hit=[k for k,g in (blocks|extras|fences).items() if k!="05" and g.intersects(LineString(p))]
        test(set(hit)==({"01","09","墙0"} if i==0 else set()),("视线",i,hit))
    test(LineString([(144.5,89.65),(113.68,94)]).intersects(fences["墙6"]),"未形成转弯")
    avoid({"折返备选":LineString(alternative).buffer(1.2,cap_style="flat")},blocks|extras|{"水":openwater})
    print(len(sites),"处编号；",len(roads),"条道路；",len(people),"人留位；",len(links),"条支线")
    for k,p in {"门到门":climb,"折返":alternative,"面包房到磨坊":approach,**routes}.items():
        print(k,round(length(p),2))
    if problems:
        raise ValueError(problems)
    print("图纸检查通过。未运行游戏。")
if __name__=="__main__":
    check()
