"""五版制图入口。以四版的插画图元、街坊和原始坐标为基础，在本目录离线生成。"""
from 布局 import *
from 制图 import (label,xy,dot,rect,path,poly,line,tag,svg,fmt,defs,fillgeo,
                  compass,scale_bar,g,use,flowers)
import math, json, resvg_py
from xml.etree import ElementTree as ET

ink='#193f3e'
cream='#fff9e9'
red='#a23a26'
blue='#165d68'
gold='#ffd580'
plum='#72325d'
dark='#17483f'
kinds={'入':'可进','近':'外景近看','门':'门前互动','景':'露天互动','船':'甲板与船舱','摊':'摊前近看'}
selected={k for k,b in blocks.items() if b[-1] in ('入','近','门')}
def level(k):
    r=blocks[k][5]
    return height(r,Point(entries[k].coords[-1]))
def coord(p):
    return '，'.join(fmt(v) for v in p)
def info():
    source=(out.parent/'四版'/'量尺表.md').read_text(encoding='utf-8')
    memo={z.split('|')[1]:z.split('|')[-2] for z in source.splitlines() if z.startswith('|') and z.count('|')==11}
    for k,(t,x,y,w,h,r,n,c) in blocks.items():
        d='西' if k in ['08','21'] else '北' if k in ['19','22'] else '南'
        yield dict(id=k,name=t,x=x,y=y,w=w,h=h,road=r,
                   floors='甲板＋舱' if k=='08' else f'{n} 层' if n else '露天',
                   kind=kinds[c],z=round(level(k),2),direction=d,door=coord(entries[k].coords[0]),
                   action=new[k][-1] if k in new else memo[k])
def colors(k):
    if k.startswith('C'):return '#94321b','#ff884a','#ffbe67'
    if k.startswith('L'):return '#702550','#d85c89','#f49aa1'
    return {'入':(blue,'#438e91','#77c3ac'),'门':('#555e42','#999365','#ccc88c'),
            '近':('#6e4935','#bc734b','#eba56c'),'摊':('#904126','#d25e2c','#ffcb78')}[blocks[k][-1]]
def house(k):
    name,x,y,w,h,r,n,c=blocks[k]
    if c=='景':return ''
    if c=='船':return art.roof(k)+tag(180,136.75,'旧船',1.83,blue)
    dk,m,li=colors(k)
    if k=='05':m,li='#c84931','#f78b4e'
    if k=='L09':m,li='#3c9385','#a8d4bb'
    if k=='L08':m,li='#ad5039','#e27f48'
    edge=min(w*.25,h*.45)
    s=rect(.62,.83,w,h,'#788155',r=.36)
    if k in new:s+=rect(-.42,-.42,w+.84,h+.84,'#fff8dc',dk,.21,.58)
    s+=rect(0,0,w,h,m,dk,.24,.22)
    s+=poly([(0,0),(w,0),(w-edge,h/2),(edge,h/2)],li)
    for end,mid in [(0,edge),(w,w-edge)]:
        s+=poly([(end,0),(mid,h/2),(end,h)],dk)
    if k=='L09':
        for j in range(1,w):s+=line([(j,0),(j,h)],cream,.12)
    elif c=='摊':
        for i in range(0,w,2):s+=rect(i,0,.75,h,'#ffe2a5')
    else:s+='<g opacity=".68">'+rect(.1,.1,w-.2,h-.2,'url(#tile)')+'</g>'
    if n==2:s+=rect(w-2.05,.4,1.1,1.2,'#ffe0a0',dk,.2)+rect(w-1.83,.6,.66,.72,dk)
    s+=rect(w/2-1,h-.22,2,.58,cream,ink,.14)+poly([(w/2-.45,h+.92),(w/2+.45,h+.92),(w/2,h+.42)],ink)
    if k in new:
        sz=min(2.6,(w-.35)/(len(name)+.2))
        s+=rect(.04,h/2-.67*sz,w-.08,sz*1.55,dk,r=.2)+label(w/2,h/2+sz*.46,name,sz,cream)
        s+=rect(-.35,-.52,4.35,1.98,'#fff2bc',dk,.12,.35)+label(1.82,.98,k,1.54,dk)
        for j in [-1,0,1]:s+=rect(w/2+1.1*j-.44,h-1.24,.88,.6,'#ffedbb',dk,.08)
    else:
        sz=min(2.13,(w-.28)/(len(name)+.18))
        if c=='门':sz=min(sz,1.95)
        s+=rect(.16,h/2-.76*sz,w-.32,sz*1.54,dk,r=.32)+label(w/2,h/2+.34*sz,name,sz,cream)
    return g(s,x,y)
def show_landmarks():
    s=''
    for k in ['19','20','21','22','23','13']:
        t,x,y,w,h,*_=blocks[k]
        s+=tag(x+w/2,y+h/2,t,min(1.86,(w+2)/(len(t)+.4)),'#456641')
    for x,y,t in [(39,5,'钟楼山'),(116,6,'花湖坡'),(131,63,'花 湖'),(128,120,'老树广场'),(228,136,'冰 市'),(31,206,'牧场草甸'),(243,190,'果园'),(130,206,'柳树湾')]:
        s+=tag(x,y,t,2.52,ink)
    for x,y,t in [(127,52,'湖亭'),(107,82.7,'秋千'),(141,82.6,'喷泉'),(187,101,'北桥'),(185,174,'南桥'),(227,41,'驿桥'),(261,131,'高地路 →'),(8,94,'西邮路'),(72,6,'山谷 ↑'),(233,6,'驿道 ↑'),(102,211,'南山口 ↓'),(203,211,'旧港 ↓'),(124,41,'花阶'),(54,64,'卸粮院')]:
        s+=label(x,y,t,2,ink,halo=cream,b=.51)
    return s
def paddock():
    # 草甸单列活动范围，圈门向北，木栏在道路外。
    s=rect(9,195,34,14,'#a9bf67','#66854b',.32,2.5)
    for x in range(10,42,2):
        s+=line([(x,207),(x+1,205)],'#cbd681',.28)
    for x,y in [(14,199),(18,202),(24,198),(32,202),(37,199),(40,202)]:
        s+=dot(x+.3,y+.45,1.3,'#879b52',h=.92)+dot(x,y,1.15,'#fff7d5','#8c754c',.14,.87)
        s+=dot(x+.85,y-.3,.55,'#674938')+dot(x+.97,y-.46,.1,'#fff7d5')
    s+=line([(23,195),(10,195),(9,208),(42,208),(43,195),(27,195)],'#8c5632',.39)
    for x in range(10,43,3):
        for y in (195,208):
            if y!=195 or not 23<x<27:s+=dot(x,y,.28,'#ffe1a3','#6e4831',.14)
    s+=line([(25,195),(25,192)],'#f9dcaa',2.2)
    return s

def scene():
    # 原版背景函数读取模块级数据，调用后还原，四版的文件和坐标不变。
    fields=dict(blocks=blocks,roads=roads,street=street,entries=entries,water=water,wet=wet,
                extra=extra,outline=outline,strip=strip,objects=objects,bridges=bridges,H=H)
    keep={k:getattr(art,k) for k in fields}
    try:
        vars(art).update(fields)
        s=art.base()+art.gardens()+art.park()+art.places()
    finally:
        vars(art).update(keep)
    s+=paddock()
    # 学校操场、训练场木桩、花房苗圃与剧场的彩旗。
    s+=rect(76,79.8,15.2,4.4,'#d69760','#ac6a41',.15,1.8)
    for j in range(2):s+=rect(76.4+j*.5,80.15+j*.44,14.4-j,3.65-.88*j,'none',cream,.12,1.6)
    s+=line([(84,80.3),(84,83.75)],cream,.15)
    for j in range(3):
        x=21.7+j*1.53
        s+=dot(x,121,.68,'#9b5c3b','#74412e',.11)+dot(x,120.8,.4,'#ffdd92')
    for x in (32,34.7):
        for c,r in [(red,1.1),(cream,.76),(red,.42)]:s+=dot(x,122,r,c)
    for x in (168.6,171.9):s+=flowers(x,76.6,1.52,2.15,36)
    for x in range(256,269,2):
        s+=poly([(x,99.35),(x+1.7,99.35),(x+.84,97.8)],red if x%4==0 else '#ffce61')
    return s+''.join(house(k) for k in blocks)+show_landmarks()

def page(s,technical=False):
    title='磨坊镇   /   沿街去玩' if not technical else '磨坊镇   /   逐栋量尺'
    sub='第五版    ·    新增 4 座公共建筑与 10 处冒险和休闲场所' if not technical else '编号与楼层    /    名称    /    宽 × 深    /    门前标高    ·    街名旁为净宽，圆点为停靠中心'
    a=rect(0,0,2840,2400,cream)+rect(0,0,2840,12,ink)
    a+=label(61,79,title,53,ink,'start')+label(64,129,sub,26,red,'start')
    a+=label(2776,79,'81 栋     ·     272 × 214 米',37,ink,'end')+label(2776,128,'第五版平面提案     /     北桥常水 ±0.00     /     北向上',24,ink,'end',500)
    a+='<defs>'+defs()+'<clipPath id="bounds">'+rect(60,160,2720,2140,'white')+'</clipPath></defs>'
    a+='<g clip-path="url(#bounds)">'+g(s,60,160,10)+'</g>'+rect(60,160,2720,2140,'none',ink,2)
    for X,color,t in [(76,'#a53b1c','C   公共建筑 4'),(500,plum,'L   玩乐与冒险 10'),(982,blue,'原有可进 8'),(1380,'#815238','商店与设施 33'),(1860,'#555e42','住宅 26')]:
        a+=rect(X,2334,24,24,color,r=4)+label(X+38,2357,t,25,ink,'start')
    a+=scale_bar(2510,2359,20,10)+compass(2724,224)
    return svg(2840,2400,a)
def render(name,s,z=1):
    (out/(name+'.png')).write_bytes(resvg_py.svg_to_bytes(svg_string=s,zoom=z))
def measurements(items):
    s=rect(0,0,W,H,'#f9f7e9')+fillgeo(wet,'#abdcd4','#538c91',.11)
    for d in range(0,W,10):
        s+=line([(d,0),(d,H)],'#dad8c3',.07)+label(d+1.5,2,d,1.2,ink)
    for d in range(0,H,10):
        s+=line([(0,d),(W,d)],'#dad8c3',.07)+label(1.5,d+1.5,d,1.2,ink)
    s+=fillgeo(street,'#ecd9b1','#ae895b',.1)
    for k,l in {**entries,**extra}.items():
        s+=fillgeo(strip(k,l),'#f8e7cd','#bfa46f',.08)
    for k,r,p,q in bridges:s+=line([p,q],'#c09b6b',roads[r][0])
    for k,(w,l,pts) in roads.items():
        p=l.interpolate(l.length*.48)
        if k=='环湖径':p=l.interpolate(29)
        if k=='邮路':p=l.interpolate(116)
        if k=='麦田街':p=l.interpolate(235)
        a=l.interpolate(l.project(p)+.01)
        angle=math.degrees(math.atan2(a.y-p.y,a.x-p.x))
        if angle>90:angle-=180
        if angle<-90:angle+=180
        s+=g(label(0,.5,k+' '+fmt(w),min(1.45,w*.44),ink,halo=cream,b=.27),p.x,p.y,1,angle)
    for i in items:
        k=i['id']
        t,x,y,w,h,r,n,c=blocks[k]
        tint=colors(k)[0] if c not in ('船','景') else blue
        bg=('#ffeaca' if k.startswith('C') else '#ffe3ea') if k in new else '#fffef6'
        s+=rect(x,y,w,h,bg,tint,.24 if k in new else .13,.2)
        z=min(1.42,(w-.3)/len(t),h*.17)
        for j,txt in enumerate([k+(f'  {n}F' if n and k!='08' else ''),t,f'{w}×{h}','+'+fmt(i['z'])]):
            s+=label(x+w/2,y+h/2+(j-1.5)*z*1.28+.35*z,txt,z,tint if j<2 else ink)
        a,b=entries[k].coords[0]
        if k in selected:s+=rect(a-1.5,b-1,3,2,'none',tint,.09,.15)
        s+=dot(a,b,.4,tint,cream,.08)
    for k,(t,x,y,w,h) in objects.items():s+=rect(x-w/2,y-h/2,w,h,'#df984a',red,.1)+tag(x,y,k,1.11,red)
    for x,y,r,name in [(142,76,4,'喷泉 Ø8'),(127,52,3.6,'亭 Ø7.2')]:
        s+=dot(x,y,r,'#ffe9bc',red,.12)+label(x,y+.5,name,1.18)
    s+=rect(9,195,34,14,'#d7eab4',ink,.13,1)+label(26,202,'草场 34×14',1.93)
    s+=rect(76,79.8,15.2,4.4,'#ffdfb6',red,.12,1)+label(83.6,82.65,'跑道 15.2×4.4',1.4)
    s+=label(128,64,'花湖 +6.00',2,blue)+label(128,114,'老树广场',2)
    s+=rect(111,47,4,4,'none',red,.16)+rect(105.6,77.6,4.8,2.8,'#ffeaaa',red,.1)+label(108,79.45,'秋千',1.1)
    return page(s,True)

def write_index(items):
    md=['# 磨坊镇第五版 · 逐栋量尺与门前停靠','','[全镇图](全镇.png)　·　[矢量量尺](量尺.svg)　·　[新增分层](新建筑分层.svg)　·　[原建筑与船舱](../关键建筑与船舱.svg)','',
    '单位米，西北角为原点，坐标依次为东、南，北桥常水为零。宽 × 深均为平面外廓。门前坐标为室外停靠中心。单门净宽 1.8，门外停靠 3 × 2，新增建筑的入口径宽 2.4，原街坊入口径宽 1.8，船娘家两侧木廊宽 2.4。主角脚底按直径 0.8 比较。标高栏按路心接点估算门前平台，精确找平待白模验证。','',
    'C 为公共建筑，L 为玩乐与冒险。图纸按原有 8 栋和新增 14 栋能进室内安排，另保留甲板和船舱。四版 N 编号沿用，提案用途尚未实现。','',
    '|编号|地点|西北角|宽 × 深|层数|方式|停靠|标高|接街|用途|','|---|---|---|---|---|---|---|---|---|---|']
    for i in sorted(items,key=lambda i:i['id'] not in new):
        md.append('|{id}|{name}|{x}，{y}|{w} × {h}|{floors}|{kind}|{direction} {door}|+{z}|{road}|{action}|'.format(**i))
    md+=['','## 门前支路与四版对照','','改址的旧屋保留编号、尺寸和楼层，坐标以新表为准。下列各行的折点从停靠中心通到路心。','',
         '|编号|原西北角|现西北角|支路长度|支路折点|','|---|---|---|---|---|']
    for k,b in blocks.items():
        if b==old.blocks.get(k):continue
        prev='新增' if k in new else coord(old.blocks[k][1:3])
        md.append('|'+k+'|'+prev+'|'+coord(b[1:3])+'|'+fmt(entries[k].length)+'|'+' → '.join(coord(p) for p in entries[k].coords)+'|')
    md+=['','## 路面与过水','','折点为东、南、标高。坡度取相邻折点的最大绝对值，阶梯列全段高差。','',
         '|道路|净宽|水平长度|坡度或阶梯升降|折点|','|---|---|---|---|---|']
    for name,(w,l,pts) in roads.items():
        slope=max(abs(a[2]-b[2])/dist(a[:2],b[:2]) for a,b in zip(pts,pts[1:]))
        grade='阶梯 '+fmt(pts[-1][2]-pts[0][2])+' 米' if '阶' in name else f'{slope:.1%}'
        md.append(f'|{name}|{w}|{fmt(l.length)}|{grade}|'+' → '.join(coord(p) for p in pts)+'|')
    md+=['','|桥梁|接街|净宽|水平长度|起端|末端|','|---|---|---|---|---|---|']
    for k,r,p,q in bridges:md.append(f'|{k}|{r}|{roads[r][0]}|{fmt(dist(p,q))}|{coord(p)}|{coord(q)}|')
    md+=['','[花阶与湖面剖面](../四版/从家到老街.png)仍适用。北桥与南桥桥面 +1.80、+1.70，主河桥面下为常水，花溪桥下为出湖水口。第四版的[回铃、物件位置与水系说明](../四版/量尺表.md#物件与回铃)继续沿用。']
    (out/'量尺表.md').write_text('\n'.join(md)+'\n',encoding='utf-8')
    from 沿街 import build as compare_angles,trial
    index={v['id']:v for v in compare_angles(trial)}
    for i in items:
        if i['id'] in index:i['trial']=index[i['id']]
    template=(out/'查图模板.html').read_text(encoding='utf-8')
    assert template.count('/*DATA*/[]')==1
    (out/'看图.html').write_text(template.replace('/*DATA*/[]',json.dumps([i for i in items if i['id'] in selected],ensure_ascii=False)),encoding='utf8')
def build():
    assert not check(),check()
    assert len(selected)==81 and sum(b[6] for b in blocks.values() if b[-1]=='入')==28
    items=list(info())
    write_index(items)
    technical=measurements(items)
    ET.fromstring(technical)
    (out/'量尺.svg').write_text(technical,encoding='utf-8')
    full=page(scene())
    render('全镇',full,1.15)
    render('总览',full,.61)
if __name__=='__main__':build()
