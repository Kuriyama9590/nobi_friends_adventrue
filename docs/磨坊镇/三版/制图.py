"""在本目录执行 python 制图.py 。图纸使用量尺.py 的坐标，输出静态图与离线查图页。
依赖 numpy、scipy、contourpy、resvg-py、Shapely、微软雅黑。全程无窗口、无音频。
"""
from math import cos,sin,pi
from random import Random
from shapely import prepare, contains_xy
from html import escape as esc
import contourpy
import numpy as np
from scipy.interpolate import LinearNDInterpolator
from scipy.ndimage import gaussian_filter
import resvg_py
from 量尺 import *

ink,cream,teal,rust,gold="#183f3c","#fcf7e8","#176160","#a7452f","#dc9a3f"
blue,home,plum="#215979","#41613d","#744063"
kinds={"入":blue,"近":rust,"门":home,"物":plum}
paper="#fffdf4"
def num(x):
    return f"{x:.2f}".rstrip("0").rstrip(".")
def attr(fill,c,w):
    return f'fill="{fill}"'+(f' stroke="{c}" stroke-width="{num(w)}"' if c else '')
def rects(x,y,w,h,f,c=None,v=.1,r=0):
    return f'<rect x="{num(x)}" y="{num(y)}" width="{num(w)}" height="{num(h)}" rx="{num(r)}" {attr(f,c,v)}/>'
def dot(x,y,r,f,c=None,v=.1,ry=None):
    return f'<ellipse cx="{num(x)}" cy="{num(y)}" rx="{num(r)}" ry="{num(ry or r)}" {attr(f,c,v)}/>'
def path(d,f="none",c=None,w=.12,extra=""):
    return f'<path d="{d}" {attr(f,c,w)} {extra}/>'
def xy(ps):
    return " ".join(num(p[0])+","+num(p[1]) for p in ps)
def line(ps,c,w=.12,dash="",f="none"):
    return path("M"+xy(ps),f,c,w,f'stroke-dasharray="{dash}"' if dash else "")
def label(x,y,s,size,c=ink,weight=600,a="middle",halo="",sw=.38):
    edge=f' stroke="{halo}" stroke-width="{sw}" paint-order="stroke"' if halo else ""
    return f'<text x="{num(x)}" y="{num(y)}" font-size="{num(size)}" text-anchor="{a}" fill="{c}" font-weight="{weight}"{edge}>{esc(str(s))}</text>'
def group(s,x=0,y=0,z=1,extra=""):
    return f'<g transform="translate({num(x)} {num(y)}) scale({num(z)})" {extra}>{s}</g>'
def symbol(id,x,y,z=1):
    return f'<use xlink:href="#{id}" transform="translate({num(x)} {num(y)}) scale({num(z)})"/>'
def bound(g,f,c=None,w=.1,r=0):
    x,y,u,v=g.bounds
    return rects(x,y,u-x,v-y,f,c,w,r)
def svg(w,h,content):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="{w}" height="{h}" viewBox="0 0 {w} {h}" font-family="Microsoft YaHei, sans-serif" stroke-linejoin="round" stroke-linecap="round">'
            +'<title>磨坊镇 · 第三版布局提案</title>'+content+'</svg>')
def png(name,content,zoom=1):
    (folder/(name+".png")).write_bytes(resvg_py.svg_to_bytes(svg_string=content,zoom=zoom))
def defs():
    s='<defs><clipPath id="bounds">'+rects(0,0,180,136,"white")+'</clipPath>'
    s+='<pattern id="rake" width=".7" height="1" patternUnits="userSpaceOnUse" patternTransform="rotate(14)">'+rects(0,0,.7,1,"#dfb85b")+rects(0,0,.13,1,"#be8d42")+rects(.16,0,.15,1,"#f3d27d")+'</pattern>'
    s+='<pattern id="tile" width="1.2" height=".7" patternUnits="userSpaceOnUse">'+path('M0 0H1.2M0 .35H1.2M0 0V.35M.6 .35V.7','none','#fff2bd',.05)+'</pattern>'
    for k,(dark,light,hi) in enumerate([("#28594b","#468264","#7dab6b"),("#376b46","#7fad51","#b9cb69"),("#4c6d41","#a5b75c","#d7d477"),("#4d7246","#84a846","#b3c652")]):
        tree=dot(.19,.33,1.04,"#496541",ry=.92)
        for j in range(3):
            pts=[]
            for i in range(24):
                t=i*pi/12
                r=(1-.23*j)*(1-.16*(i%2) if k==0 else 1+.06*sin(6*t)+.055*sin(3*t))
                pts.append((cos(t)*r-.08*j,sin(t)*r-.1*j))
            tree+=path("M"+xy(pts)+"Z",[dark,light,hi][j])
        if k==3:
            for x,y in [(-.63,.1),(.26,.38),(.4,-.45),(-.38,-.61)]:
                tree+=dot(x,y,.125,"#c44327")
        s+=f'<g id="tree{k}">'+tree+'</g>'
    return s+'</defs>'

def terrain():
    # 平滑插值只用于表现坡面趋势。路面、平台与桥面使用表内点高。
    pts=[(-10,-10,11),(-8,32,7.4),(-6,69,4),(-5,108,3.4),(-5,144,5),
         (18,-6,8.6),(33,0,8.1),(42,2,6),(53,-7,5.7),(77,-5,4.7),(96,-6,3),
         (110,-4,.7),(135,-6,3.3),(158,-8,4.4),(189,-7,5),(187,36,4.3),
         (187,69,3.8),(187,103,3.4),(189,145,3),(146,145,2),(114,144,0),
         (85,144,2),(54,144,3.6),(20,144,3.8),(5,8,8.1),(16,7,7.9),(37,12,7.7),
         (36,23,6.7),(9,30,5.2),(23,30,6.1),(67,26,3.25),(45,80,2.8),(169,84,2.5)]
    for w,p in roads.values():
        pts.extend(p)
    for k,(x,y,z,_) in positions.items():
        if k!="08":
            pts += [(a,b,z) for a,b in blocks[k].exterior.coords[:-1]]
    for x,y in water["主河"][1][::3]:
        pts+=[(x,y,.1-y*.004)]
    a=np.array(pts)
    y,x=np.mgrid[0:136.1:.5,0:180.1:.5]
    z=gaussian_filter(LinearNDInterpolator(a[:,:2],a[:,2])(x,y),3)
    z+=.054*np.sin(x*.67+y*.39)+.04*np.sin(x*.3-y*.55)
    levels=contourpy.contour_generator(x,y,z,fill_type="OuterOffset")
    s=rects(0,0,180,136,"#96c5a5")
    colors=["#aad0a0","#c0d99b","#d1df9d","#e1e4a2","#eddea0","#edd296","#dfbd88","#c9ae7c","#b89d75"]
    for i,v in enumerate(np.arange(.75,9,.25)):
        if i%4==0:
            polys,groups=levels.filled(v,15)
            for p,st in zip(polys,groups):
                d="".join("M"+xy(LineString(p[a:b]).simplify(.16).coords)+"Z" for a,b in zip(st,st[1:]))
                s+=path(d,colors[i//4],extra='fill-rule="evenodd"')
        for p in levels.lines(v):
            s+=line(LineString(p).simplify(.12).coords,"#6d7945" if i%4==0 else "#7b784d",.12 if i%4==0 else .07)
    # 次等高线淡化在底色上，量尺转用高程点读数。
    return s.replace('stroke="#6d7945"','stroke="#6d7945" stroke-opacity=".55"').replace('stroke="#7b784d"','stroke="#7b784d" stroke-opacity=".32"')

def landscapes():
    rng=Random(412)
    s=''
    rows=[[(1,88),(9,90),(10,99),(8,105),(1,104)],[(1,106),(8.5,107),(9,116),(1,114)],
          [(1,116),(11,118),(15,125),(13,134),(1,134)],[(39,119),(47,117),(46,127),(40,130)]]
    for ps in rows:
        s+=path("M"+xy(ps)+"Z","url(#rake)","#a48243",.21)
    avoid=union_all([street,wet,*blocks.values(),*decks.values(),*extras.values(),*pockets.values(),
                     *links.values(),*queue.values(),*stops.values(),*occupied.values(),
                     *[Point(p).buffer(1.4) for p in riverpoints.values()],*[LineString(p).buffer(1.3) for p in sights[1:]]])
    avoid=avoid.union(union_all(list(fences.values())))
    clear=[avoid.buffer(v+.18) for v in (1,1.35,1.8,2.25)]
    for g in clear:
        prepare(g)
    trees=[]
    for i in range(3400):
        x,y=rng.uniform(-1,181),rng.uniform(-1,137)
        edge=min(x,180-x,y,136-y)
        if x<13 and y>87 or 38<x<49 and y>117:
            continue
        if 129<x<170 and y>117:
            continue
        if edge>8 and (x>43 or y>29) and (y<117 or x>46) and rng.random()>.4:
            continue
        r=rng.uniform(.8,2.25) if edge<8 or x<38 and y<29 else rng.uniform(.65,1.48)
        if contains_xy(clear[0 if r<=1 else 1 if r<=1.35 else 2 if r<=1.8 else 3],x,y) or any(dist((x,y),(a,b))<.89*(r+t) for a,b,t,_ in trees):
            continue
        trees.append((x,y,r,rng.choice([0,0,1,2])))
    for i in range(9):
        for j in range(4):
            x,y=127+i*4.2+j*.8,118+j*4.5+.48*sin(i)
            if not contains_xy(clear[2],x,y):
                trees.append((x,y,1.55,3 if (i+j)%3==0 else 1))
    for x,y,r,k in sorted(trees,key=lambda p:p[1]):
        s+=symbol("tree"+str(k),x,y,r)
    for i,p in enumerate(walls):
        s+=line(p,"#785c43",.4)+line(p,"#f4e3b6" if i<6 else "#a4bc5f",.24,".54 .12")
    for i in range(600):
        x,y=rng.uniform(0,180),rng.uniform(0,136)
        if not contains_xy(clear[0],x,y):
            s+=path(f"M{num(x)} {num(y)}l-.22-.34m.22 .34 .11-.52 .16 .36","none","#7e995d",.11)
    return s

def rivers():
    s=""
    for color,add in [("#557f69",.83),("#f8e8bf",.54),("#33859a",0),("#5bafba",-.45),("#83cbd0",-1.3)]:
        for k,(w,p) in water.items():
            s+=line(p,color,w+add)
    rng=Random(4)
    for i in range(240):
        x,y=rng.uniform(95,124),rng.uniform(0,136)
        if Point(x,y).distance(LineString(water["主河"][1]))<7:
            s+=line([(x,y),(x+.1,y+.6),(x-.15,y+1.45)],"#c0e4d4",.1)
    for y in (8,37,72,104,129):
        x=LineString(water["主河"][1]).intersection(LineString([(80,y),(130,y)])).x
        s+=path(f"M{x} {y-1.8}v3m-.72-.85 .72 .85 .72-.85","none","#297383",.24)
    for i in range(6):
        s+=line([(41.6+i*.56,40),(42+i*.56,42.4),(44+i*.53,44)],paper,.18)
    return s


def streets(skip=()):
    s=""
    for name,p in pockets.items():
        s+=bound(p,"#ecd09f","#b08c61",.14,.75)
    for k in ("14","15","16"):
        x,y=sites[k]["x"],sites[k]["y"]
        s+=rects(x-.52,y-.42,sites[k]["w"]+1.8,91.6-y,"#f3ddaf",r=.55)
    for k,g in links.items():
        s+=path("M"+xy(g.exterior.coords)+"Z","#f0d9ab")
    for c,a in [("#af8c62",.37),("#fff3cd",.14),("#f1d3a1",-.19)]:
        for key,(w,p) in roads.items():
            if key in skip:
                continue
            col=c
            if a<0:
                col=("#ffe4ae" if w>=5 else "#f2d3a2" if w>=3.6 else "#ebc792")
            s+=line(p,col,w+a)
    for key,(w,p) in roads.items():
        if w>=5:
            s+=line(p,"#ca995c",.105,".9 .7")
    for y in (() if skip else (26,35)):
        s+=rects(20.8,y,2.4,6,"#dfc8a4","#926a49",.12)
        for j in range(10):
            s+=line([(20.8,y+.6*j),(23.2,y+.6*j)],"#8d6849",.105)
    for name,(x,y,w,d,z,h) in bridges.items():
        s+=rects(x,y,w,d,"#cd9459","#724930",.21)
        horiz=w>d
        for i in range(1,int((w if horiz else d)*2)):
            s+=line([(x+i/2,y),(x+i/2,y+d)] if horiz else [(x,y+i/2),(x+w,y+i/2)],"#986740",.095)
        for offset in (.12,(d if horiz else w)-.12):
            pts=[(x,y+offset),(x+w,y+offset)] if horiz else [(x+offset,y),(x+offset,y+d)]
            s+=line(pts,"#f6d396",.22)
    for k,g in extras.items():
        s+=bound(g,"#a37744","#6e492d",.12,.12)
        if k in ("菜畦","花圃","晾架","柴棚","晒谷架"):
            x,y,a,b=g.bounds
            for i in range(5):
                s+=line([(x+.15,y+(i+.5)*(b-y)/5),(a-.15,y+(i+.5)*(b-y)/5)],"#a4b050" if k in ("菜畦","花圃") else "#ffe3a4",.14)
    for k,g in queue.items():
        s+=bound(g,"#ffe6ad",rust,.09,.2)
    return s

def buildings():
    s=""
    for k,v in sites.items():
        x,y,w,d,z=v["x"],v["y"],v["w"],v["d"],v["z"]
        cx,cy=x+w/2,y+d/2
        name=v["name"]
        color=kinds[v["kind"]]
        a,b=doors[k]
        drawing=""
        if k in ("14","15","16"):
            can={"14":"#198582","15":"#ce4e2d","16":"#5964a4"}[k]
            drawing+=rects(x,y,w,d,cream,"#784621",.16,.25)
            for i in range(5):
                drawing+=rects(x+i*w/5,y,w/10,d,can)
            drawing+=rects(x,y+d-.6,w,.6,"#845437")
        elif k=="08":
            drawing+=path("M99 78H104Q106 78 107 79.75Q106 81.5 104 81.5H99Z","#d6a061","#77432e",.23)
            drawing+=rects(100,78.3,3.5,2.9,"#f9eac5",blue,.14,.4)
        elif k=="20":
            drawing+=dot(cx,cy,3,"#4492a9","#856f53",.52,2)+dot(cx,cy,2,"#89cfd0",ry=1.35)
        elif k in ("23","F1"):
            drawing+=symbol("tree3" if k=="F1" else "tree1",cx,cy,min(w,d)/2)
        elif k=="19":
            drawing+=rects(x,y,w,d,"#a5c474","#6f984e",.16,3)
            drawing+=rects(x+2,y+2,6,4,"#f8dea8","#c56536",.21,.3)
            for i in range(6):
                drawing+=line([(x+2.25+i,y+2),(x+2.25+i,y+6)],"#ce7049",.22)
        elif v["kind"]=="物":
            drawing+=rects(x,y,w,d,plum,cream,.12,.14)
        elif k in ("21","22","13"):
            drawing+=rects(x,y,w,d,"#b77c4a","#683e2a",.19,.2)+rects(x+.1,y+.1,w-.2,d-.2,"url(#tile)")
        else:
            roof={"入":"#327291","近":"#bc6034","门":"#618153"}[v["kind"]]
            drawing+=rects(x+.42,y+.5,w,d,"#77623e",r=.25)
            drawing+=rects(x,y,w,d,color,ink,.16,.22)+rects(x,y,w,d*.48,roof,r=.22)
            drawing+=group(rects(x,y,w,d,"url(#tile)"),extra='opacity=".34"')
            drawing+=line([(x,y),(x+d*.28,cy),(x,y+d)],"#edd6ab",.09)
            drawing+=line([(x+w,y),(x+w-d*.28,cy),(x+w,y+d)],"#edd6ab",.09)
            if k=="01":
                drawing+=rects(41.05,33.82,1.35,4.36,"#92562e","#764129",.15)
                for i in range(7):
                    drawing+=line([(41,34+i*.62),(42.5,34+i*.62)],cream,.11)
            if k=="02":
                for j in [-1,1]:
                    drawing+=dot(cx+2.2*j,y+1.22,.77,"#efc166",ink,.13)
            nm={"03":"公会","04":"失物处","06":"驿站","12":"木刻坊","17":"管事房"}.get(k,name)
            if k.startswith("H"):
                nm=nm.removesuffix("家")
            size=min(1.66,(w-.55)/(len(nm)+len(k)*.57+.4))
            drawing+=label(cx,cy-.12,k+" "+nm,size,paper,700,halo=color,sw=.32)
            drawing+=label(cx,cy+1.82,f"{w}×{d} · {v['levels']}层",min(1.32,(w-.35)/6.25),cream,600,halo=color,sw=.25)
        if v["kind"]=="物" or k in ("08","13","14","15","16","19","20","21","22","23"):
            name={"08":"旧船","19":"野餐","23":"老柳"}.get(k,"")
            nw=1.35*len(name)+2.62
            drawing+=rects(cx-nw/2,cy-1.02,nw,2.04,color,paper,.11,.48)
            drawing+=label(cx,cy+.5,k+name,1.35,paper,700)
        if v["kind"]!="物":
            dy=y if v["side"]=="北" else y+d
            drawing+=line([(x,b-.9),(x,b+.9)] if k=="08" else [(a-.9,dy),(a+.9,dy)],"#fff9de",.48)
        drawing+=bound(stops[k],"none",color,.1,.25)
        drawing+=path(f"M{a} {b-.5}l.5 .5 -.5 .5 -.5 -.5Z",paper,color,.17)
        s+=f'<g data-key="{k}"><title>{k} {name if len(name)>2 else v["name"]} · {w}×{d} · +{z} m</title>{drawing}</g>'
    for k,p in people.items():
        s+=dot(*p,.4,plum if k[0]=="G" else ink,cream,.1)
    for k,(x,y) in riverpoints.items():
        s+=dot(x,y,.52,{"红珠":"#cc5539","黄珠":"#ffdc45","蓝珠":"#2972b5"}.get(k,paper),ink,.11)
    return s

def annotations():
    s=""
    for x,y,t in [(3.9,60.1,"西邮路"),(61,4,"山谷"),(174,59.5,"旧港"),(173,98.8,"东高地"),
                  (49,134.8,"南山"),(111,55.55,"北桥  6"),(111,113.5,"南桥  5"),(145.5,30.9,"驿桥  5"),
                  (47,85.2,"南巷 4"),(38,55.9,"主街 6"),(92,24.6,"北巷 3.6"),(10.5,27.8,"坡路 2.4"),
                  (151,94.65,"冰市  4"),(4.8,99,"麦田"),(36,18.48,"望台"),(140,132.7,"野花坡"),
                  (172.5,129,"苹果园"),(105,17,"上游"),(111,132,"芦苇湾"),(34.6,47.7,"卸粮院")]:
        s+=label(x,y,t,1.49,ink,700,halo=cream,sw=.46)
    for x,y,t in [(35.6,13.7,"7.40"),(3.6,24,"5.70"),(28,43,"4.00"),(54,52,"2.65"),(74,20,"3.70"),
                  (84,81.45,"1.60"),(100,50,"1.50"),(126,90,"1.20"),(175,90,"2.70"),(38.4,112,"2.40"),
                  (121,118,"1.10"),(126,19,"2.10"),(78,103.4,"1.25")]:
        if t:
            s+=rects(x-2.78,y-.97,5.56,1.94,ink,paper,.08,.5)+label(x,y+.46,"+"+t,1.24,paper,600)
    return s

def map_body():
    return ('<g clip-path="url(#bounds)">'+terrain()+landscapes()+rivers()+streets()+buildings()+
            '<g id="annotations">'+annotations()+'</g></g>')

def heading(title,side,n):
    return (label(80,57,"诺比小兔和朋友们的冒险    /    关卡设计    /    第三版提案",20,teal,600,"start")+
            label(78,126,title,53,ink,700,"start")+label(1880,62,n+"    /    03",24,rust,700,"end")+
            label(1880,121,side,24,ink,500,"end")+line([(80,151),(1880,151)],ink,2))

def overview(body):
    s=rects(0,0,1960,1810,cream)+defs()+heading("磨坊镇   从钟楼到冰市","镇心 180 × 136 米     /     北桥常水 ±0.00     /     布局待确认","01")
    s+=group(body,80,199,10)+rects(80,199,1800,1360,"none",ink,2)
    for j in range(0,181,10):
        s+=label(80+j*10,188,j,16)
    for j in range(0,137,10):
        s+=label(64,205+j*10,j,16,a="end")+label(1896,205+j*10,j,16,a="start")
    s+=label(1920,279,"北",20)+path("M1920 210l-13 43 13-8 13 8Z",ink)
    for j,(kind,t) in enumerate([("入","可进屋 / 登船"),("近","户外近景"),("门","住户门前"),("物","小物件")]):
        x=81+j*226
        s+=rects(x,1602,28,25,kinds[kind],r=4)+label(x+40,1624,t,22,ink,600,"start")
    s+=label(950,1624,"◇  门前停靠     ●  街坊与访客     +  路面标高",21,ink,600,"start")
    for i in range(4):
        s+=rects(1640+i*50,1611,50,10,ink if i%2==0 else paper,ink,1)
    s+=label(1640,1601,0,17)+label(1740,1601,10,17)+label(1840,1601,"20 米",17)
    s+=line([(80,1652),(1880,1652)],"#b0b397",1.5)
    for j,(a,b,c) in enumerate([("西坡  /  两种上山走法","粮仓西侧绕坡，院内石阶抄近路。","塔东留一块望台，回头找面包房。"),
             ("北巷  /  两户之间有去处","晾架跟着织工，花圃靠着花农。","北巷绕院角收窄，在山谷口让人。"),
             ("冰市  /  摊棚退一步，河面露出来","三摊错开，柜台外另留队尾。","向西看水，向东保留 4 米上坡路。")]):
        x=80+616*j
        s+=label(x,1695,a,27,ink,700,"start")+label(x,1737,b,23,teal,500,"start")+label(x,1772,c,23,teal,500,"start")
    return svg(1960,1810,s)

def crop(body,x,y,dx,dy,w,h,z):
    return (f'<svg x="{x}" y="{y}" width="{w*z}" height="{h*z}" viewBox="{dx} {dy} {w} {h}" overflow="hidden">'+body+
            '</svg>'+rects(x,y,w*z,h*z,"none",ink,1.5))
def trace(p,c=rust,w=.45):
    return line(p,paper,w+.23)+line(p,c,w)
def pin(p,t,c=rust):
    x,y=p
    return dot(x,y,.97,c,paper,.1)+label(x,y+.45,t,1.18,paper,700)
def head(x,y,t):
    return label(x,y,t,30,ink,700,"start")
def note(x,y,t,size=22,c=ink):
    return label(x,y,t,size,c,500,"start")
def plan_mountain(body):
    s=rects(0,0,1960,1820,cream)+defs()+heading("两条山路，哪一条值得每天走？","从磨坊南门到双钟楼南门     /     上北下南     /     单位为米","02")
    s+=head(80,213,"A    绕过粮仓，沿泉边上坡") + head(1060,213,"B    保留十米高差，沿山林折返")
    # 两张图比较同一对门。备选只画与比选有关的边界。
    p=body.replace('<g id="annotations">','<g opacity="0">')
    p+=trace(climb)+trace([(22,46),(22,41),(22,26),(23,21)],teal,.36)
    p+=trace(points("望台"),teal,.31)+line(sights[1],teal,.22,".53 .36")
    p+=line(sights[0],rust,.2,".6 .47")
    for j,i in enumerate((0,4,8,13,14)):
        p+=pin(climb[i],str(j+1))
    p+=label(34,16.05,"塔东望台 +7.40",1.25,ink,halo=paper)
    p+=label(9.7,23.72,"+5.70",1.18,ink,halo=paper)
    p+=label(34.8,44.25,"+4.00",1.18,ink,halo=paper)
    p+=label(12.7,28.18,"净宽 2.4",1.22,ink,halo=paper)
    p+=label(22,34,"石阶",1.12,ink,halo=paper)
    p+=label(19.4,43,"车位",1.12,ink,halo=paper)
    s+=crop(p,80,250,0,0,46,49,20)
    s+=note(80,1271,"朱线为西坡，绿线为石阶和望台。两条虚线都望向面包房屋顶。",23)
    s+=note(80,1309,"③ 处的视线穿过粮仓和磨坊。改在塔东回望，视线离磨坊屋角约 2.16 米。",22,teal)
    b=rects(0,0,46,49,"#e2e1ae")+rivers()
    for k in ("01","02","09","20","F3"):
        g=blocks[k]
        b+=bound(g,kinds[sites[k]["kind"]],ink,.13,.15)
        b+=label(g.centroid.x,g.centroid.y+.72,k,1.9,paper)
    b+=line(alternative,"#bd9e69",2.7)+line(alternative,"#fff1c5",2.4)+trace(alternative,rust,.52)
    for pt in alternative[5:-2]:
        b+=dot(*pt,.9,cream,rust,.15)
    s+=crop(b,1060,250,0,0,46,49,9)
    for i,t in enumerate(["门到门    152.70 米","扣掉平台只剩 98.50 米","按 1∶10 还差 1.50 米","比 A 多走 73.47 米","山林里有十处转弯。","继续加长会挤占林地，","还要重排采叶路。"]):
        s+=note(1502,290+i*54,t,23 if i<4 else 21,rust if i==3 else ink)
    s+=note(1060,736,"试算每个弯道留 2 米平段。转弯半径和平台外缘另核。",21,teal)
    s+=line([(1060,768),(1880,768)],"#b0b397",1.4)
    s+=head(1060,819,"A    79.23 米里，真正上坡的有 39.97 米")
    prof=[(*doors["01"],4),*roads["院前路"][1][:-1],*roads["西坡"][1],(*doors["02"],7.4)]
    km=[sum(dist(a[:2],b[:2]) for a,b in zip(prof[:j],prof[1:j+1])) for j in range(len(prof))]
    chart=[(1090+v*9.52,1063-(p[2]-4)*48) for v,p in zip(km,prof)]
    for z in [4,5.7,7.4]:
        y=1063-(z-4)*48
        s+=line([(1090,y),(1844,y)],"#c1bca3",1.2,"4 4")
    s+=path("M"+xy(chart)+f"L1844 1085 H1090Z","#e7d09f")+line(chart,rust,4)
    for j,i in enumerate((0,4,8,13,14)):
        x,y=chart[i]
        s+=dot(x,y,13,rust)+label(x,y+6,j+1,17,paper,700)
    for x,y,t in [(1090,1020,"+4.00"),(1544,943,"+5.70"),(1735,873,"+7.40")]:
        s+=note(x,y,t,21)
    s+=note(1060,1128,"① → ②   院前平走 29.85 米，留 2.2 × 4.8 米停粮车。")
    s+=note(1060,1170,"② → ③   坡长按水平投影 20.15 米计，升 1.70 米。")
    s+=note(1060,1212,"③ → ④   弯道平走 5.06 米，再用 19.82 米升 1.70 米。")
    s+=note(1060,1254,"④ → ⑤   门前平走 4.35 米。最陡一段为 1∶10。")
    s+=note(1060,1300,"石阶净宽 2.4 米，两段各 10 级，级高 0.15，级深 0.60。",21,teal)
    s+=line([(80,1350),(1880,1350)],ink,1.8)+head(80,1406,"从山溪到主河    /    保留下击式水轮，轮后再跌水")
    s+=note(1880-515,1406,"示意剖面，横向分段压缩，高程共用同一基准",21,teal)
    # 断面横向压缩，轮径与水位采用同一竖向比例。
    sy=lambda z:1744-z*37
    waterline=[(85,sy(4.2)),(292,sy(3.68)),(576,sy(3.68)),(678,sy(1.55)),(925,sy(1.4)),(1120,sy(1.2)),(1405,sy(.55)),(1620,sy(.05)),(1860,sy(-.3))]
    s+=path("M"+xy(waterline)+"V1774H85Z","#a4dad4")+line(waterline,"#358498",4)
    cx,cy,r=441,sy(5.55),2.18*37
    s+=dot(cx,cy,r,"none","#92542e",7)
    for i in range(12):
        dx,dy=cos(i*pi/6),sin(i*pi/6)
        s+=line([(cx,cy),(cx+r*dx,cy+r*dy)],"#a76435",4)
    s+=dot(cx,cy,10,ink)
    for x,z,t in [(760,2.65,"磨渠西桥"),(1120,2.4,"主街渠桥"),(1405,2,"南巷渠桥"),(1620,1.25,"船娘木廊")]:
        s+=rects(x-69,sy(z),138,14.8,"#8c5c38")+label(x,sy(z)-18,t+" +"+num(z),20)
    for x,y,t in [(164,1553,"山溪 +4.20"),(325,1657,"轮下 +3.68"),(761,1734,"+1.55"),(943,1746,"分流 +1.40"),
                  (1120,1749,"+1.20"),(1405,1761,"+0.55"),(1620,1767,"+0.05"),(1814,1722,"入河 −0.30")]:
        s+=label(x,y,t,21,ink,600,halo=cream,sw=4)
    s+=note(560,1490,"轮轴 +5.55，最低点 +3.37，入水 0.31 米。轮缘后留 1.82 米再落水。",22)
    s+=note(560,1530,"图示沿旧渠支流。另一支经磨渠东桥水面 +0.45，汇入主河上段。",22,teal)
    return svg(1960,1820,s)

def bazaar(offset):
    # 固定街灯、木桶、队伍、相机与触发点，只替换一组变量。
    s=rects(126,79,36,19,"#e6c89c" if offset else "#bbcf8f")
    if offset:
        s+=rects(126,79,36,19,"url(#tile)")
    else:
        for x,y,w,h in [(131,82,7,9.4),(141,82,7.5,10.3),(150,83,7,8.7)]:
            s+=rects(x,y,w,h,"#f5dfb2",r=.6)
        s+=rects(126,92,36,4,"#efd2a0")
    s+=line([(126,92),(162,92)],ink,.073,".29 .28")+line([(126,96),(162,96)],ink,.073,".29 .28")
    for k,t,c in [("14","公摊","#268b88"),("15","栗子","#c44e30"),("16","杂货","#55579b")]:
        x,y=sites[k]["old"]
        if offset:
            x,y=positions[k][:2]
        w,d=sites[k]["w"],sites[k]["d"]
        s+=rects(x,y,w,d,paper,ink,.1,.14)
        for i in range(5):
            s+=rects(x+i*w/5,y,w/10,d,c)
        s+=rects(x,y+d-1.42,w,1.42,"#864a2a")+label(x+w/2,y+d-.32,t+" "+str(y+d),.88,paper)
    for k in ("路灯","木桶"):
        g=extras[k]
        s+=bound(g,ink,cream,.06,.1)+label(g.centroid.x,g.centroid.y-.58,k,.72,ink,halo=cream,sw=.18)
    for k in ("H10","G2","G3"):
        s+=dot(*people[k],.4,plum,cream,.1)
    for dx,dy in [(0,0),(-.95,0),(.95,0),(-.53,.86),(.53,.86)]:
        s+=dot(144.5+dx,89.65+dy,.4,cream,ink,.09)
    s+=trace(market,teal,.19)+pin((144.5,94),"西",teal)
    s+=line([(157.8,92.05),(157.8,95.95)],ink,.1)
    s+=label(157.8,94.37,"4 米",.89,ink,600,halo=cream)
    return s

def plan_market(body):
    s=rects(0,0,1960,1830,cream)+defs()+heading("栗子摊外，往西看河，往东上坡","三顶棚同向朝南     /     柜台数字为南沿 Y 坐标     /     单位为米","03")
    s+=head(80,211,"A    只错开摊位，保留整片砖地")+head(1010,211,"B    只改地面边界，三摊仍齐平")
    for x,a in [(80,True),(1010,False)]:
        s+=crop(bazaar(a),x,244,126,79,36,19,24)
    s+=note(80,740,"公摊后退 1 米，杂货摊后退 3 米。红棚更突出，空砖仍容易被当成通道。")
    s+=note(1010,740,"草边围出三处停留位。更容易分清哪里能走，沿街看仍是一排棚。")
    s+=note(80,781,"同一俯视范围。灯在 (140, 90)，桶在 (149, 88)，五小只从 (144.5, 89.65) 出发。白点为队伍，紫点为摊主与顾客。",22,teal)
    s+=line([(80,819),(1880,819)],ink,1.5)+head(80,877,"建议合用两处变化    /    排队留在摊边，拐出矮墙再见水")
    m=body.replace('<g id="annotations">','<g opacity="0">')
    m+=line([doors["15"],(113.68,94)],"#71516c",.19,".44 .36")
    m+=trace(market,teal,.39)+trace(escape,rust,.39)
    for p,t,c in [(doors["15"],"1",teal),((144.5,94),"2",teal),((118,94),"3",teal),
                  (doors["17"],"1",rust),((161,114),"2",rust),((161,94),"3",rust),((177,94),"4",rust)]:
        m+=pin(p,t,c)
    for x,y,t in [(123.6,90,"望河"),(145,97.6,"净宽 4"),(173,91,"+2.70"),(161,90,"+1.20"),(151,116.4,"南桥街 5"),(173,97.5,"高地 →")]:
        m+=label(x,y,t,1.4,ink,700,halo=cream)
    s+=crop(m,80,914,110,79,70,39,17)
    s+=head(1310,948,"绿线向西    30.85 米到看台")
    for j,t in enumerate(["①   从栗子摊往南走 4.35 米。","②   在路心右转，沿街往西。","③   跨过东堤，停在岸上看河。","紫虚线是视线。转弯前它穿过矮墙，","转弯后从墙南侧望向同一段水岸。","能看见多少水面，等白模同机位对照。"]):
        s+=note(1310,997+j*41,t,22,teal)
    s+=head(1310,1277,"朱线向东    65.28 米到东界内")
    for j,t in enumerate(["①   从管事房南门出来，接南桥街。","②   走到东侧岔口，向北绕过小院。","③   朝东转，平走 3 米再开始上坡。","④   用 15.5 米升 1.5 米，坡度 9.68%。","名册和回铃分属冰市、驿站两处。","冰市撤离不绕去驿站，也不必过桥。"]):
        s+=note(1310,1326+j*41,t,22,rust)
    s+=line([(80,1616),(1880,1616)],ink,1.5)
    s+=head(80,1674,"再看临水的落脚点")
    s+=note(80,1721,"支线按门廊边到路边的水平距离量坡。",21,teal)
    s+=note(80,1760,"门前停靠区、桥板和木廊各自找平。",21,teal)
    for x,t,left,right,delta in [(545,"船娘家西廊","门廊 +1.25","南巷 +1.88","9.69 米升 0.63 米"),(1020,"旧船短板","短板 +1.05","西堤 +1.35","3.49 米升 0.30 米")]:
        s+=label(x+196,1660,t+"    "+delta,20)
        s+=line([(x,1750),(x+89,1750),(x+282,1704),(x+400,1704)],"#92542e",7)
        s+=label(x+62,1790,left,20)+label(x+326,1750,right,20)
    s+=label(1682,1660,"北桥    板厚 0.40 米",20)
    s+=rects(1510,1695,345,14,"#92542e")+rects(1510,1748,345,13,"#6bb3c0")
    s+=label(1682,1737,"常水至梁底 1.10 米",19)+label(1682,1793,"桥面 +1.50   /   常水 0.00",19)
    return svg(1960,1830,s)

def viewer(body):
    room_ids=["01","01","02","02","03","05","05","06","06","07","08","08","12","17"]
    rooms=(folder.parent/"关键建筑与船舱.svg").read_text(encoding="utf-8")
    assert rooms.count('scale(5.13)')==len(room_ids)
    old=""
    for k,u in sites.items():
        x,y=u["old"]
        if [x,y]!=[u["x"],u["y"]]:
            old+=rects(x,y,u["w"],u["d"],"none","#ad2d52",.31)+line([(x,y),(u["x"],u["y"])],"#ad2d52",.18)
    dr={}
    for k,p in routes.items():
        dr[k]=[p,round(length(p),2)]
    data=json.dumps(dict(sites=sites,roads=roads,profiles=profiles,rides=dr,rooms=room_ids,
                         roadlen={k:round(g.length,2) for k,g in lines.items()}),ensure_ascii=False)
    doc=r"""<!doctype html><html lang="zh-Hans"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>磨坊镇 · 看图与量尺</title>
<style>
*{box-sizing:border-box} body{margin:0;background:#f8f3e5;color:#183f3c;font:15px/1.65 "Microsoft YaHei",sans-serif}
header,nav,footer,.top,.key{display:flex;align-items:center;gap:12px;flex-wrap:wrap}
header{padding:15px 3vw 12px;border-bottom:1px solid #c9c5aa}h1,h2,h3,p{margin:0}h1{font-size:24px;letter-spacing:1px}h2{font-size:23px;margin:7px 0}h3{font-size:16px}header span{color:#a7452f}header small{margin-left:auto}small{font-size:13px;color:#526a60}
main{display:grid;grid-template-columns:1fr clamp(290px,27vw,410px);gap:22px;padding:18px 3vw}
section{min-width:0}nav{margin-bottom:12px;gap:6px}button,select{font:inherit;font-size:14px;background:#fffcf0;border:1px solid #bebfa8;border-radius:7px;padding:7px 10px;cursor:pointer;color:#183f3c}
button:hover,button[aria-pressed=true]{color:white;background:#1c5c54;border-color:#1c5c54}
#board{display:block;width:100%;height:min(70vh,55vw);background:#eae7d0;border:1px solid #6b8271;touch-action:none;cursor:grab}
#board [data-key]{cursor:pointer}#board [data-key]:hover{filter:brightness(1.19)}#board:active{cursor:grabbing}
aside{padding:20px;background:#fffdf5;border:1px solid #d5d1ba;border-radius:12px;align-self:start}
aside select{width:100%}aside p{margin:6px 0}#detail{margin-top:14px}dl{margin:15px 0;display:grid;grid-template-columns:auto 1fr;gap:8px 12px}dt{color:#61776b}dd{text-align:right;margin:0}hr{border:0;border-top:1px solid #ddd7c1;margin:15px 0}
.key{font-size:13px;margin-top:9px;gap:12px}.key b:before{content:'■';margin-right:4px}footer{padding:0 3vw 16px}
#focus,#overlay,#past,#annotations{pointer-events:none}#past{stroke-dasharray:.8 .36}.top{gap:5px;margin-bottom:8px}
#rooms{max-width:min(94vw,1000px);border:1px solid #9b9e8b;color:#183f3c;background:#fffdf5;border-radius:12px;padding:15px}
dialog::backdrop{background:#172e2aa8}#floors{display:flex;max-width:100%;gap:7px}#floors svg{width:min(46vw,465px);height:auto;display:block}
#rooms button{margin-left:auto}#slides{display:none}#legend{margin-left:auto}#readout{font-size:13px;color:#526a60}
@media(max-width:900px){main{grid-template-columns:1fr;padding:12px;gap:12px}header small{display:none}#board{height:65vw}h1{font-size:20px}nav{gap:4px}button{padding:6px 8px;font-size:13px}#floors{flex-direction:column}#floors svg{width:min(80vw,450px)}aside{padding:14px}#legend{margin-left:0}}
</style><header><h1>磨坊镇　/　山坡与河岸</h1><span>第三版布局提案</span><small>上北下南　·　西北为原点　·　北桥常水 ±0.00 米</small></header>
<main><section><nav id="routes"><button id="all">全镇</button></nav>
<svg id="board" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 180 136" font-family="Microsoft YaHei,sans-serif" stroke-linecap="round" stroke-linejoin="round">__MAP__<g id="past" style="display:none">__OLD__</g><g id="overlay"></g><g id="focus"></g></svg>
<div class="key"><button id="plus" aria-label="放大">＋</button><button id="minus" aria-label="缩小">－</button>
<button id="compare" aria-pressed="false">叠加旧址</button><span id="readout">拖动画布，滚轮缩放</span>
<div id="legend"><b style="color:#215979"> 可进入 </b><b style="color:#a7452f"> 近景 </b><b style="color:#41613d"> 住户 </b><b style="color:#744063"> 物件 </b></div></div></section>
<aside><div class="top"><h3>地点与道路</h3><small>点图或从列表选择</small></div><select id="choose" aria-label="地点与道路"></select><div id="detail" aria-live="polite"></div></aside></main>
<footer><small>门前菱形为返回点。玫红虚线表示有变动的旧址。图上线路只作量尺，游戏里仍由玩家自己走。单人脚底直径 0.8 米，单门净宽 1.8 米。</small></footer>
<dialog id="rooms"><div class="top"><h3 id="indoor"></h3><button id="close">关闭</button></div><div id="floors"></div><p>蓝线标入口。二层从楼梯下楼，船舱从帘门回甲板。离开后回到本图标出的门前位置。</p></dialog>
<div id="slides">__FLOORS__</div>
<script>
const D=__DATA__, $=id=>document.getElementById(id), board=$('board'), sel=$('choose'), text=$('detail');
const kinds={'入':'可进入','近':'户外近景','门':'住户门前','物':'户外物件'};
function options(group,data,prefix){
 let box=document.createElement('optgroup');box.label=group;
 for(let [k,v] of Object.entries(data).sort(([a],[b])=>a.localeCompare(b,'zh-CN'))){
   box.append(new Option(prefix?k+'　'+v[0]+' 米':k+'　'+v.name,prefix+k));
 }sel.append(box)
}
sel.add(new Option('选一处看量尺',''));options('地点',D.sites,'');options('道路净宽',D.roads,'路');
const two=n=>Number(n.toFixed(2)), row=(k,v)=>'<dt>'+k+'</dt><dd>'+v+'</dd>';
function press(name){for(let b of $('routes').children)b.setAttribute('aria-pressed',b.dataset.route===name)}
function view(x,y,w,h){board.setAttribute('viewBox',[x,y,w,h].join(' '))}
function fit(ps,pad){
 const xx=ps.map(p=>p[0]), yy=ps.map(p=>p[1]), x=Math.min(...xx),y=Math.min(...yy);
 view(x-pad,y-pad,Math.max(...xx)-x+pad*2,Math.max(...yy)-y+pad*2)
}
function trace(p,c,w){
 const list=p.map(v=>v.slice(0,2).join(',')).join(' ');
 return '<polyline points="'+list+'" fill="none" stroke="'+c+'" stroke-width="'+w+'"/>'
}
const desc=['出门向西过旧渠，沿街心路北上。转进卸粮院，绕到粮仓西侧，再沿泉边上山。磨坊到塔门一段 79.23 米，升 3.40 米。','先到塔东平台。虚线指向面包房屋顶，平面上避开磨坊。屋顶能露出多少要等白模。','从红棚前走到路心，再向西看河。矮墙留在路北，五人停在岸上。','从南门接上南桥街，经东侧路口北行，转向东上坡。东界内最后一段坡长 15.50 米，升 1.50 米。'];
function reset(){
 $('readout').textContent='拖动画布，滚轮缩放';view(0,0,180,136);sel.value='';$('focus').innerHTML=$('overlay').innerHTML='';press('全镇');
 text.innerHTML='<h2>从面包房出发</h2><p>绕粮仓爬西坡，或从卸粮院抄石阶。走到塔东，回头找一找刚才出发的屋顶。</p><hr><p>沿河下到冰市，穿过三顶棚前的街道，拐过矮墙看河。向东是另一条通往高地的路。</p><hr><b>46 处地点　·　29 条道路</b><p>点选彩色屋顶，查看门口、层数与用途。室内沿用已画好的分层图。</p><p>想对照以前的位置，打开「叠加旧址」。主街、两岸河堤与各处坡路可从上方列表单独查看。</p><small>纸面提案，尚未改动游戏。</small>'
}
$('all').dataset.route='全镇';$('all').onclick=reset;
Object.entries(D.rides).forEach(([k,[p,n]],i)=>{
 const b=document.createElement('button');b.textContent=b.dataset.route=k;$('routes').append(b);
 b.onclick=()=>{reset();press(k);let c=i===2?'#176160':'#ae3e27';
 $('overlay').innerHTML=trace(p,'#fff',.92)+trace(p,c,.54)+p.filter((_,j)=>!j||j===p.length-1).map(([x,y])=>'<circle cx="'+x+'" cy="'+y+'" r=".84" fill="'+c+'" stroke="white" stroke-width=".15"/>').join('');
 if(i===1)$('overlay').innerHTML+='<path d="M36 18L77 71" stroke="#a7452f" stroke-width=".35" stroke-dasharray="1 .5"/>';
 fit(i===1?[...p,[77,71]]:i===2?[...p,[158,80]]:p,8);
 text.innerHTML='<small>步行路线　/　水平行程</small><h2>'+k+'　'+n+' 米</h2><p>'+desc[i]+'</p><hr><p>出发点　'+p[0].join('，')+'</p><p>终点　　'+p.at(-1).join('，')+'</p><small>点选沿途地点，路线会保留。点「全镇」清空。</small>'}
});
function profile(k){
 const [a,b,z,h,r]=D.profiles[k],d=h-z;
 return r+'　'+(Math.abs(d)<.005?'平接':two(b-a)+' 米'+(d>0?'升':'降')+two(Math.abs(d))+' 米')
}
function show(k,move){
 if(!k)return reset();
 sel.value=k;
 if(k[0]==='路'){
  const name=k.slice(1),[w,p]=D.roads[name]; $('focus').innerHTML=trace(p,'#ae3e27',.42);
  $('overlay').innerHTML='';press('');fit(p,9);
  text.innerHTML='<h2>'+name+'</h2><dl>'+row('净宽',w+' 米')+row('水平长度',D.roadlen[name]+' 米')+'</dl><hr><small>沿线节点　·　东 X，南 Y，标高 Z</small><p>'+p.map(([x,y,z])=>x+'，'+y+'　　+'+z.toFixed(2)).join('<br>')+'</p>';return
 }
 const s=D.sites[k],{x,y,w,d,door,stand}=s;
 $('focus').innerHTML='<rect x="'+(x-.45)+'" y="'+(y-.45)+'" width="'+(w+.9)+'" height="'+(d+.9)+'" rx=".5" fill="none" stroke="#fff" stroke-width=".65"/><rect x="'+(x-.5)+'" y="'+(y-.5)+'" width="'+(w+1)+'" height="'+(d+1)+'" rx=".5" fill="none" stroke="#ac2451" stroke-width=".29"/>';
 if(move)fit([[x,y],[x+w,y+d]],15);
 text.innerHTML='<small>'+k+'　/　'+kinds[s.kind]+'</small><h2>'+s.name+'</h2><p>'+s.use+'</p><dl>'+
 row('占地',w+' × '+d+' 米')+row('楼层',k==='08'?'甲板、船舱':s.levels?s.levels+' 层'+(s.kind==='入'?'均可进':' · 室外互动'):'露天')+
 row('西北角',x+'，'+y)+row('二版位置',s.old.join('，'))+row('门前标高','+'+s.z.toFixed(2)+' 米')+row('停靠与返回',s.side+'　'+door.join('，'))+
 row('留位',stand.join(' × ')+' 米')+'</dl><hr><small>从停靠位接街道</small><p>'+(k==='07'?'西　':'')+profile(k)+'</p>'+(k==='07'?'<p>东　'+profile('07东')+'</p>':'')+
 (s.kind==='入'?'<button id="inside">查看'+(k==='08'?'甲板与船舱':'室内分层图')+'</button>':'');
 if($('inside'))$('inside').onclick=()=>{
  $('indoor').textContent=s.name+'　/　室内提案';$('floors').replaceChildren();
  D.rooms.forEach((key,i)=>{if(key===k){const room=$('slides').firstElementChild.cloneNode(true);
  room.setAttribute('viewBox', [23+(i%3)*524,94+Math.floor(i/3)*393,513,385].join(' '));
  room.removeAttribute('width');room.removeAttribute('height');$('floors').append(room)}});
  $('rooms').showModal()
 }
}
sel.onchange=()=>show(sel.value,true);$('close').onclick=()=>$('rooms').close();
$('compare').onclick=()=>{let active=$('past').style.display==='none';$('past').style.display=active?'':'none';$('compare').setAttribute('aria-pressed',active)};
function zoom(r,x=.5,y=.5){const b=board.viewBox.baseVal;if(b.width*r<12||b.width*r>240)return;
 view(b.x+b.width*x*(1-r),b.y+b.height*y*(1-r),b.width*r,b.height*r)}
$('plus').onclick=()=>zoom(.77);$('minus').onclick=()=>zoom(1.3);
const pos=e=>new DOMPoint(e.clientX,e.clientY).matrixTransform(board.getScreenCTM().inverse());
board.onwheel=e=>{e.preventDefault();const b=board.viewBox.baseVal,p=pos(e);zoom(e.deltaY>0?1.16:.86,(p.x-b.x)/b.width,(p.y-b.y)/b.height)};
let drag;
board.onpointerdown=e=>{const b=board.viewBox.baseVal;drag=[e.clientX,e.clientY,b.x,b.y,e.target.closest('[data-key]')?.dataset.key];board.setPointerCapture(e.pointerId)};
board.onpointermove=e=>{const p=pos(e);$('readout').textContent='X '+p.x.toFixed(1)+'　Y '+p.y.toFixed(1);
 if(drag){const [x,y,u,v]=drag,b=board.viewBox.baseVal,r=board.getScreenCTM().a;
 view(u-(e.clientX-x)/r,v-(e.clientY-y)/r,b.width,b.height)}};
board.onpointerup=e=>{if(drag&&drag[4]&&Math.hypot(drag[0]-e.clientX,drag[1]-e.clientY)<6)show(drag[4],false);drag=null};
board.onpointercancel=()=>drag=null;reset();
</script></html>"""
    doc=doc.replace("__DATA__",data).replace("__FLOORS__",rooms).replace("__MAP__",defs()+body).replace("__OLD__",old)
    (folder/"看图.html").write_text(doc,encoding="utf-8")

def dimensions():
    lines_out=["# 磨坊镇三版 · 量尺表","",
               "全部是[总图](山镇总图.png)上的提案尺寸。单位为米，西北角为原点，向东 X、向南 Y，高度以北桥常水为 0。原有房屋按正面开门，入口与退出共用停靠点。详见[室内分区](../关键建筑与船舱.svg)与[路线比选](README.md)。","",
               "单人脚底直径约 0.8，单门净宽 1.8。门前默认留 3 × 2，旧船 2 × 3，F、Y 物件为单人停靠 1.6 × 1.2。入口径净宽 1.8，F、Y 物件支路 1.6，管事房南门接街处展宽到 4。","",
               "## 逐处占地和停靠","",
               "| 编号 | 地点 | 西北角 | 宽 × 深 | 层数与互动 | 停靠方向与坐标 | 标高 | 用途 |",
               "|---|---|---|---|---|---|---:|---|"]
    for key,s in sites.items():
        category={"入":"可进","近":"近景","门":"门前","物":"物件"}[s["kind"]]
        floor="甲板和船舱" if key=="08" else (str(s["levels"])+" 层" if s["levels"] else "露天")+" · "+category
        lines_out.append(f'| {key} | {s["name"]} | {s["x"]}, {s["y"]} | {s["w"]} × {s["d"]} | {floor} | {s["side"]} {num(doors[key][0])}, {num(doors[key][1])} | +{s["z"]:.2f} | {s["use"]} |')
    lines_out+=["","## 街道与坡向","","沿表中起点到终点读标高。最低与最高点包含中途起伏，最陡值用单段高差除以水平长度。完整折线坐标可在[看图页](看图.html)里选路名查看。","",
                "| 道路 | 净宽 | 水平长度 | 起点 X, Y, Z | 终点 X, Y, Z | 最低到最高 | 最大纵坡 |",
                "|---|---:|---:|---|---|---|---:|"]
    for k,(w,p) in roads.items():
        coords=lambda j:", ".join(num(x) for x in p[j])
        z=[v[2] for v in p]
        slope=max(abs(a[2]-b[2])/dist(a[:2],b[:2]) for a,b in zip(p,p[1:]))
        grade="两段踏步" if k=="石阶" else f"{slope:.2%}"
        lines_out.append(f"| {k} | {w} | {length(p):.2f} | {coords(0)} | {coords(-1)} | {min(z):.2f} 至 {max(z):.2f} | {grade} |")
    lines_out+=["","## 桥、廊和短板","","桥下净空暂按面板及梁共厚 0.40 试算，未作行船和洪峰保证。驿桥板宽 5，接路净宽 3.6。临水支线见[河岸剖面](冰市与河岸.png)。","",
                "| 地点 | 西北角 | 东西 × 南北 | 板面 | 常水 | 板下净空 |","|---|---|---|---:|---:|---:|"]
    for k,(x,y,w,d,z,h) in bridges.items():
        lines_out.append(f"| {k} | {x}, {y} | {w} × {d} | {z:+.2f} | {h:+.2f} | {z-h-.4:.2f} |")
    lines_out+=["","## 附属物与路外空间","","柴棚为木匠家的开敞雨棚，按一层外景处理。其余为室外物件、植栽或留位，不增加新店。转身、错身平台含接入路面，不能做停摊位。","",
                "| 对象 | 西北角 | 东西 × 南北 |","|---|---|---|"]
    for k,g in (extras|pockets|{a+"等候":b for a,b in queue.items()}).items():
        x,y,u,v=g.bounds
        lines_out.append(f"| {k} | {num(x)}, {num(y)} | {num(u-x)} × {num(v-y)} |")
    lines_out+=["","## 河湾额外活动点","","沿用二版互动站位。水中实物仍按最近河段法线摆放，白模复测前不替换原版。",""]
    lines_out+=["、".join(f"{k}（{x}，{y}）" for k,(x,y) in riverpoints.items())+"。"]
    (folder/"量尺表.md").write_text("\n".join(lines_out)+"\n",encoding="utf-8")

if __name__=="__main__":
    check()
    dimensions()
    drawing=map_body()
    viewer(drawing)
    png("山镇总图",overview(drawing),1.25)
    png("钟楼坡与水轮",plan_mountain(drawing),1.25)
    png("冰市与河岸",plan_market(drawing),1.25)
