/* Replay only the archived scene builders without a browser, GPU, images or asset changes.
   Every call is matched against captured geometry before it can be used as an assembly. */
'use strict'
const fs=require('node:fs'), vm=require('node:vm'),path=require('node:path')
const base=path.resolve(__dirname,'..','..')
const art=path.join(base,'docs','圣诞小屋','街区外景')
const stack=[], definitions=[], hits=[], calls=new Map()
const titles={
  house:'住宅', roof:'屋顶', yard:'庭院', pane:'窗', paneX:'侧窗', entry:'正门', clump:'花丛',
  umbrella:'伞架',figure:'摆件', cat:'猫', garden:'花园', snowCedar:'雪松',smallFir:'杉树',
  ridgeFir24:'山杉',hillFir06:'山杉',winterFlower:'冬花',bench06:'长椅',row:'远宅',
  riverHouse06:'河畔小屋',riverValley06:'河谷',railwayLine06:'铁道',tunnelPortal06:'隧道口',
  railTunnelHills06:'隧道山坡',liner:'隧道内壁',buildMountain:'山体',riverBridge06:'河桥',
  mountainTunnel06:'山道',gardenLamp24:'庭院灯',coping24:'墙帽',snowBoundary06:'边界墙',
  placeAsset:'陈设', bankSlope:'河岸'
}
const pack=fs.readFileSync(path.join(base,"tools","bake_snow_street.cjs"),"utf8")
const collect=pack.slice(pack.indexOf('function collect(inside,plan)'),pack.indexOf('const files=['))
  .replace('list.push([k,x,y,z,w,h,d,...color,a,t])','list.push(Object.assign([k,x,y,z,w,h,d,...color,a,t],{trace:__stack.slice()}))')
  .replace(/return \{meshes,layers,shapes,walkways:.*$/gm,'return layers')
if(!collect.includes('__stack')||!collect.includes('return layers'))throw Error('bake interface changed')
const config={}
const plan=fs.readFileSync(path.join(base,'game/snow_street/shop_plan.gd'),'utf8')
config.rooms=JSON.parse(plan.match(/const LAYOUT\s*:=\s*(\[[\s\S]*?\n\])/)[1])
config.washers=[...plan.match(/const WASHERS\s*:=\s*\[([^\]]+)\]/)[1].matchAll(/Vector2\(([.\d]+),([.\d]+)\)/g)].map(m=>[+m[1],+m[2]])
config.terrace=JSON.parse('['+plan.match(/const TERRACE\s*:=\s*Vector2\((.*?)\)/)[1].replace(/\.(?=,|$)/g,'.0')+']')
for (const inside of [false,true]){
const context=vm.createContext({__stack:stack, inside, config,
  __group(tag,fn,args){
    const label=tag==='placeAsset'?String(args[1]):tag
    const id=definitions.length
    const seq=(calls.get(label)||0)+1
    calls.set(label,seq)
    definitions.push([label,seq])
    stack.push(id)
    try{return fn(...args)}finally{stack.pop()}
  }
})
vm.runInContext('const window=globalThis;const self=globalThis;',context)
const files=Array.from(fs.readFileSync(path.join(art,'雪灯街坊.html'),'utf8').matchAll(/<script src="([^"]+)"/g),m=>m[1])
  .filter(f=>f!=='街坊镜头.js').map(f=>path.resolve(art,f))
if(inside){
  for (const k of ['日常进度','小家日常','炉边晚餐','窗边游戏角','客厅电视'])files.push(path.resolve(art,'../'+k+'.js'))
  for(const k of ['fittings','keepsakes'])files.push(path.resolve(base,'tools','snow_'+k+'.js'))
}
else for(const k of ['arcade','market','evening','north','craft','shops','fittings','wares','delicacies','interiors','displays','laundry','linen_station','conifer','holly','keepsakes'])
  files.push(path.resolve(base,'tools','snow_'+k+'.js'))
for(const file of files){
  if(!file.startsWith(base+path.sep))throw Error('unexpected input')
  let js=fs.readFileSync(file,'utf8')
  js=js.replace(/function\s+([A-Za-z_]\w*)\s*\(/g,(s,fn)=>{
    if(!Object.hasOwn(titles,fn) && (fn.length<5 || /^(?:c10|mesh|parse|points|vertex|coord|array|frame|paint|ncoord|range|lighten|normal|hash|shape|detail|rotate|matrix|blend|dummy|setup|random|scale|transform)/i.test(fn)))return s
    return 'function '+fn+'(...__a){return __group("'+fn+'",_capture_'+fn+',__a)} function _capture_'+fn+'('
  })
  vm.runInContext(js,context,{filename:path.basename(file),timeout:2000})
}
const doc=vm.runInContext('('+collect+')(inside,config)',context,{timeout:16000})
for(const [key,rows] of Object.entries(doc)){
  if(key.startsWith('Friend') || key.includes('/Clerk') || key.includes('/Dining/'))continue
  const side=inside?'Rooms':'District'
  for(const r of rows)hits.push([side+'/'+key,r[0],...r.slice(1,7).map(v=>Math.round(v*1e6)/1e6),r.trace||[],r[10]])
}
}
const target=process.argv[2]
const index=new Map(),used=[]
for(const hit of hits)hit[8]=hit[8].map(id=>{
  if(!index.has(id)){index.set(id,used.length);used.push(definitions[id])}
  return index.get(id)
})
if(target)fs.writeFileSync(target,JSON.stringify({definitions:used,hits,titles}),{flag:'wx'})
console.log('trace',hits.length,used.length,calls.size)
