// 先通过 Godot 4.8 --headless --path game --script res://tests/mill_survey.gd 生成坐标，再用 Node 运行本文件。
import { readFileSync,writeFileSync } from 'node:fs'
const file=s=>new URL(s,import.meta.url)
const d=JSON.parse(readFileSync(file('../../game/builds/镇心坐标.json'),'utf8'))
const ink='#294842', ivory='#fff9e6', rust='#99492e', olive='#386c4f', grey='#615f4d'
const kind={'入':'#235874','近':'#a74c30','门':'#39664b','物':'#71516c'}
let art=[],seed=7447
const rand=()=> (seed=seed*16807%2147483647)/2147483647
const n=x=>+x.toFixed(2)
const add=s=>art.push(s)
const edge=(c,w)=>c?` stroke="${c}" stroke-width="${w}"`:''
function rect(x,y,w,h,c,r=0,e,v=1.5){
  add(`<rect x="${n(x)}" y="${n(y)}" width="${n(w)}" height="${n(h)}" rx="${r}" fill="${c}"${edge(e,v)}/>`)
}
function dot(x,y,r,c,e,v=1.5,ry=r){
  add(`<ellipse cx="${n(x)}" cy="${n(y)}" rx="${n(r)}" ry="${n(ry)}" fill="${c}"${edge(e,v)}/>`)
}
function path(p,c='none',e,v=1.5,attr=''){ add(`<path d="${p}" fill="${c}"${edge(e,v)} ${attr}/>`)}
const line=(x,y,u,v,c,w=1)=>path(`M${n(x)} ${n(y)}L${n(u)} ${n(v)}`,'none',c,w)
function text(x,y,t,s,c=ink,a='middle',b=500,halo=0){
  add(`<text x="${n(x)}" y="${n(y)}" text-anchor="${a}" font-size="${s}" font-weight="${b}" fill="${c}"${halo?` paint-order="stroke" stroke="${ivory}" stroke-width="${halo}"`:''}>${t}</text>`)
}
function group(x,y,k=1,a=0){add(`<g transform="translate(${n(x)} ${n(y)}) scale(${n(k)}) rotate(${a})">`)}
function end(){add('</g>')}
function use(id,x,y,k=1,a=0){add(`<use xlink:href="#${id}" transform="translate(${n(x)} ${n(y)}) scale(${n(k)}) rotate(${a})"/>`)}
add(`<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="2400" height="1632" viewBox="0 0 2400 1632" font-family="Microsoft YaHei,Noto Sans CJK SC,sans-serif" stroke-linecap="round" stroke-linejoin="round"><title>磨坊镇 · 镇心生活图与逐栋量尺</title><defs>
<clipPath id="crop"><rect width="1800" height="1360" rx="12"/></clipPath>
<linearGradient id="meadow" x2=".17" y2="1"><stop stop-color="#9fc49a"/><stop offset=".47" stop-color="#d4dd9b"/><stop offset="1" stop-color="#a9cb87"/></linearGradient>
<pattern id="tiles" width="13" height="13" patternUnits="userSpaceOnUse"><path d="M0 0h13M0 7h13M6 0v7M0 7v6" stroke="#56392c" opacity=".32" fill="none"/><path d="M1 1h11M2 8h10" stroke="#fff3c7" opacity=".29"/></pattern>
<pattern id="stone" width="38" height="24" patternUnits="userSpaceOnUse"><rect width="38" height="24" fill="#eaca99"/><path d="M0 0h38M0 12h38M14 0v12M27 12v12" stroke="#c6a377" stroke-width="1.4"/><path d="M0 2h14M29 14h8" stroke="#f8deb0" stroke-width="2"/></pattern>`)
function sym(name,paint){ add(`<g id="${name}">`);paint();end() }
sym('patch',()=>{
  for(let i=0;i<24;i++){
    let x=rand()*140,y=rand()*108
    dot(x,y,rand()*6+1,i%2?'#668951':'#f7ee9d',null,0,rand()*1.8+.4)
  }
  path('M5 33l-5 -6m6 4 1 -8m1 10 6 -6M93 83l-4 -7m6 7 3 -9','none','#618c51',2)
})
sym('pine',()=>{
  dot(1,5,18,'#48765e',null,0,15)
  for(let j=0;j<3;j++){
    group(0,-3*j,1-.19*j,14*j)
    let p=''
    for(let i=0;i<20;i++){
      let a=i*Math.PI/10,r=i%2?12:17+rand()*4
      p+=(i?'L':'M')+n(Math.cos(a)*r)+' '+n(Math.sin(a)*r)
    }
    path(p+'Z',['#327358','#5c9557','#95b956'][j],'#326848',1.35)
    end()
  }
  path('M-6 -4l6 -6 5 5M0 -10v10','none','#cee17c',2)
})
sym('leaf',()=>{
  dot(2,2,12,'#598955',null,0,8)
  for(let j=0;j<7;j++)dot(8*Math.cos(j*3),6*Math.sin(j*3)-3,4+j%3,['#adc962','#79ac55','#5c994e'][j%3],'#548351',.7)
  dot(-3,-7,3,'#e0e690')
})
sym('apple',()=>{
  use('leaf',0,0,1.57)
  for(let [x,y] of [[6,-14],[-8,-1],[8,5],[-12,-12]]){
    dot(x,y,4.25,'#db5533','#7e4327',1);dot(x-1,y-1,1.25,'#fff6b9')
  }
})
sym('floret',()=>{
  for(let i=-1;i<2;i++){
    use('leaf',i*9,1,.47)
    for(let j=0;j<4;j++)dot(i*9+rand()*10-5,rand()*7-7,1.9,['#ff7846','#fff4b8','#fdfbed','#f9c442'][j])
  }
})
sym('wheel',()=>{
  dot(0,0,26,'#d89f53','#663b29',3);dot(0,0,20,'#f9e3af','#784d35',3)
  for(let i=0;i<12;i++){
    group(0,0,1,i*30);rect(-1.75,0,3.5,23,'#754531');rect(-6,25,12,5,'#9c5b37',1,'#673e29');end()
  }
  dot(0,0,7,'#805038','#673e29',2);dot(0,0,3,'#ffc775')
})
sym('walker',()=>{
  dot(2,2,6,ink,null,0,5);dot(0,-1,5,'#e06b43',ink,1)
  dot(0,-5,4.3,'#ffcc97',ink,1.4);path('M-4 -6q4 -6 8 0Z','#564133',ink)
})
sym('bell',()=>{
  path('M-14 -7h28m-11 0v16m-6 -16V9M-10 -7V6M10 -7V6','none','#623f2d',3)
  for(let i of [-9,0,9])dot(i,i?4:8,4,'#ffc84a','#935025',1.2)
})
sym('rock',()=>path('M-8 2l3 -7L2 -7 8 1 3 5 -6 5Z','#abb599','#6b8270'))
sym('lamp',()=>{ dot(0,1,5,'#925134',ink,1.1);dot(0,0,3,'#ffcd57');dot(0,-1,1.6,ivory) })
sym('cafe',()=>{
  for(let i of [-1,1])rect(i*12-3,-6,6,13,'#b4794c',2,'#754932')
  dot(0,0,9,'#bc7e45','#764229');dot(0,0,5,ivory);dot(2,-1,3,'#ec954d')
})
sym('fence',()=>{rect(-19,-2,38,4,'#ba7c41',1,'#764b2b');for(let x of [-18,0,18])rect(x-2,-4,4,8,'#ffe5a2',1,'#725131')})
sym('cask',()=>{dot(0,0,6,'#bb8550','#64452d');dot(0,0,3.4,'#dda561','#825330',1)})
add('</defs>')
rect(0,0,2400,1632,'#faf3df')
rect(18,18,2364,1596,'none',14,'#bfa477',2)
use('wheel',92,83,1.4,-8)
text(151,100,'磨坊镇',59,ink,'start',800)
text(358,98,'镇心生活图',33,olive,'start',700)
text(569,96,'北起双钟楼   ·   南至芦苇湾',22,grey,'start')
for(let [i,t] of ['可进屋或登船','户外近看','住户门前','街边小物'].entries()){
  const x=1037+i*173
  rect(x,71,20,20,Object.values(kind)[i],5)
  text(x+30,89,t,19,ink,'start',600)
}
group(1780,82)
path('M0 -37L12 11 0 4 -12 11Z',ink,ink);path('M0 -29V2L9 7Z',ivory)
text(0,33,'北',18,ink,'middle',700);end()
group(55,154)
for(let i=0;i<=180;i+=10){
  line(i*10,-6,i*10,0,grey)
  if(i%20===0)text(i*10,-12,i,15,grey)
}
for(let i=0;i<=136;i+=10){
  line(-5,i*10,0,i*10,grey)
  if(i%20===0)text(-10,i*10+5,i,14,grey,'end')
}
add('<g clip-path="url(#crop)">')
rect(0,0,1800,1360,'url(#meadow)')
for(let [x,y,w,h] of [[35,35,390,250],[25,1300,620,150],[1780,1200,180,490],[1680,230,360,200],[820,1090,170,110]]){
  for(let i=0;i<5;i++){
    dot(x,y,w*(1-i*.12),['#aecb89','#a1c588','#97bd82','#87b57f','#80aa7a'][i],'#c6d99e',1.05,h*(1-i*.12))
  }
}
add('<g opacity=".48">')
for(let x=0;x<1800;x+=140)for(let y=0;y<1360;y+=108)use('patch',x,y)
end()
for(const [i,b] of d.yards.entries()){
  const [x,y,w,h]=b.map(v=>10*v)
  if(i<6){
    rect(x,y,w,h,'url(#stone)',16,'#b6a26a',2)
    rect(x+4,y+4,w-8,h-8,'none',13,'#fcdfaa',3)
  }else if(i<8){
    rect(x,y,w,h,'#b59755',9,'#a98451')
    for(let j=0;j<6;j++){
      const xx=x+w*(.5+j)/6
      line(xx,y+6,xx,y+h-5,'#f1c153',w/8)
      for(let v=y+8;v<y+h-4;v+=8)path(`M${n(xx-4)} ${v}l4 4 4 -4`,'none','#ffea88',2.5)
    }
  }else rect(x,y,w,h,'#a8c56f',18,'#839f51',2)
}
function route([width,points],w,c,attr=''){
  const p=points.map(([x,y])=>`${n(x*10)},${n(y*10)}`).join(' ')
  add(`<polyline points="${p}" fill="none" stroke="${c}" stroke-width="${n(width*10+w)}" ${attr}/>`)
}
for(let [w,c] of [[6,'#a5a66f'],[3,'#cfaa70'],[0,'#f6dea9'],[-7,'#f1d29b']]){
  for(let r of d.roads)route(r,w,c)
}
for(let [w,c] of [[13,'#809b63'],[8,'#a9bc78'],[4,'#f0cd8b'],[0,'#438b8b'],[-5,'#68b4b0'],[-13,'#80ccc0'],[-21,'#65bcb8']]){
  for(let r of d.rivers)route(r,w,c)
}
for(const [i,r] of d.rivers.entries()){
  for(let j=-1;j<=1;j++){
    group(j*r[0]*3,0)
    route(r,1.5-r[0]*10,'#cbefe1',`stroke-dasharray="15 27 5 75 29 40" stroke-dashoffset="${j*40}" opacity=".75"`)
    end()
  }
  if(!i){
    for(let y=5;y<1340;y+=16){
      const x=r[1].reduce((a,b)=>Math.abs(a[1]*10-y)<Math.abs(b[1]*10-y)?a:b)[0]*10
      path(`M${n(x-63+rand()*115)} ${y}q4 4 9 0t10 0`,'none','#9fe2ce',2)
    }
  }
}
for(let b of d.bridges){
  let [x,y,w,h]=b.map(v=>v*10)
  group(x+w/2,y+h/2,1,h>w?90:0)
  if(h>w)[w,h]=[h,w]
  rect(-w/2,-h/2,w,h,'#d19b66',2,'#77503b',2)
  for(let j=-w/2+5;j<w/2;j+=8)line(j,-h/2,j,h/2,'#9c6840',1.3)
  for(let a of [-1,1]){
    const yy=(h/2-3)*a
    line(-w/2,yy,w/2,yy,'#864d2a',4)
    line(-w/2,yy-1,w/2,yy-1,'#f1c079',2)
    for(let j=-w/2+3;j<=w/2;j+=32)dot(j,yy,3,'#ffe5a5','#915d38')
  }
  end()
}
for(let [t,x,y,k] of d.trees)use(t==='bush'?'leaf':t==='fir'?'pine':'rock',x*10,y*10,k)
for(let [t,x,y] of d.props)use(t==='flowers'?'floret':t,x*10,y*10,t==='pine'?.94:1)
for(let [x,y] of d.orchard)use('apple',x*10,y*10)
for(let [x,y] of d.people)use('walker',x*10,y*10)
function cottage(id,w,h,k){
  const color=kind[k],coat=({'入':'#5c9299','门':'#739256','近':'#cd714d'})[k]
  rect(4,6,w,h,'#826b4680',3)
  rect(0,0,w,h,coat,3,color,2.4)
  if(['14','15','16'].includes(id)){
    for(let i=0;i<5;i++)rect(w*i/5,1,w/5,h-4,i%2?ivory:id==='14'?'#358d91':id==='15'?'#cd6340':'#dfaa3b',1)
    for(let j=0;j<4;j++)dot((j+.5)*w*.25,h-4,4,'#f4ce71','#904527',1)
    return
  }
  const l=Math.min(w*.31,h*.44)
  path(`M0 0H${w}l-${l} ${h/2}H${l}Z`,'#ffffff44',color,1.4)
  path(`M0 ${h}H${w}l-${l} -${h/2}H${l}Z`,'#163c4736',color,1.4)
  rect(1,1,w-2,h-2,'url(#tiles)',2)
  line(l,h/2,w-l,h/2,color,5)
  line(l,h/2-1,w-l,h/2-1,'#ffe0ac',1.8)
  for(let s of [.19,.81]){
    rect(w*s-7,h-8,14,7,'#633d31',1)
    rect(w*s-6,h-7,12,4,'#f9d083',1)
  }
  if(!['09','10','18'].includes(id)){
    rect(w-19,6,11,13,'#d9aa75',2,'#6b4935');rect(w-17,7,7,6,'#6b4935')
    path(`M${w-13} 5q-9 -5 -2 -11t-4 -10`,'none','#fffce2',3)
  }
  if(id==='01')use('wheel',w+15,h*.57,.86)
  if(id==='02'){
    for(let i of [.25,.75]){
      dot(w*i,18,13,'#f0c168',rust,2)
      dot(w*i,18,8,ivory,rust,1)
      line(w*i,18,w*i,12,ink,2);line(w*i,18,w*i+4,19,ink,2)
    }
  }
  if(['03','05','06','12','17'].includes(id))use('floret',w*.22,h+1)
}
const offsets={'08':[37,-32],'13':[0,-28],'14':[0,-33],'15':[0,-29],'16':[0,-30],
  '19':[0,2],'20':[0,-27],'21':[0,-29],'22':[0,48],'23':[0,47],'F1':[0,-31],
  'F2':[0,-24],'F3':[0,-24],'F4':[32,-17],'F5':[40,3],'F6':[0,-23],
  'Y1':[1,-20],'Y2':[0,-16],'Y3':[0,-14],'Y4':[16,-13],'Y5':[0,-23]}
for(let [id,t,x,y,w,h,f,face,k] of d.places){
  const [a,b]=d.stops[id].map(v=>v*10)
  const color=kind[k]
  add(`<g id="site-${id}"><title>${id} ${t}　${w} × ${h} 米　${f?f+' 层':'露天'}　${face}侧停靠 (${a/10}, ${b/10})</title>`)
  w*=10;h*=10
  group(x*10,y*10)
  if(!offsets[id]||['14','15','16'].includes(id))cottage(id,w,h,k)
  if(face==='南'&&f)rect(w/2-9,h-3,18,5,ivory,1,ink)
  end()
  group(x*10+w/2,y*10+h/2)
  switch(id){
    case '08':
      rect(-63,-6,42,12,'url(#stone)',1,'#7e542f')
      path('M-40 0Q-25 -31 40 0Q-25 31 -40 0Z','#995633','#5f3e2d',3)
      rect(-19,-12,30,24,'#f9daa0',7,'#6d4332',2);rect(3,-7,4,14,rust);dot(19,0,4,'#ffdc58')
      break
    case '19':
      use('pine',-37,24,1.18);use('pine',42,28,1.2)
      rect(-30,-19,60,38,'#fff4cb',3,rust)
      for(let j=-2;j<=2;j++)line(j*12,-18,j*12,18,'#ec9873',6)
      break
    case '20':
      for(let i=0;i<12;i++)use('rock',24*Math.cos(i*Math.PI/6),14*Math.sin(i*Math.PI/6))
      dot(0,0,22,'#49a7b0','#29695e',2,11);dot(0,0,14,'#73d7c1','#cffff1',1.7,6);break
    case '21':
      rect(-20,-20,40,40,'#bb8751',2,'#764525',2)
      for(let j=-2;j<=2;j++)line(j*7,-18,j*7,18,'#815331',1)
      dot(-4,0,6,'#fbecd0',ink);line(1,0,31,-15,ink,2);line(31,-15,32,8,ivory,1);dot(32,8,3,rust);break
    case '22':rect(-25,-16,50,32,'#88613b',4,ink);use('wheel',0,0,.58);break
    case '23':use('leaf',0,0,2.65);use('leaf',10,-9,1.5);break
    case 'F2':rect(-9,-6,18,14,'#c94033',2,rust);line(-5,-1,5,-1,ivory,2.5);break
    case 'F3':use('leaf',0,0,1.25);break
    case 'F4':rect(-6,-10,12,19,'#f9eee1',4,ink);rect(-3,-13,6,4,rust);break
    case 'F5':path('M-14 -6H7L14 0 7 6H-14Z','#a46631',ink);break
    case 'F6':dot(0,0,11,'#eec781',rust,3);dot(0,0,6,'none',rust);break
    case 'Y2':case 'Y4':use('fence',0,0);break
    case 'Y3':use('cask',0,0,1.35);break
    case 'Y5':case 'Y1':use('bell',0,0);break
    case '13':use('bell',0,0,1.6);break
  }
  end()
  group(a,b)
  path('M0 -7L7 0 0 7 -7 0Z',color,ivory,2.2)
  end();end()
}
for(let [id,t,x,y,w,h,f,face,k] of d.places){
  const [dx,dy]=offsets[id]||[0,2]
  group((x+w/2)*10+dx,(y+h/2)*10+dy)
  const s=k==='物'?14:offsets[id]?15:w>11?18:16
  const v=offsets[id]||k==='门'||id==='04'?id:id+' '+t
  const wide=Math.ceil((v.length-id.length)*s+s*.65*id.length+13)
  rect(-wide/2,-s*.92,wide,s*1.4,kind[k],5,ivory,1.7)
  text(0,s*.14,v,s,ivory,'middle',700)
  end()
}
for(const [id,[x,y]] of Object.entries(d.extra)){
  group(x*10,y*10)
  if(id==='flowers'){
    for(let j=-2;j<3;j++)use('floret',18*j,10*Math.sin(j*4))
    text(0,-9,'野花坡',16,olive,'middle',700,4)
  }else if(id==='boat'){
    path('M-15 -4L-7 6H7L15 -4Z',ivory,ink);path('M-8 -4L0 -13 8 -4Z','#ffecbc',ink)
    text(47,6,'纸船',15,ink,'middle',600,4)
  }else{
    dot(0,0,8,({red:'#eb553e',blue:'#256aca',yellow:'#ffca26'})[id],ivory,2.4)
    dot(-2,-3,2,ivory)
  }
  end()
}
for(let [x,y,t,a=0,s=18] of [[72,557,'← 草坡邮路'],[343,558,'主街   6 m'],[199,361,'上山大路   3.6 m',-90,15],
  [112,240,'小路 2.4 m',-6,14],[744,226,'北巷   3.6 m'],[1105,557,'北桥   6 m'],
  [1106,1137,'南桥   5 m'],[1458,285,'驿桥   5 m'],[810,456,'磨坊水渠',0,16],
  [909,710,'西河堤   4 m',-90,16],[630,700,'旧渠',-90,15],[1071,737,'主  河   ↓',0,20],[1715,946,'高地   →'],
  [1450,943,'冰  市'],[138,966,'麦田',-90],[590,858,'南巷   4 m'],[400,1136,'南桥街   5 m'],
  [1452,787,'木刻坊前   3 m',0,16],[1115,1335,'↓   旧港'],[329,454,'卸粮院'],[491,720,'街心院'],
  [1119,1190,'芦苇湾'],[1480,1152,'苹果园',0,15],[825,818,'出发',0,15]]){
  group(x,y,1,a);text(0,0,t,s,ink,'middle',700,5);end()
}
dot(770,817.5,9,'#fff4bb',rust,3);dot(770,817.5,4,rust)
end()
rect(0,0,1800,1360,'none',12,'#6d7955',2.5)
end()
text(1905,91,'逐栋量尺',33,ink,'start',700)
text(2340,90,'宽 × 深  /  米',20,grey,'end')
line(1881,57,1881,1566,'#c0a77c',1.4)
let yrow=131
for(let [i,[id,t,x,y,w,h,f,face,k]] of d.places.entries()){
  if([0,23,35].includes(i)){
    rect(1901,yrow-21,444,31,'#e7e2c8',5)
    text(1916,yrow+1,['街巷与河岸','十二户人家','野外与公用设施'][[0,23,35].indexOf(i)],18,ink,'start',700)
    text(2218,yrow+1,'占地',16,grey,'end');text(2332,yrow+1,'层数 / 用法',16,grey,'end')
    yrow+=34
  }
  const key=kind[k]
  text(1910,yrow,id,17,key,'start',700);text(1967,yrow,t,18,ink,'start',600)
  text(2220,yrow,`${w} × ${h}`,17,grey,'end')
  text(2336,yrow,id==='08'?'甲板 · 舱':k==='入'?`可进 ${f} 层`:k==='门'?`${f} 层 · 门前`:f?`${f} 层 · 近看`:'露天',16,key,'end',600)
  yrow+=28
}
text(1909,1555,'小物与人形放大示意，编号与试玩镇图一致。',17,grey,'start')
text(1909,1584,'同一地点的住户与访客会分时到达。',17,grey,'start')
for(let i=0;i<4;i++)rect(55+50*i,1565,50,10,i%2?ivory:ink,0,ink)
for(let i=0;i<3;i++)text(55+i*100,1554,i*10+(i===2?' m':''),16,ink)
text(298,1573,'180 × 136 米    /   单人脚底直径约 0.8 米',19,ink,'start',600)
group(746,1567);path('M0 -8L8 0 0 8 -8 0Z',ink);end()
text(764,1574,'停靠点',19,ink,'start')
use('walker',900,1569,1.7)
text(923,1574,'工作与访客',19,ink,'start')
for(let [i,c] of ['#eb553e','#256aca','#ffca26'].entries())dot(1108+17*i,1566,7,c,ink,1)
text(1161,1574,'浅滩玻璃珠',19,ink,'start')
text(1333,1574,'正门朝南   ·   旧船西登   ·   19 与 23 北停',19,ink,'start')
add('</svg>')
writeFileSync(file('镇心生活图.svg'),art.join('\n')+'\n')
