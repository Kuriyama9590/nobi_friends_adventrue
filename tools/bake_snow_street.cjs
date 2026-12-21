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
function collect(inside){
  const {mesh,ranges,shapes}=streetMeshes06(),paint=streetPaint06()
  const layers={},used=new Set()
  function add(name,build){
    const list=layers[name]=[]
    const put=(k,x,y,z,w,h,d,c,a=0,t=0)=>{
      if(c.startsWith('o#'))return
      if(!ranges[k]||!Number.isFinite(x+y+z+w+h+d+a+t))throw Error('invalid '+[name,k,x,y,z,w,h,d,c])
      if(w*h*d===0)return
      used.add(k)
      list.push([k,x,y,z,w,h,d,...paint(c),a,t])
    }
    const g={box:(...v)=>put(0,...v),ball:(...v)=>put(1,...v),cone:(x,y,z,r,h,c)=>put(2,x,y,z,r*2,h,r*2,c),gable:(...v)=>put(3,...v),soft:(...v)=>put(4,...v),detail:(n,...v)=>put(shapes[n],...v)}
    build(g)
  }
  if(inside){
    add('Lounge',g=>{livingRoom(g);tvFurniture(g);vendingMachine(g);dockedPads(g)})
    add('Table',g=>supperTable(g,false))
    add('Served',g=>supperTable(g,true))
    add('Upper',g=>{upperRooms(g);lowPartitions(g)})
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
    return {meshes,layers,walkways:[],images:{}}
  }
  add('Ground',districtGround);add('Horizon',outskirts06);add('Neighbors',surroundings06)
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
  for(const [name,t] of [['Stop',.1],['Cross',3],['Go',12],['Amber',22]])add(name,g=>drawSignals(g,streetCycle(t)))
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
  return {meshes,layers,walkways:[...footPaths06,[-63.55,-50.70,-34.45,-42.9]],images:{signs:png(lettering07(signs06)),faces:png(villagerInk06()),lightmap:png(eveningAtlas08(layers,lampSites)),sky:png(skyBand())}}
}
const files=[...fs.readFileSync(path.join(dir,'雪灯街坊.html'),'utf8').matchAll(/<script src="([^"]+)"/g)].map(m=>m[1]).filter(f=>f!=='街坊镜头.js')
const inside=process.argv.includes('--inside')
if(!inside) files.push('../../../tools/snow_arcade.js','../../../tools/snow_market.js','../../../tools/snow_evening.js')
if(inside) files.push('../日常进度.js','../小家日常.js','../炉边晚餐.js','../窗边游戏角.js','../客厅电视.js')
const file=path.join(out,inside?'rooms.html':'bake.html')
fs.writeFileSync(file,'<!doctype html><meta charset="utf-8"><body>'+files.map(f=>'<script src="'+pathToFileURL(path.resolve(dir,f)).href+'"></script>').join('')+
  '<script>try{document.body.textContent=JSON.stringify(('+collect+')('+inside+'),(k,v)=>typeof v==="number"?Math.round(v*1e6)/1e6:v)}catch(e){document.body.textContent=e.stack}</script>')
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
fs.writeFileSync(path.join(out,inside?'rooms.json':'scene.json'),JSON.stringify(data))
console.log(Object.keys(data.meshes).length,'meshes',Object.entries(data.layers).slice(0,16).map(([k,v])=>k+':'+v.length).join(' '))