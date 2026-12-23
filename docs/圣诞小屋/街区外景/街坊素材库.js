// 模型原点在底部，面向 +Z。依赖街景同一套形状和材质；预览和烘焙共用工厂。
function placeAsset(g,key,x=0,y=0,z=0,opt={}){
  const item=streetAssets[key]
  if(!item)throw Error('未知街坊素材 '+key)
  const base=frame(g,x,z,opt.yaw||0),f={},k=opt.scale??1
  for(const kind of ['box','ball','soft','gable','cone','detail']){
    f[kind]=(...args)=>{
      const i=kind==='detail'?1:0
      for(let j=i;j<i+(kind==='cone'?5:6);j++)args[j]*=k
      args[i+1]+=y
      base[kind](...args)
    }
  }
  item.draw(f,opt)
}
function asset11(group,title,draw){return {group,title,draw}}
const streetAssets={
  crane:asset11('电玩城','奶油色抓娃娃机',(f,o)=>crane07(f,o.id??0,true)),
  prizes:asset11('电玩城','六款玩偶',(f,o)=>{for(let i=0;i<6;i++)plush07(f,(i-2.5)*.73,0,0,1,i)}),
  exchange:asset11('电玩城','接待员与奖品柜',f=>exchange07(frame(f,-3.96,-2.5))),
  lift:asset11('电玩城','木格电梯',f=>lift07(frame(f,19.4,-28.25,Math.PI/2),0)),
  noren:asset11('店面','双幅染布暖帘',(f,{w=1.6,h=2.16,accent='#275469'})=>{
    f.box(0,h-.052,0,w,.064,.08,'w#543226')
    const col='f'+accent.slice(-7),ivory='#f8e4b7'
    for(const s of [-1,1]){
      for(let i=0;i<6;i++){
        const v=.024*Math.cos(i*1.55),u=s*w*(i+.56)/12
        const len=h*(.888+.009*Math.sin(1.5*i))
        f.box(u,h-len/2-.047,v,w*.084,len,.054,col)
        f.box(u,h-len+.052,v+.03,w*.084,.024,.009,ivory)
        f.box(u,h-len+.097,v+.03,w*.084,.009,.009,ivory)
      }
      // 绣花圆纹与布耳
      for(let j=0;j<5;j++){
        const a=j*Math.PI*.4
        f.ball(s*w*.253+.097*Math.sin(a),h*.57+.097*Math.cos(a),.061,.106,.106,.017,ivory)
      }
      f.ball(s*w*.253,h*.57,.062,.064,.064,.019,'#eaa54c')
      for(let i=0;i<3;i++)f.box(s*w*(i+.5)/6,h-.072,.044,.088,.136,.038,col)
    }
  }),
  rack:asset11('店面','冷藏陈列架',(f,{seed=0})=>{
    f.box(0,.89,-.28,1.94,1.78,.13,'#d4ded6')
    for(const side of [-1,1])f.box(.963*side,.91,0,.05,1.82,.67,'#f4f3e9')
    for(let row=0;row<4;row++){
      const y=.15+row*.395
      f.box(0,y,0,1.89,.063,.65,'#fff4d9')
      f.box(0,y,.327,1.885,.042,.014,row===3?'#f9993a':'#087b70')
      for(let i=0;i<8;i++){
        const x=(i-3.5)*.226,c=['#ee8642','#469985','#d8a638','#b74859','#e9dfb1'][(seed+row+(i>>1))%5]
        if(row%2===0)f.box(x,y+.18,.11,.184,.29,.186,c)
        else{
          f.detail('tin',x,y+.166,.11,.178,.265,.178,'g'+c)
          f.detail('tin',x,y+.314,.11,.139,.036,.14,'#fbca67')
        }
        f.box(x,y+.18,.205,.122,.071,.014,'#fff4dc')
        if(i%2===0)f.box(x+.116,y,.339,.11,.034,.012,'#fff4da')
      }
    }
    f.box(0,1.76,0,2,.135,.704,'#087667')
    f.box(0,1.686,.266,1.88,.028,.131,'+ffefc3')
  }),
  mug:asset11('店面','可可杯立体灯牌',f=>{
    f.detail('cup',0,.19,0,.33,.38,.33,'g#fce7c8')
    for(let j=0;j<12;j++)f.ball(.182+.084*Math.sin(j*.524),.202+.101*Math.cos(j*.524),0,.048,.048,.048,'#fff3d5')
    for(let j=0;j<3;j++)f.ball(-.091+j*.09,.45+.043*Math.sin(j*3.7),0,.03,.108,.038,'+fff2cf')
  }),
  rice:asset11('店面','海苔饭团灯牌',f=>{
    for(let i=0;i<6;i++)f.soft(0,.071+i*.054,0,.44-i*.052,.148,.121,'#fff9db')
    f.box(0,.101,.067,.184,.211,.026,'#1b3933')
    f.ball(0,.234,.081,.089,.089,.035,'#d93324')
  }),
  cedar:asset11('园艺','枝叶雪松',(g,o)=>snowCedar(g,0,0,o.h||3.5,!!o.distant)),
  tree:asset11('园艺','庭院乔木',(g,o)=>yardTree10(g,0,0,o.h||3.8,o.type||0)),
  hedge:asset11('园艺','冬青绿篱',(g,o)=>hedgeRun10(g,-(o.w||3)/2,0,(o.w||3)/2,0,0,.83,.61,o.seed||3)),
  border:asset11('园艺','雪沿花槽',g=>border10(g,0,0,2.9,.86)),
  bench:asset11('街具','木长凳',g=>bench06(g,0,0)),
  lamp:asset11('街具','纸灯笼',g=>lantern06(g,0,.44,0)),
  bicycle:asset11('街具','单车',(g,o)=>cycle07(g,0,0,o.accent||'#397682')),
  wood:asset11('街具','覆雪柴架',g=>{
    for(const q of [-1,1])g.box(q*1.09,.688,0,.117,1.41,.68,'w#683f30')
    for(let j=0;j<4;j++)for(let i=0;i<8-j%2;i++){
      const x=(i-3.5+(j%2)*.5)*.25,y=.18+j*.239,d=.61+.09*Math.sin(j*5+i*3)
      g.detail('tin',x,y,0,.247,d,.247,'w#7a4630',0,Math.PI/2)
      g.detail('tin',x,y,d/2,.199,.016,.199,i%2?'#dda762':'#ecbf81',0,Math.PI/2)
    }
    g.box(0,1.33,0,2.55,.103,.96,'w#512f27')
    for(let i=-3;i<4;i++)g.ball(i*.342,1.411,0,.69,.24+.06*Math.sin(i),1.03,frost)
  }),
  table:asset11('室内','窗边五人餐桌',(g,o)=>communalTable10(frame(g,-9.5,-4.35),o.id||28,o.accent||'#9a4328',o.wood||'w#743721')),
  counter:asset11('室内','收银台和备料台',(g,o)=>{
    const id=o.id||16,{accent,wood,style}=counterKit23(id)
    workCounters10(frame(g,-ROOM10_CX,-1),o.accent||accent,o.wood||wood,o.style||style,id)
  }),
  kitchen:asset11('室内','制作设备组',(g,o)=>workEquip10(frame(g,-9.5,-1),o.kind||'milktea',o.accent||'#bf3f27',o.wood||'w#78442c')),
  worker:asset11('室内','工作服店员',(g,o)=>clerkBuild10(frame(g,-ROOM10_CX,-ROOM10_CZ),ROOM10_DEF.find(r=>r[0]===(o.id||28))))
}
