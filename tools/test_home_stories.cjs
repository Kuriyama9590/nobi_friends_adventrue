'use strict'
// 在 Node 内以原始离线资源采样，检查每次拖时间条得到的结果。
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const assert = require('node:assert/strict')
const root = path.join(__dirname, '..', 'docs', '圣诞小屋')
const read = name => fs.readFileSync(path.join(root, name), 'utf8')
const scripts = [...read('平安夜的小家.html').matchAll(/<script src="([^"]+)"/g)].map(m=>m[1])
const context = vm.createContext({})
for(const name of scripts)vm.runInContext(read(name),context,{filename:name})
const {homeStories,storyCast,storyJoint,castFor,winterDays,friendsData,storyFaces,bathPairs} =
  vm.runInContext('({homeStories,storyCast,storyJoint,castFor,winterDays,friendsData,storyFaces,bathPairs})',context)
const day=winterDays()
assert.equal(day.tasks.length,14)
assert.equal(day.tasks.reduce((n,a)=>n+a.steps.length,0),43)
assert.equal(new Set(homeStories.map(s=>s.id)).size,6)
day.progress.act('soup')
day.progress.act('foam')
const check = (...args) => args.forEach(x => {if(typeof x==='number')assert.ok(Number.isFinite(x))})
const palm=vm.runInContext('palm',context)
const drawn=[]
function record(...v){check(...v);drawn.push(v)}
const kit={ball:check,box:check,soft:(...args)=>record('soft',...args),cone:check,detail:record}
let count=0
for(const task of homeStories){
  assert(!day.tasks.some(a=>a.id===task.id))
  function pose(time,pair){
    day.active={task,time}
    day.shadows=[]
    const actors=castFor(task.mode,0,[true,true],pair)
    drawn.length=0
    storyCast(kit,day,actors)
    if(task.id==='cook'){
      const [,x,y,z,,h,d,,,tilt]=drawn.find(v=>v[7]==='m#fff8db')
      const [gx,gy,gz]=palm(actors.find(a=>a.id===2),-1)
      assert(Math.abs(Math.hypot(x-gx,y-gy,z-gz)-Math.hypot(.228,.332))<1e-6,'刀刃到手的距离变化')
      assert(y-(h*Math.abs(Math.cos(tilt))+d*Math.abs(Math.sin(tilt)))/2>1.642,'刀刃穿过砧板')
    }
    if(task.id==='ski'){
      assert.equal(actors.length,5)
      assert(actors.every(a=>a.sit))
      const pads=drawn.filter(v=>v[0]==='soft'&&['#118c81','#cc3937'].includes(v[7]))
      assert.equal(pads.length,2,'每人一只手柄')
      for(const [id,pad] of pads.entries()){
        const a=actors.find(a=>a.id===id)
        const left=palm(a,-1),right=palm(a,1)
        const offset=left.map((n,k)=>pad[k+1]-(n+right[k])*.5)
        assert(Math.hypot(...offset)<.09,'手柄离开双手')
        assert(Math.abs(pad[4]-.308)<.001,'手柄尺寸发生变化')
      }
    }
    if(task.id==='dinner'){
      const bowls=drawn.filter(v=>v[0]==='bowl')
      assert.equal(bowls.length,5)
      assert.equal(drawn.filter(v=>v[0]==='cushion').length,5)
      for(const [i,a] of actors.entries()){
        assert(a.sit)
        const [,x,y,z,,h]=bowls[i]
        const hands=[palm(a,-1),palm(a,1)]
        const [dx,dy,dz]=[x,y,z].map((v,j)=>v-(hands[0][j]+hands[1][j])/2)
        const gap=(a.id===4?39:45)*friendsData[a.id].scale
        assert(Math.abs(Math.hypot(dx,dy,dz)-gap)<1e-6,'捧碗时脱手')
        assert(y-h*.5>.903,'碗底低于圆桌')
      }
    }
    assert.equal(actors.length,['dinner','swim','ski'].includes(task.id)?5:2)
    assert.equal(new Set(actors.map(a=>a.id)).size,actors.length)
    if(task.mode===7){
      const swimmer=actors.find(a=>a.id===0)
      for(const a of actors){
        assert(((a.x-17.45)/2.825)**2+((a.z+5.07)/2.08)**2<.76,'超出温泉内部')
        if(a!==swimmer)assert(Math.hypot(swimmer.x-a.x,swimmer.z-a.z)>.83,'游泳时挤到伙伴')
      }
    }
    if(task.mode===6){
      for(const a of actors){
        if(a.z>=3.246&&a.z<=3.517)assert(a.y>=5.039,'脚穿过缸沿')
        if(a.z>=3.9)assert(Math.hypot(a.x-17.85,a.z-4.56)>.66,'碰到水桶')
      }
    }
    for(const a of actors){
      for(const v of [a.x,a.y,a.z,a.yaw])assert(Number.isFinite(v))
      if(a.face&&a.face!=='smile')assert(storyFaces.png[storyFaces.index[a.id][a.face]])
      for(const [,feature,,tr,name] of friendsData[a.id].pieces){
        const joint=tr.slice(9),part=tr.slice(0,9)
        storyJoint(a,feature,name,joint,part)
        check(...joint,...part)
        if(name.endsWith('_hand'))assert(Math.hypot(joint[0],joint[1]-39,joint[2])<67,task.id+' 手离身体过远')
      }
    }
    return actors
  }
  for(let pair=0;pair<(task.mode===6?bathPairs.length:1);pair++){
    const ref=JSON.stringify(pose(task.duration*.47,pair))
    for(let i=0;i<=task.duration*24;i++){
      pose(i/24,pair)
      count++
    }
    assert.equal(JSON.stringify(pose(task.duration*.47,pair)),ref)
  }
}
assert.equal(day.progress.step('soup'),1)
assert.equal(day.progress.step('foam'),1)
console.log('6 段，含四组浴缸搭档，共 '+count+' 帧。角色、表情、重播复现与进度检查通过。')

// 独立的客厅圆桌日常回归：五只入座、圆桌与完成浓汤后的五只碗。
const playDay=vm.runInContext('playDay',context)
for(const mode of [1,4]){
  const daily=winterDays()
  function dailyCast(label){
    const actors=castFor(mode,0,[true,true],0)
    drawn.length=0
    playDay(kit,daily,mode,0,actors,0,[true,true],false,false)
    assert.equal(drawn.filter(v=>v[0]==='cushion').length,5,`mode ${mode} ${label} 应有五个软垫凳`)
    assert.ok(drawn.some(v=>v[0]==='tin'&&Math.abs(v[4]-1.107)<1e-6),`mode ${mode} ${label} 应有宽 1.107 的圆桌`)
    assert.equal(actors.length,5,`mode ${mode} ${label} 应有五位角色`)
    assert.equal(new Set(actors.map(a=>a.id)).size,5,`mode ${mode} ${label} 角色应各不相同`)
    return drawn.filter(v=>v[0]==='bowl')
  }
  assert.equal(dailyCast('日常').length,0,`mode ${mode} 未盛汤时不应画碗`)
  for(let i=0;i<4;i++)daily.progress.act('soup')
  assert.equal(daily.progress.step('soup'),4)
  const bowls=dailyCast('汤后')
  assert.equal(bowls.length,5,`mode ${mode} 汤后应有五只碗`)
  for(const bowl of bowls){
    const d=Math.hypot(bowl[1]-7.72,bowl[3]-6.46)
    assert.ok(d<=0.56,`mode ${mode} 碗离圆桌中心 ${d.toFixed(3)}`)
  }
}
console.log('客厅圆桌日常回归通过：mode 1/4 五凳、圆桌、五人及汤后五碗。')

// 沿南窗检查家具实际绘制的横向范围，点心台包括桌上的物件。
const {tvFurniture,vendingMachine,snackBench,snackSpace,tvCorner,sodaPaint}=
  vm.runInContext('({tvFurniture,vendingMachine,snackBench,snackSpace,tvCorner,sodaPaint})',context)
function bounds(draw){
  drawn.length=0
  draw(kit)
  return [Math.min(...drawn.map(v=>v[1]-v[4]/2)),Math.max(...drawn.map(v=>v[1]+v[4]/2))]
}
const tv=bounds(tvFurniture)
const machine=bounds(vendingMachine)
for(const color of sodaPaint){
  assert.equal(drawn.filter(v=>v[0]==='tin'&&v[7]==='g'+color).length,4,'每种口味上架四罐')
  assert.equal(drawn.filter(v=>v[0]==='soft'&&v[7]===color).length,1,'每种口味一个按键')
}
const bench=bounds(g=>snackBench(snackSpace(g)))
const rug=bounds(tvCorner)
assert(tv[1]<machine[0]&&rug[1]<machine[0]&&machine[1]<bench[0],'贩卖机与电视柜、地垫或点心台重叠')
assert.equal(drawn.filter(v=>v[0]==='cushion'&&v[2]<.7).length,3,'观赛小坐垫')
console.log('窗边游戏角回归通过：家具间隔、三只小坐垫、三种饮料及按键。')

const {nookCabinet,nookCurtains,loungeFurniture,povPad}=
  vm.runInContext('({nookCabinet,nookCurtains,loungeFurniture,povPad})',context)
const backOfSofa=drawn.find(v=>v[7]==='l#ad3142')
bounds(nookCabinet)
const drawers=drawn.filter(v=>v[7]==='w#c5885d')
assert.equal(drawers.length,9)
const top=drawn.find(v=>v[0]==='soft'&&v[4]>4)
assert(top[3]+top[6]/2<backOfSofa[3]-backOfSofa[6]/2,'柜面穿进沙发靠背')
bounds(loungeFurniture)
for(const footstool of drawn.filter(v=>v[0]==='cushion')){
  for(const face of drawers){
    const depth=footstool[6]*Math.abs(Math.cos(footstool[8]))+footstool[4]*Math.abs(Math.sin(footstool[8]))
    assert(face[3]-face[6]/2-(footstool[3]+depth/2)>.5,'脚凳挡住抽屉')
  }
}
for(const closed of [0,.5,1]){
  bounds(g=>nookCurtains(g,closed))
  const panels=drawn.filter(v=>v[0]==='nookLinen')
  assert.equal(panels.length,2)
  const gap=panels[1][1]-panels[0][1]-panels[0][4]
  assert(closed===1?Math.abs(gap)<.001:gap>0)
  assert(panels[0][2]-panels[0][5]/2>top[2]+top[5]/2)
}
for(const id of [0,1])for(const press of [0,1]){
  bounds(g=>povPad(g,id,0,0,0,press,0))
  assert.equal(drawn[0][7],id?'#cc3937':'#118c81')
}
console.log('抽屉前方、柜背、滑帘和两种手柄配色检查通过。')
