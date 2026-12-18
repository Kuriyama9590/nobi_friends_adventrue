"""用五版坐标重绘两个街角。只生成图纸和量尺数据，游戏文件保持不变。"""
import sys,json,random
from pathlib import Path
from math import sin,cos,pi,atan2,dist
from shapely.geometry import Point,box,LineString,Polygon
from shapely.ops import nearest_points
from shapely import union_all
here=Path(__file__).resolve().parent
sys.path.insert(0,str(here.parent/'五版'))
from 沿街 import turn,trial
from 合图 import *
from 制图 import dot,poly,rect,label,fmt,line,g,tag,fillgeo,use,defs,path,svg
from 布局 import height
from random import Random

paper='#fff9ea'
ink='#193f3c'
chest='#814328'
brick='#9a3d2c'
blue='#1c6067'
pine='#436144'
orange='#d77b35'
def streetpoint(p,r):
    return nearest_points(Point(p),roads[r][1])[1].coords[0]
guild=['N03','N02','03','04']
shops=['L02','L01']
# 平面控制点。异形店面将原有室内活动区与店外凸窗分开绘制。
shapes={
 '03':outline('03'),
 '04':box(49.9,88.6,57.9,96.6),
 'N03':Polygon([(30.4,70.3),(41.6,68.55),(41.6,75.2),(37.4,75.2),(30.4,76.4)]),
 'N02':Polygon([(41.6,68.55),(54,68.55),(54,74.15),(50.8,74.15),(50.8,73.45),(45,73.45),(45,74.1),(41.6,74.1)]),
 'L02':box(101,86,110,93).union(box(101.3,93,103.9,93.85)),
 'L01':box(110,87,119,94).union(Polygon([(116,94),(116.4,94.82),(118.1,94.82),(118.55,94)]))}
doors={'03':(39.8,97.2),'04':(53.9,96.6),'L01':(114.5,94),'L02':(105.5,93),'N03':(39,75.2),'N02':(48,73.45)}
def entry(k):
    x,y=doors[k]
    p=(x,y+1.65)
    return LineString([p,streetpoint(p,blocks[k][5])])
def above(x,r):
    return next((x,a[1]+(b[1]-a[1])*(x-a[0])/(b[0]-a[0])) for a,b in zip(roads[r][2],roads[r][2][1:]) if min(a[0],b[0])<=x<=max(a[0],b[0]) and a[0]!=b[0] and (r!='环湖径' or a[1]>75))
lanes=[
 ('拱门巷',2.6,[above(48.6,'邮路'),(48.6,86.8),(48.6,83),above(48.6,'公会后巷')]),
 ('糖窗巷',2.4,[above(120.4,'邮路'),(120.4,91),(120.4,89.5),(122.6,87.3),above(122.6,'环湖径')])]
site=box(50.4,84.3,57.6,88.6)
# 施工占地含围栏、架子与材料，留在主体北侧。
obstacles={**{blocks[k][0]:v for k,v in shapes.items()},
           '接待处工地':site,'东花墙':box(121.65,90.35,122.12,97.2),
           '折角墙':Polygon([(121.65,90.35),(123.86,88.12),(124.3,88.12),(122.12,90.35)]),'上段花墙':box(123.86,85.5,124.3,88.12),'等候凳':box(124.7,91.25,127.6,92.1),
           '公会侧凳':box(41.8,82.6,44.65,83.45),'果酱筐':box(117.1,95.3,118.6,96.55)}
def audit():
    data={'paths':[dict(name=n,width=w,xy=p) for n,w,p in lanes],
          'obstacles':[dict(name=k,xy=list(b.exterior.coords)[:-1]) for k,b in obstacles.items()]}
    for i,(name,w,pts) in enumerate(lanes):
        strip=LineString(pts).buffer(w/2)
        for k,b in obstacles.items():
            overlap=b.intersection(strip).area
            assert overlap<.0001,(k,name,overlap)
        other='环湖径' if i else '公会后巷'
        print(name,fmt(LineString(pts).length),[(p,round(height(r,Point(p)),3)) for p,r in [(pts[0],'邮路'),(pts[-1],other)]])
    for k,b in shapes.items():
        assert b.intersection(street).area<.001,(k,'占路')
        assert b.distance(Point(doors[k]))<.001,k
        x,y=entry(k).coords[0]
        pad=box(x-1.5,y-1,x+1.5,y+1)
        for j,c in obstacles.items():
            assert pad.intersection(c).area<.001,(k,j,'门坪')
            assert entry(k).buffer(.9).intersection(c).area<.001,(k,j,'入口')
        for j,c in shapes.items():
            if k!=j:assert b.intersection(c).area<.001,(k,j)
        print(k,'旧',blocks[k][1:5],'新',b.bounds,'停靠',fmt(x),fmt(y),'标高',fmt(height(blocks[k][5],Point(entry(k).coords[-1]))),'距路',round(pad.distance(street),2))
    for k,b in obstacles.items():
        assert not b.intersection(street).area>.0001,(k,'占街',b.intersection(street).area)
    for name,w,pts in lanes:
        pathline=LineString(pts)
        for side in [-.48,.48]:
            walk=pathline.offset_curve(side).buffer(.4)
            assert all(walk.intersection(ob).area<.0001 for ob in obstacles.values())
        for k in doors:
            x,y=entry(k).coords[0]
            assert box(x-1.5,y-1,x+1.5,y+1).intersection(pathline.buffer(w/2)).area<.0001,k
    (here/'街巷.json').write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding='utf-8')
if __name__=='__main__':audit()
def patterns():
    s=defs()
    for key,base,c1,c2 in [('slate','#698681','#476668','#99b5a7'),('rust','#c56a46','#a34530','#e69660'),
                           ('pink','#c96863','#913f42','#ea8e72'),('jade','#48928c','#346668','#68aca3'),
                           ('ochre','#c88a44','#9a572d','#e3b967'),('blue','#487498','#354c68','#749bb1')]:
        s+=f'<pattern id="{key}" width=".84" height=".64" patternUnits="userSpaceOnUse">'
        s+=rect(0,0,.84,.64,base)+path('M0 .29 H.84 M0 .61 H.84 M.41 0V.28 M.82 .32V.6','none',c1,.045)
        s+=path('M0 .05H.84 M0 .36H.84','none',c2,.038)+'</pattern>'
    for key,swatch in [('stone',['#dbbd8d','#d5b888','#e5ce9e','#cbb182','#dfc59a','#ceb889']),
                       ('patch',['#bab49a','#cdc4ac','#b7b5a6','#a8a78d','#d2c8a9'])]:
        rng=Random(712)
        p=rect(0,0,6,4,'#a99673')
        for j in range(8):
            x=-.5 if j%2 else 0
            for i in range(7):
                p+=rect(x+.02,.5*j+.014,.961,.466,rng.choice(swatch),r=.068)
                x+=1
        s+=f'<pattern id="{key}" width="6" height="4" patternUnits="userSpaceOnUse">'+p+'</pattern>'
    return '<defs>'+s+'</defs>'
def roof(shape,color):
    x,y,r,b=shape.bounds
    mid=shape.centroid
    s=fillgeo(shape,'url(#'+color+')','#5c4333',.135)
    shade=shape.intersection(box(x-1,mid.y,r+1,b+1))
    s+='<g opacity=".19">'+fillgeo(shade,'#3e2e24')+'</g>'
    s+=line([(x+.14,mid.y),(r-.14,mid.y)],'#67442c',.23)+line([(x+.14,mid.y-.055),(r-.14,mid.y-.055)],'#f5cd91',.075)
    return s
def chimney(x,y):
    return rect(x+.15,y+.18,.79,.87,'#593d32',r=.1)+rect(x,y,.76,.76,'#fed89e','#794326',.1,.07)+rect(x+.15,y+.15,.46,.46,'#513931')
def awning(x,y,w,c):
    s=rect(x,y,w,.62,c,'#814d36',.06)
    n=round(w/.33)
    for i in range(n):
        co=paper if i%2 else c
        s+=rect(x+i*w/n,y,w/n,.48,co)+dot(x+(i+.5)*w/n,y+.5,.5*w/n,co)
    return s
def pin(x,y,n):
    return dot(x+.06,y+.09,.61,ink)+dot(x,y,.59,brick,paper,.08)+label(x,y+.27,n,.78,paper)
def bench(x,y):
    s=''
    for i in range(4):s+=rect(x,y+i*.19,2.85,.17,'#c58749',chest,.036)
    for i in [.22,2.55]:s+=rect(x+i,y-.05,.14,.87,chest)
    return s
def flowers(x,y,w):
    s=rect(x,y,w,.57,'#755436',r=.06)
    for j in range(int(w*4)):
        s+=dot(x+.16+j*.25,y+.24,.25,'#638441')+dot(x+.16+j*.25,y+.17,.115,['#ffce60','#fff2c2','#f38877'][j%3])
    return s
def buildsite():
    s=fillgeo(site,'#cfad74',chest,.12)
    # 只有东半段已上瓦。西段可见屋架和斜撑。
    for xx in (50.67,52.3,54,55.7,57.35):
        s+=line([(xx,84.5),(xx,88.43)],'#89522b',.19)
        for yy in (84.54,86.51,88.39):s+=rect(xx-.14,yy-.14,.28,.28,'#ffd688','#72452b',.05)
    for yy in (84.54,86.51,88.39):s+=line([(50.52,yy),(57.48,yy)],'#a86a35',.19)
    for xx in (50.68,52.36):
        for yy in (84.6,86.52):s+=line([(xx,yy),(xx+1.6,yy+1.85)],'#905433',.118)
    s+=poly([(54.1,84.53),(57.41,84.53),(57.41,88.5),(55.14,88.5),(55.14,87.3),(54.6,87.3),(54.6,86.4),(54.1,86.4)],'url(#rust)',chest,.09)
    s+=line([(54.3,86.45),(57.43,86.45)],'#f1b269',.22)
    for j in range(4):s+=rect(51.5,87.3+.21*j,2.2,.18,'#f8cb85',chest,.04)
    return s
def district(which,oldview=False):
    a=which==0
    keys=guild if a else shops
    s=rect(0,0,272,214,'#c4d28a')
    rng=Random(778)
    x0,y0=(26,65) if a else (96,79)
    for _ in range(500):
        s+=dot(x0+rng.random()*38,y0+rng.random()*42,rng.uniform(.035,.12),rng.choice(['#99b267','#e5e9ae','#c9df8e']))
    s+=fillgeo(wet,'#60b7b0','#438779',.2)
    if a:
        s+=fillgeo(box(31,83.5,59,101.4),'#e8cf99')+fillgeo(box(29,68,55,78.1),'#d8c788')
        s+=fillgeo(box(32,97.3,59,100.8),'url(#stone)')
    else:
        s+=fillgeo(box(99.6,85.5,120,98.5),'#d7c58c')
        s+=fillgeo(box(99.6,94.1,121,98.8),'url(#stone)')
        s+=fillgeo(box(122.15,89,128,95),'#e2cb97')
    s+=fillgeo(street,'url(#stone)','#9e8058',.08)
    for i in range(2):
        s+=line([(x,y+i*.92-.47) for x,y in roads['邮路'][1].coords],'#b1936b',.075,'.45 .15')
    if not oldview:
        name,w,p=lanes[which]
        s+=fillgeo(LineString(p).buffer(w/2),'url(#patch)','#8b825e',.06)
        if a:
            for j in range(10):
                yy=87.1+j*.51
                s+=line([(47.4,yy),(49.8,yy)],'#7e7055',.079)
                s+=line([(47.4,yy-.09),(49.8,yy-.09)],paper,.052)
        else:
            for x0,y0,count in [(120.4,91.4,7),(122.6,84.85,7)]:
                for j in range(count):
                    yy=y0+j*.36
                    s+=line([(x0-1.11,yy),(x0+1.11,yy)],'#7e7055',.077)
                    s+=line([(x0-1.11,yy-.07),(x0+1.11,yy-.07)],paper,.047)
        # 旧街的补石、车辙和墙根水沟，均为地面纹理。
        for X,Y in ([(36,102.2),(51.3,104),(58.9,82.6),(32,80.8)] if a else [(102.7,100.1),(117.1,100.6),(126.7,101.8)]):
            s+=poly([(X-1,Y-.5),(X+1,Y-.5),(X+1,Y),(X+2,Y),(X+2,Y+.52),(X-.5,Y+.52),(X-.5,Y)],'url(#patch)','#a59373',.05)
    # 房前短路与现有街区采用同一坐标。
    for k in keys:
        branch=turn(k,trial.get(k,0))[4] if oldview else entry(k)
        s+=line(branch.coords,'#bf9865',1.9)+fillgeo(branch.buffer(.9),'url(#stone)')
    for x,y,i,r in ([(29.8,88,0,.92),(58.3,75.4,1,1.4),(57.9,71.5,3,1.95),(60.1,97,1,.85),(30.9,97.2,2,.75),(40.4,83.24,3,1)] if a else [(99.6,82,3,1.3),(112.7,82,1,1.56),(115.7,85,3,.8),(126,89.3,2,1.38),(124.3,94.1,1,.73)]):
        s+=use('t'+str(i),x,y,r)
    if oldview:
        for k in keys:
            x,y,w,h=blocks[k][1:5]
            s+=f'<g transform="rotate({trial.get(k,0)} {x+w/2} {y+h/2})">'+house(k)+'</g>'
        return s
    if a:
        s+=roof(shapes['03'],'jade')+roof(box(32.3,85.2,36.1,97.2),'slate')
        s+=roof(box(43.6,85.2,47.3,97.2),'slate')
        s+=poly([(37.3,97.18),(39.8,95.3),(42.3,97.18)],'url(#ochre)',chest,.09)
        s+=roof(shapes['N03'],'ochre')+roof(shapes['N02'],'blue')
        s+=roof(box(51,68.55,54,74.15),'slate')
        s+=roof(shapes['04'],'rust')+buildsite()
        s+=awning(50.2,96.63,2.5,'#ce703d')+flowers(55.2,96.75,2.2)
        s+=flowers(33.3,97.4,2.5)+flowers(43,97.4,2.8)
        s+=awning(32,76.1,4,'#b34c31')
        s+=bench(41.8,82.6)
        for x,y in [(33,86),(46,86.1),(56.4,89.1),(32.4,70.7),(52,68.95)]:s+=chimney(x,y)
        s+=line([(42,75.3),(46.1,75.6)],chest,.08)
        for j,c in enumerate(['#68a7ad','#c47972','#eddc8e','#587ba0']):
            s+=rect(42.15+j,75.38+j*.065,.76,.93,c,ink,.04)
        for xx in (47.38,49.82):
            s+=line([(xx,85.5),(xx,96.56)],'#655d4a',.1)
        # 拱门架在两墙间，地面全宽留给通行。
        s+=rect(47.3,94.9,2.6,.65,'url(#rust)',chest,.09)
        for x in (47.3,49.9):s+=dot(x,95.2,.13,chest)
        s+=line([(48.6,101.8),(48.6,78.55)],blue,.17,'.4 .29')
        for y in [96.4,85.6,80.3]:s+=poly([(48.6,y-.34),(48.3,y+.21),(48.9,y+.21)],blue)
        for x,y,text in [(39.85,91.1,'冒险者公会'),(53.9,92.65,'失物接待处'),(36,73.45,'麦粉铺'),(47.35,71.2,'染坊')]:
            s+=tag(x,y,text,1.02,ink)
        s+=tag(54,86.55,'扩建中',.8,chest)
        s+=label(39,80.85,'公会后巷  3 m',.92,ink,halo=paper,b=.24)
        s+=label(37.8,103.3,'邮路  5 m',1,ink,halo=paper,b=.26)
        s+=g(label(0,.27,'拱门巷  2.6 m',.85,ink,halo=paper,b=.25),48.6,90.34,1,-90)
        s+=pin(50.6,95.3,1)+pin(57.2,85,2)+pin(42,72.7,3)
    else:
        s+=roof(box(101,86,110,93),'blue')+roof(box(110,87,119,94),'pink')
        s+=roof(box(101.3,92.25,103.9,93.85),'ochre')
        s+=poly([(116,93.44),(118.55,93.44),(118.55,94),(118.1,94.82),(116.4,94.82),(116,94)],'url(#jade)',ink,.07)
        s+=chimney(101.4,86.4)+chimney(117.55,87.4)
        s+=awning(106.75,93,3,'#267888')+awning(110.3,94,2.88,'#e76a60')
        s+=line([(110,87.1),(110,93.1)],'#5d453d',.18)+flowers(103,95,1)
        s+=rect(117.1,95.3,1.5,1.25,'url(#board)',chest,.09)
        for xx in (117.44,118.16):
            for yy in (95.62,96.2):s+=dot(xx,yy,.25,'#de6651',chest,.05)
        for k in ('东花墙','折角墙','上段花墙'):s+=fillgeo(obstacles[k],'url(#stone)',pine,.11)
        s+=line([(121.9,90.5),(124.1,88)],pine,.2)
        s+=bench(124.7,91.3)+flowers(124.95,92.4,2.45)
        for xx in (102.5,111.7):s+=use('t2',xx,96.7,.88)
        s+=line(lanes[1][2],blue,.16,'.4 .28')
        for x,y in [(120.4,97.3),(120.4,90.6),(122.6,84.8)]:s+=poly([(x,y-.35),(x-.31,y+.21),(x+.31,y+.21)],blue)
        s+=tag(105.5,89.5,'玩具店',1.13,ink)+tag(114.5,90.5,'甜品店',1.13,ink)
        s+=label(109.3,100.84,'老街  5 m',1,ink,halo=paper,b=.23)
        s+=label(120,82.5,'环湖径  3.2 m',.91,ink,halo=paper,b=.2)
        s+=g(label(0,.27,'糖窗巷  2.4 m',.81,ink,halo=paper,b=.22),120.42,93.55,1,-90)
        s+=pin(110,88.1,1)+pin(121.87,88.53,2)+pin(126.9,90.57,3)
    for k in keys:
        x,y=doors[k]
        s+=rect(x-.9,y-.12,1.8,.24,paper,ink,.05)+poly([(x,y+.17),(x-.29,y+.56),(x+.29,y+.56)],ink)
    return s

def sheet(i):
    a=not i
    name='公会后面，多了一条穿街小巷' if a else '两间小店，一条通往湖边的近路'
    rows=([('从拱门穿过去','公会与接待处之间原来只隔 0.7 米。','东移接待处，拱下留 2.6 米净宽。'),
           ('抬头能看见屋架','失物接待处往后扩一间储藏室。','半边屋顶铺了瓦，余下的木料堆在围栏内。'),
           ('跟着外墙认街口','麦粉铺沿坡收成斜边，染坊后退一小截。','两家贴着一面墙，晾布留在染坊门边。')] if a else
          [('共墙，门脸错开','两店原来相隔 2 米，现在门面错开 1 米。','玩具橱窗直角挑出，甜品店用折角玻璃窗。'),
           ('沿花墙转个弯','两段石阶之间留一段平路。','往上听见水声，转出去就到环湖径。'),
           ('坐在小巷旁边','把长凳放进墙后的小院，留出过路空间。','午后可以在这里歇脚，等朋友吃完甜品。')])
    W=2000;H=1540 if a else 1340
    x0,y0,dx,dy=(26,65,37,42) if a else (96,78.8,36,26.2)
    s=rect(0,0,W,H,paper)+rect(0,0,W,12,ink)+patterns()
    s+=label(58,82,name,49,ink,'start')+label(61,131,'磨坊镇    /    街巷局部试排      ·      '+('01    拱门巷' if a else '02    糖窗巷'),25,brick,'start')
    s+=label(1940,78,'北 ↑    /    单位 米',26,ink,'end')+label(1940,128,'图纸提案   ·   未改游戏',23,pine,'end')
    def panel(x,y,scale,old,cut):
        X,Y,w,h=cut
        key='old' if old else 'rebuilt'
        return f'<clipPath id="{key}">'+rect(x,y,w*scale,h*scale,'white',r=6)+'</clipPath>'+f'<g clip-path="url(#{key})">'+g(district(i,old),x-X*scale,y-Y*scale,scale)+'</g>'+rect(x,y,w*scale,h*scale,'none',ink,2,6)
    Z=30 if a else 36
    side=1220 if a else 1410
    s+=panel(58,165,Z,False,(x0,y0,dx,dy))
    s+=scale_bar(87,165+dy*Z-26,5,Z)
    s+=label(side,199,'改前    /    第五版顺街试排',27,ink,'start')
    s+=panel(side,226,16 if a else 14.5,True,(26,67.5,37,37) if a else (96,80,36,23.5))
    Y=886 if a else 639
    for j,(title,b,c) in enumerate(rows):
        yy=Y+j*(159 if a else 153)
        s+=g(pin(0,0,j+1),side+17,yy-7,29)
        s+=label(side+55,yy,title,30,ink,'start')
        s+=label(side,yy+48,b,23,ink,'start',500)+label(side,yy+84,c,23,ink,'start',500)
    base=H-62
    s+=line([(58,base-23),(1940,base-23)],'#c0b692',1.6)
    s+=label(60,base+19,'虚线为可走路线     /     白色短线为入口     /     门宽 1.8 米     /     地面深色石块为修补处',23,ink,'start',500)
    s+=label(1935,base+19,'拱下净高暂取 3.2 米' if a else '从老街上行约 2.04 米',24,brick,'end')
    if not a:
        s+=label(63,1183,'玩具店、甜品店各保留 9 × 7 米室内，新增的凸窗不占巷道。两扇门都朝向老街。',25,ink,'start',500)
    doc=svg(W,H,s)
    (here/(lanes[i][0]+'.png')).write_bytes(resvg_py.svg_to_bytes(svg_string=doc,zoom=1.18))
    (here/(lanes[i][0]+'预览.png')).write_bytes(resvg_py.svg_to_bytes(svg_string=doc,zoom=.68))
if __name__=='__main__':
    for i in [0,1]:sheet(i)
