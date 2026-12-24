// 仅离线烘焙时使用 Chromium 的 Canvas2D。Godot 运行时不依赖网页或 Node。
const fs=require('node:fs'),path=require('node:path'),{spawnSync}=require('node:child_process')
const {pathToFileURL}=require('node:url')
const root=path.resolve(__dirname,'..'),dir=path.join(root,'docs/圣诞小屋/街区外景')
const out=path.join(root,'game/builds/verify/street-bake')
fs.mkdirSync(out,{recursive:true})
process.on('uncaughtException',error=>{
  fs.writeFileSync(path.join(__dirname,'../game/builds/verify/street-bake/bake.log'),String(error.stack))
  process.exitCode=1
})
// 只改招牌时单独绘制两张字图，保留原有场景、网格与光照数据。
function collectSigns(){
  const png=c=>c.toDataURL().split(',')[1]
  return {meshes:{},layers:{},images:{north:png(northInk09()),signs:png(lettering07(signs06))}}
}
function collect(inside,plan){
  const {mesh,ranges,shapes}=streetMeshes06(),paint=streetPaint06()
  const layers={},used=new Set()
  function add(name,build){
    const list=layers[name]=[]
    const put=(k,x,y,z,w,h,d,c,a=0,t=0)=>{
      if(c.startsWith('o#'))return
      if(!ranges[k]||!Number.isFinite(x+y+z+w+h+d+a+t))throw Error('invalid '+[name,k,x,y,z,w,h,d,c])
      if(w*h*d===0)return
      let color=paint(c)
      if(!inside && (k===0||k===4) && [frost,snow,'#e9f1fd','#d3e0f2','#c2d2e8'].includes(c)
          && y>1.2 && h<.32 && w>=1.2 && d>=.43 && w<30 && d<18){
        k=shapes['drift'+Math.abs(Math.round(3*x+z+7*y)%3)]
        h*=w>5?1.74:1.19
        color=[.857,.917,1,27]
      }
      used.add(k)
      list.push([k,x,y,z,w,h,d,...color,a,t])
    }
    const g={box:(...v)=>put(0,...v),ball:(...v)=>put(1,...v),cone:(x,y,z,r,h,c)=>put(2,x,y,z,r*2,h,r*2,c),gable:(...v)=>put(3,...v),soft:(...v)=>put(4,...v),detail:(n,...v)=>put(shapes[n],...v)}
    build(g)
  }
  if(inside){
    add('Lounge',g=>{livingRoom(g);tvFurniture(g);vendingMachine(g);dockedPads(g)
      placeAsset(g,'shortcake',15.79,1.589,5.17,{scale:.88})
      placeAsset(g,'produce',15.693,1.577,.783,{scale:.526,id:16})
      for(let i=0;i<5;i++)g.detail('plate',13.134+i*.143,1.844,.731,.43,.047,.43,i%2?cream12:green12,1.571,1.571)
      for(let i=0;i<3;i++)g.soft(2.322,1.004+i*.177,9.359,4.04,.128,.028,'w#8c5032')
    })
    // 只读原型在打包时隐藏，供五只用餐复用同一份网格。
    for(const [key,type,opt] of [['Tea','pearls',{}],['Berry','pearls',{pink:true}],['Pot','soupPot',{}],['Cake','shortcake',{chestnut:true}],['Strawberry','shortcake',{}]]){
      add('Tableware/'+key,g=>placeAsset(g,type,0,0,0,opt))
    }
    add('Tableware/Flowers',g=>woodyPlant(g,0,0,0,.174,3))
    for(const name of Object.keys(keepsakes23))
      add('Tableware/'+name,g=>placeAsset(g,'hand'+name))
    add('Tableware/Books',g=>{
      ;[cherry,pine,'#45689b'].forEach((c,i)=>pictureBook(g,0,.041+i*.082,0,.435,.082,.34,c,.2*i-.21,i))
    })
    add('Tableware/Lamp',g=>{
      g.detail('tin',0,.037,0,.282,.074,.282,'w#824529')
      g.detail('flask',0,.132,0,.168,.196,.168,green12)
      g.detail('shade',0,.281,0,.357,.232,.357,'+ffdf8f')
      for(const [y,d] of [[.171,.357],[.396,.201]])g.detail('ring',0,y,0,d,.014,d,brass12)
      g.ball(0,.41,0,.052,.05,.052,brass12)
    })
    add('Table',g=>supperTable(g,false))
    add('Served',g=>supperTable(g,true))
    add('Upper',g=>{upperRooms(g,true);lowPartitions(g)})
    // 保留床头板与发条车，床垫与被褥改由原生网格生成。
    layers.Upper=layers.Upper.filter(([,x,y,z,w,h,d])=>!(y===4.229&&w===1.293&&d===2.48))
    for(const folded of [false,true]){
      const label=folded?'Folded':'Quilts'
      const day={active:{time:0},progress:{step:key=>key==='quilt'&&folded?3:0}}
      add(label,g=>playDay(g,day,10,0,[],false,[],true,false))
      if(!folded) layers.Train=layers[label].filter(row=>row[1]>10)
      layers[label]=layers[label].filter(row=>row[1]<10)
      if(!layers.Train.length||!layers[label].length)throw Error('Empty bedroom props')
    }
    layers.Quilts=[];layers.Folded=[]
    for(const side of ['N','E','W','S'])for(const level of [1,2])
      add('Wall'+level+side,g=>walls(g,level,side,true))
    // 室内包只收墙内的窗框、墙身与门扇。积雪雨篷、外壁挂件和窗外花箱留在室外包。
    layers.Wall1S=layers.Wall1S.filter(row=>row[3]<=14.1)
    layers.Wall1N=layers.Wall1N.filter(row=>row[3]>=-.1)
    layers.Wall2N=layers.Wall2N.filter(row=>row[3]>=.9)
    layers.Wall2S=layers.Wall2S.filter(row=>row[3]<=14.1)
    const meshes={}
    for(const i of used){const [first,len]=ranges[i];meshes[i]=mesh.slice(first*6,(first+len)*6)}
    return {meshes,layers,shapes,walkways:[],images:{}}
  }
  add('Ground',g=>{districtGround(g);infill10(g)});add('Horizon',outskirts06);add('Neighbors',surroundings06)
  add('Garden',snowGarden06);add('House',home06);add('Market',market06);add('Shop',konbini)
  // 池基、竹筒与水面照旧。池岸石及石顶雪由原生网格替代。
  layers.House=layers.House.filter(([,x,y,z,w,h,d])=>!(x>14&&x<21&&z< -2.7&&z> -7.55&&(
    (y===.314&&d===.839)||(y===.233&&d===.53)||(d===.634&&h===.172)||
    (x===19.72&&y===.549)||(x===19.82&&y===1.102))))
  buildings06.forEach((v,i)=>{if(i>=2)add('Store'+i,g=>shopFront(g,i,window07))})
  arcade07(add)
  add('Laneways',laneways07)
  // 只给既有路灯挂旗，柱心坐标直接取自街道层。
  const poles=layers.Ground.filter(r=>r[4]===.115 && r[5]===4.5 && r[6]===.115).map(r=>[r[1],r[3],r[3]<26.8?1:-1])
  add('Evening',g=>promenade08(g,poles))
  for(const [name,t] of [['Stop',.1],['Cross',3],['Go',12],['Amber',22]]){
    add(name,g=>drawSignals(g,streetCycle(t)))
    add('LampNorth'+name,g=>northSignals09(g,name))
    // 两处人行灯在任一相位都应各亮一种兔形，不能同时亮或全部熄灭。
    for(const x of [34,43]){
      const bulbs=layers['LampNorth'+name].filter(r=>Math.abs(r[1]-x)<.2 && r[2]<3 && r[10]===1)
      if(!bulbs.length || bulbs.some(r=>(r[2]<2.29)!==(name==='Cross')))throw Error('north signal '+x+' '+name)
    }
  }
  northShops09.forEach((shop,i)=>add('StoreNorth'+i,g=>shop09(g,i,...shop,false)))
  add('StoreNorth0/ChestnutPan',g=>chestnutPan09(frame(g,northShops09[0][0],northShops09[0][1])))
  for(let i=0;i<10;i++)add('StoreNorth1/Dining/Person'+i,g=>dinerActor10(g,i))
  add('North',north09)
  shopRooms10(add,plan.rooms,plan.washers)
  add('StreetSupper',g=>placeAsset(g,'supperForFive',plan.terrace[0],.023,plan.terrace[1],{emptyRunner:true}))
  add('StreetSupper/Hotpot',g=>{
    const [x,z]=plan.terrace
    for(const [i,[dx,dz]] of supperPlaces23.entries())
      placeAsset(g,'dishes',x+dx*.941,.8,z+Math.sign(dz)*.322,{accent:i%2?'g#47675c':'g#a7493b',dinner:true,yaw:dz<0?Math.PI:0})
    placeAsset(g,'soupPot',x,.801,z,{scale:.473})
    for(const q of [-1,1]){
      tin09(g,x+q*.58,.84,z,.108,.081,'g#5f4941')
      tin09(g,x+q*.58,.885,z,.106,.018,joinery23.rim)
    }
  })
  // 店员的脚和手随它走，脚踏台始终留在柜后。以本地脚底为原点拆关节。
  for(const [id] of plan.rooms){
    if(id===19)continue
    const path='Shops/Room'+id+'/Clerk',body=layers[path]
    const n=ROOM10_DEF.find(d=>d[0]===id)[2],k=.64*villagers06[n%6][4]*(n>=6&&n%3===0?.9:1)
    for(const side of [-1,1]){
      const at=body.findIndex(r=>r[0]===1&&Math.abs(r[1]-.423*k*side)<.0001&&Math.abs(r[2]-.002-.118*k)<.0001)
      if(at<0)throw Error('missing shoe in '+path)
      layers[path+(side<0?'/Left':'/Right')]=body.splice(at,1)
    }
  }
  add('TramNorth',northTrain09)
  // 将两个车速下不同的尾灯分离。行驶时只绘制其中一组。
  for(let i=0;i<4;i++){
    const car='Car'+i
    add(car,g=>car06(g,{x:0,z:0,id:i,speed:4}))
    add('stopped',g=>car06(g,{x:0,z:0,id:i,speed:0}))
    const tail=[],brake=[]
    layers[car]=layers[car].filter((row,j)=>{
      if(JSON.stringify(row)===JSON.stringify(layers.stopped[j]))return true
      tail.push(row)
      brake.push(layers.stopped[j])
      return false
    })
    if(tail.length!==2)throw Error('Unexpected rear light count')
    layers[car+'/Tail']=tail
    layers[car+'/Brake']=brake
    delete layers.stopped
  }
  add('Tram',g=>tram06(g,0))
  add('Bell',g=>gardenBell06(g,0))
  for(const actor of walkers06(0,streetCycle(0)))add('Friend'+actor.n,g=>resident06(g,{x:0,z:0,n:actor.n,a:0,pace:0,step:0},0,[0,0,0],true))
  const meshes={}
  for(const i of used){const [first,len]=ranges[i];meshes[i]=mesh.slice(first*6,(first+len)*6)}
  const png=c=>c.toDataURL().split(',')[1]
  return {meshes,layers,shapes,walkways:[...footPaths06,[-63.55,-50.70,-34.45,-42.9],...northPaths09],images:{north:png(northInk09()),signs:png(lettering07(signs06)),faces:png(villagerInk06()),lightmap:png(eveningAtlas08(layers,lampSites)),sky:png(skyBand())}}
}
const files=[...fs.readFileSync(path.join(dir,'雪灯街坊.html'),'utf8').matchAll(/<script src="([^"]+)"/g)].map(m=>m[1]).filter(f=>f!=='街坊镜头.js')
const inside=process.argv.includes('--inside')
const plan={}
if(!inside){
  for(const name of ['arcade','market','evening','north','craft','shops','fittings','wares','delicacies','interiors','displays','laundry','linen_station','conifer','holly'])
    files.push('../../../tools/snow_'+name+'.js')
  const src=fs.readFileSync(path.join(root,'game/snow_street/shop_plan.gd'),'utf8')
  plan.rooms=JSON.parse(src.match(/const LAYOUT\s*:=\s*(\[[\s\S]*?\n\])/)[1])
  plan.washers=[...src.match(/const WASHERS\s*:=\s*\[([^\]]+)\]/)[1].matchAll(/Vector2\(([.\d]+),([.\d]+)\)/g)].map(m=>[+m[1],+m[2]])
  if(plan.washers.length!==8)throw Error('白鲸洗衣机位缺失')
  plan.terrace=JSON.parse('['+src.match(/const TERRACE\s*:=\s*Vector2\((.*?)\)/)[1].replace(/\.(?=,|$)/g,'.0')+']')
  if(plan.rooms.length!==23||plan.rooms.some((entry,i)=>entry[0]!==i+6)||plan.terrace.length!==2)throw Error('shop_plan 格式不正确')
}
if(inside) files.push('../日常进度.js','../小家日常.js','../炉边晚餐.js','../窗边游戏角.js','../客厅电视.js','../../../tools/snow_fittings.js')
files.push('../../../tools/snow_keepsakes.js')
const signage=process.argv.includes('--signage')
if(signage && inside)throw Error('Street signs need the exterior project')
const file=path.join(out,signage?'signage.html':inside?'rooms.html':'bake.html')
fs.writeFileSync(file,'<!doctype html><meta charset="utf-8"><body>'+files.map(f=>'<script src="'+pathToFileURL(path.resolve(dir,f)).href+'"></script>').join('')+
  '<script>try{document.body.textContent=JSON.stringify(('+(signage?collectSigns:collect)+')('+inside+','+JSON.stringify(plan)+'),(k,v)=>typeof v==="number"?Math.round(v*1e6)/1e6:v)}catch(e){document.body.textContent=e.stack}</script>')
function installedShell(){
  const dir=path.join(process.env.LOCALAPPDATA,'ms-playwright')
  const versions=fs.existsSync(dir)?fs.readdirSync(dir).filter(n=>/^chromium_headless_shell-\d+$/.test(n)):[]
  for(const v of versions.sort((a,b)=>b.localeCompare(a,undefined,{numeric:true}))){
    const bin=path.join(dir,v,'chrome-headless-shell-win64/chrome-headless-shell.exe')
    if(fs.existsSync(bin))return bin
  }
  throw Error('Set SNOW_CHROME to a Chromium headless shell')
}
const exe=process.env.SNOW_CHROME||installedShell()
const r=spawnSync(exe,['--headless','--disable-gpu','--disable-background-networking','--disable-extensions','--mute-audio','--user-data-dir='+path.join(out,'profile'),'--dump-dom',pathToFileURL(file).href],{windowsHide:true,encoding:'utf8',maxBuffer:128*1024*1024,timeout:65000})
if(r.error||r.status)throw r.error||Error(r.stderr.slice(-900))
const raw=r.stdout.split('<body>')[1]?.split('</body>')[0]
if(!raw?.startsWith('{"meshes":'))throw Error((raw||r.stderr).slice(0,900))
const data=JSON.parse(raw)
for(const [name,png] of Object.entries(data.images))fs.writeFileSync(path.join(out,name+'.png'),Buffer.from(png,'base64'))
delete data.images
if (!signage) fs.writeFileSync(path.join(out,inside?'rooms.json':'scene.json'),JSON.stringify(data))
console.log(Object.keys(data.meshes).length,'meshes',Object.entries(data.layers).slice(0,16).map(([k,v])=>k+':'+v.length).join(' '))
