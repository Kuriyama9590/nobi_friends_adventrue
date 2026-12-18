"""输出定位尺寸底图、标高剖面、离线索引和量尺表。"""
from 制图 import *
from html import escape
from itertools import combinations
from shapely.ops import substring

def level(k):
    return high(blocks[k][5],Point(entries[k].coords[-1]))
def pos(p):return '，'.join(fmt(v) for v in p)
kinds={'入':'可进','船':'甲板与船舱','近':'外景近看','门':'门前互动','摊':'摊前近看','景':'露天互动'}
def purpose(k):
    return {'01':'接粮、操作进水柄','02':'辨钟绳、登楼回望','03':'登记小队、合影','04':'认领围巾','05':'试吃、起名、上阁楼看信','06':'旅客名册、驿站回铃','07':'两侧木廊入户、学绳结','08':'西边登船、掀帘进舱','09':'称麦、接货','10':'换马装车','11':'摊春饼','12':'拓印芽纹','13':'听三只风铃','14':'模拟找零','15':'装五袋栗子','16':'用栗子换玩具','17':'冰市名册、独立回铃','18':'捡落果','19':'围坐分饼','20':'蹲下听水','21':'跳上凳子钓鱼','22':'观察渠流','23':'树洞读信'}.get(k,'敲门送春饼' if blocks[k][-1]=='门' else '看招牌与陈列')
items=[]
for k,(a,x,y,w,h,r,n,t) in blocks.items():
    dr='西' if k in ('08','21') else ('北' if k in ('19','22') else '南')
    door=entries[k].coords[0]
    how='露天' if n==0 else str(n)+' 层'
    if k=='08':how='甲板＋舱'
    items.append(dict(id=k,name=a,x=x,y=y,w=w,h=h,road=r,floors=how,kind=kinds[t],z=fmt(level(k)),direction=dr,door=pos(door),action=purpose(k)))
def audit():
    assert street.geom_type=='Polygon'
    decks=union_all([LineString([u,v]).buffer(roads[r][0]/2+.05) for a,r,u,v in bridges])
    assert street.intersection(wet).difference(decks).area<.001
    for k,j in combinations(solid,2):
        assert not solid[k].intersection(solid[j]).area,(k,j)
    for k,b in solid.items():
        assert b.intersection(street).area<.001,k
        if k!='08':assert not b.intersection(wet).area,k
    for k,l in {**entries,**extra}.items():
        assert l.intersects(street),k
        for j,b in solid.items():assert strip(k,l).intersection(b).area<.001,(k,j)
        if k in blocks:
            p=Point(l.coords[0])
            assert p.distance(street)>.4 and p.distance(wet)>.4,k
            if k not in ('07','08','22'):assert strip(k,l).intersection(wet).area<.001,k
    for k,(t,x,y,w,h) in objects.items():
        a=box(x-w/2,y-h/2,x+w/2,y+h/2)
        assert a.intersection(street).area<.001 and not any(a.intersects(b) for b in solid.values()),k
    for x,y,r in [(142,76,4),(127,52,3.6),(108,79,2.25)]:
        assert Point(x,y).distance(street)>r
    people=[(112.5,30.7),(114,31.2),(124.4,30.8),(126,31.5)]+[(117.8+j*.92,32.7) for j in range(5)]
    assert min(dist(x,y) for x,y in combinations(people,2))>=.8
    assert all(Point(x).distance(street)>.4 for x in people)
    for a in items:
        x,y=entries[a['id']].coords[0]
        assert 0<x<W and 0<y<H
    print('核对通过',len(items),'处，',len(roads),'条路，',len(bridges),'处桥面。')
def measure():
    s=rect(0,0,W,H,'#f6f1dc')+fillgeo(wet,'#abdad6','#5c9d96',.14)
    for i in range(0,W,10):
        s+=line([(i,0),(i,H)],'#cccbb4',.06)+label(i+1.7,2,i,1.18,green)
    for i in range(0,H,10):
        s+=line([(0,i),(W,i)],'#cccbb4',.06)+label(1.6,i+1.45,i,1.18,green)
    s+=fillgeo(street,'#e9d6ad','#b4945f',.1)
    for k,l in {**entries,**extra}.items():
        s+=fillgeo(strip(k,l),'#fbdeb4','#b49163',.08)
    for k,r,p,q in bridges:s+=line([p,q],'#b99566',roads[r][0])
    for k,(w,l,pts) in roads.items():
        d=l.length*.48
        if k=='环湖径':d=30
        if k=='邮路':d=129
        if k=='麦田街':d=236
        p=l.interpolate(d)
        q=l.interpolate(d+.1)
        ang=atan2(q.y-p.y,q.x-p.x)*180/pi
        if ang>90:ang-=180
        if ang<-90:ang+=180
        s+=g(label(0,.5,k+' '+fmt(w),min(1.52,w*.46),ink,halo=cream,b=.23),p.x,p.y,1,ang)
    for i in items:
        k,t,x,y,w,h=i['id'],i['name'],i['x'],i['y'],i['w'],i['h']
        c={'门':'#78925b','近':'#ad583b','入':sea,'船':sea,'景':green,'摊':red}[blocks[k][-1]]
        s+=rect(x,y,w,h,'#fffdf4',c,.2,.14)
        sz=min(1.25,w/(len(t)+.5),h*.18)
        for j,name in enumerate([k+' '+(str(blocks[k][6])+'F' if blocks[k][6] and k!='08' else ''),t,f'{w}×{h}','+'+i['z']]):
            s+=label(x+w/2,y+h/2+(j-1.5)*sz*1.26+.35*sz,name,sz,c if j==0 else ink)
        a,b=entries[k].coords[0]
        s+=dot(a,b,.4,c,cream,.08)
    s+=dot(142,76,4,'#97d6d0',sea,.16)+label(142,76.4,'喷泉 Ø8',1.2)
    s+=dot(127,52,3.6,'#edc495',red,.16)+label(127,52.35,'亭 Ø7.2',1.2)
    s+=label(128,64,'花湖  +6.00',2.2,sea)+label(128,115,'老树广场',2.1)
    s+=rect(111,47,4,4,'none',red,.18)
    s+=rect(105,77,6,4,'#fff8ed',red,.15)+label(108,79.5,'秋千 6×4',1.08)
    for k,(t,x,y,w,h) in objects.items():s+=rect(x-w/2,y-h/2,w,h,'#cc7350',red,.15)+tag(x,y,k,1.2,red)
    b=mapdoc(s).replace('磨坊镇  /  山谷里的家','逐栋量尺  /  位置与入口').replace('01   /   镇心与两岸','03   /   网格 10 米    ·    编号与楼层、名称、宽 × 深、门前标高    ·    圆点为停靠位').replace('可进入 · 面包房为红顶','可进入 · F 为层数').replace('编号与逐栋尺寸见查图页','路名旁数字为净宽')
    (folder/'逐栋量尺.svg').write_text(b,encoding='utf-8')
def profiles():
    s=rect(0,0,1680,1060,cream)+rect(0,0,1680,10,ink)
    s+=label(54,76,'从阁楼下山，到湖边坐坐',46,ink,'start')+label(1624,70,'04    /    花湖坡高差提案',26,red,'end')
    s+=label(55,123,'沿实际步道展开，纵向放大。标高以北桥常水为零，长度与高差均为米。',23,green,'start',500)
    half=roads['环湖径'][1]
    start=half.project(Point(113,49))
    end=half.project(Point(131,85))
    points=[(0,9.2,'店门'),(5.35,9.2,'花巷'),(5.35+roads['花阶'][1].length,7.2,'平台')]
    for p,t in [((127,46),'临湖游廊'),((150,52),'廊尾'),((155,65),'过溪'),((143,83),'喷泉旁'),((131,85),'正门')]:
        pt=Point(p)
        points.append((points[2][0]+half.project(pt)-start,high('环湖径',pt),t))
    points.append((points[-1][0]+roads['正门花阶'][1].length,4,'老街'))
    for y in range(4,10):
        yy=605-(y-4)*61
        s+=line([(83,yy),(1610,yy)],'#d5ccb1',1.5,'5 8')+label(72,yy+6,'+'+str(y),18,green,'end')
    p=[(110+d*1460/points[-1][0],605-(v-4)*61) for d,v,t in points]
    s+=poly([p[0],*p,(p[-1][0],644),(110,644)],'#c6d992')+line(p,green,6)
    for j,((x,y),(d,v,t)) in enumerate(zip(p,points)):
        ty=y-48-(j%2)*61
        s+=line([(x,ty+10),(x,y)],green,1.7)+dot(x,y,8,red,cream,2)
        s+=label(x,ty-10,t,22)+label(x,ty+19,'+'+fmt(v),18,red,halo=cream,b=4)
        s+=label(x,682+(j%2)*22,fmt(d),18)
    s+=label(55,741,'累计水平距离',20,green,'start')
    s+=label(1625,741,'此处选顺时针绕湖，西岸也能通行。',21,green,'end',500)
    for i,(title,t1,t2) in enumerate([('01  花阶','净宽 3.2，下降 2.0','坡脚留 4 × 4 的错身平台。'),('02  游廊','柱内净宽 3.2，湖面 +6.00','亭子伸向水面，座位避开通道。'),('03  正门花阶','净宽 3.6，下降 2.1','推货车绕面粉坡，不走花阶。')]):
        X=54+533*i
        s+=rect(X,796,505,198,'#f3e7c9',r=12)+label(X+21,851,title,29,red,'start')+label(X+21,909,t1,24,ink,'start')+label(X+21,954,t2,22,ink,'start',500)
    render('从家到老街',svg(1680,1060,s))
def table():
    md=['# 磨坊镇第四版 · 逐栋与道路量尺','','[总图](山谷总图.png)　·　[逐栋量尺图](逐栋量尺.svg)　·　[离线看图页](看图.html)　·　[楼层与甲板](../关键建筑与船舱.svg)','',
    '西北角为（0，0），向东、南为正。单位米。标高以北桥常水为零。点位、功能和尺寸为布局提案。首层按标出的单门进出，门净宽 1.8，门外预留宽 3、深 2 的停靠区，船和钓台的西侧接板按临水方向调整。五人按单人脚底直径 0.8 比较。门旁支路净宽 1.8，船娘家木廊 2.4。坐标为门外停靠中心。支路原则上接平主路，木廊东端另做缓接。','',
    '## 逐栋与露天地点','','|编号|名称|西北角|宽 × 深|楼层|方式|停靠|标高|接街|用途|','|---|---|---|---|---|---|---|---|---|---|']
    for i in items:
        md.append('|{id}|{name}|{x}，{y}|{w} × {h}|{floors}|{kind}|{direction} {door}|+{z}|{road}|{action}|'.format(**i))
    md.extend(['','## 物件与回铃','','|编号|地点|中心|宽 × 深|','|---|---|---|---|'])
    for k,(t,x,y,w,h) in objects.items():md.append(f'|{k}|{t}|{x}，{y}|{w} × {h}|')
    md.extend(['','## 道路与高差','','折点为东、南、标高。水平长度沿中心线累加。最陡段按相邻折点高差除以水平距离，阶梯列出整段升降，踏步详图另做。','',
    '|道路|净宽|水平长度|最陡段或阶梯|中心线折点|','|---|---|---|---|---|'])
    for name,(w,l,p) in roads.items():
        grade=max(abs(u[2]-v[2])/dist(u[:2],v[:2]) for u,v in zip(p,p[1:]))
        note='阶梯 '+fmt(p[-1][2]-p[0][2])+' 米' if '阶' in name else f'{grade:.1%}'
        md.append(f'|{name}|{w}|{fmt(l.length)}|{note}|'+ ' → '.join(pos(x) for x in p)+'|')
    md.extend(['','## 桥板与水系','','|桥|所接道路|净宽|桥面水平长度|起端|末端|','|---|---|---|---|---|---|'])
    for k,r,a,b in bridges:md.append(f'|{k}|{r}|{roads[r][0]}|{fmt(dist(a,b))}|{pos(a)}|{pos(b)}|')
    md.extend(['','北桥与南桥桥面分别为 +1.80、+1.70。磨溪从钟楼东边下山，水轮在磨坊东侧，轮下常水暂取 +7.98，轮后过桥跌水，旧渠经船娘家汇入主河。花湖暂取 +6.00，拟由山坡渗泉补水，经花溪桥下向东跌入主河。过水断面、桥梁结构、汛期淹没线及疏渠救援动线待做专项图。'])
    (folder/'量尺表.md').write_text('\n'.join(md)+'\n',encoding='utf-8')
    points=list(items)
    for k,name,x,y,w,h,z,note in [
      ('P1','五人水轮喷泉',138,72,8,8,'6.4','五只分踏五块踏板。换领踩的伙伴，尝试一齐喷水或依次掀起一圈水花。'),
      ('P2','长椅秋千',105,77,6,4,'6.7','两只坐下，三只轮流轻推。按一次换人，停稳后归队。'),
      ('P3','湖亭',123.4,48.4,7.2,7.2,'7.2','从廊中向南走进亭里，在靠水的长椅上避雨、聊天、看鱼。'),
      ('P4','临湖游廊',113,44.4,28,4,'7.2','全长约 38.65 米，柱内留 3.2 米净宽。街坊在廊侧停步，阶脚平台留给转身。'),
      ('P5','紫藤花架',102,49,4,3,'7.1','晴天坐下找邻居聊天。雨天到游廊，看上次的熟人有没有留座。')]:
        points.append(dict(id=k,name=name,x=x,y=y,w=w,h=h,road='环湖径',floors='露天',kind='公园互动',z=z,direction='临近步道',door='按原路返回',action=note))
    page=(folder/'看图模板.html').read_text(encoding='utf-8')
    (folder/'看图.html').write_text(page.replace('/*DATA*/[]',json.dumps(points,ensure_ascii=False,separators=(',',':'))),encoding='utf-8')
if __name__=='__main__':
    audit()
    measure()
    profiles()
    table()
    draw()
