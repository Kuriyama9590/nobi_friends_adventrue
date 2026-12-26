// 同一组单品可独立预览，也可放入橱窗、台面和墙柜。数字是商户编号，不是房间序号。
const storeTitles23=['小椿花舍','青岚茶行','月兔堂','七宝杂货','麦穗巷','半刻咖啡','海鸥鲜铺','福满家','石磨小院','松子仓','田野集','红果篮','栗香记','灯下大排档','糖燕子','松风茶屋','千羽纸铺','琉璃花房','雪灯便利店','咔嗒玩具屋','拾光写真','白鲸洗衣','鹿角奶茶']
storeTitles23.forEach((title,k)=>{
  const id=k+6
  if(id===19)return
  for(let v=0;v<3;v++){
    streetAssets['stock'+id+'_'+v]=asset11(id<18?'商店街商品':'街角商品',title+' · '+['主陈列','柜台组','窗边组'][v],g=>{
      if(!wares23(g,id,0,0,0,v))delicacies23(g,id,0,0,0,v)
    })
  }
})

function stock23(g,id,v,x,y,z,scale=1,yaw=0){
  placeAsset(g,'stock'+id+'_'+(v%3),x,y,z,{scale,yaw})
}

function shopFloor23(g,{id,accent,cx},trim){
  g.box(6,-.128,3.7,12.16,.282,7.57,trim)
  if([12,13,14,24,27,28].includes(id)){
    // 小块釉砖铺成斜向色带，柜前一排耐磨的深色包边。
    const colors=id===12||id===27?['#96b4b9','#bfcbc7','#c7d6cb']:['#b99885','#ddc4aa','#e4d1ba']
    for(let j=0;j<10;j++)for(let k=0;k<16;k++){
      const m=j===0||j===9||k===0||k===15?0:1+((k+j)%2)
      g.box((k+.5)*.75,.023,(j+.5)*.74,.743,.064,.733,colors[m])
    }
  }else{
    const pale=[6,8,10,22,23,25].includes(id)
    const across=[7,8,11,18,20,26].includes(id)
    const wood=pale?['w#c28b5b','w#cf9967','w#d29e74','w#ce935d']:['w#976041','w#9e6644','w#ac7756','w#a16e48']
    const count=across?22:32,run=across?12:7.4,wide=(across?7.4:12)/count
    for(let j=0;j<count;j++){
      let left=0
      for(let k=0;k<5&&left<run;k++){
        const l=Math.min(run-left,(k?1:.36+.20*((j*7+id)%4))*run*.32)
        const a=left+l*.5,b=(j+.5)*wide
        g.box(across?a:b,.023,across?b:a,l-.003,.064,wide-.004,wood[(j+k*3+id)%4],across?0:1.570796)
        left+=l
      }
    }
  }
  const mat=frame(g,1.32,6.718)
  mat.soft(0,.062,0,2.09,.014,1.018,'f'+accent)
  for(const z of [-.417,.417])mat.box(0,.071,z,1.97,.004,.022,'f#efcf95')
  for(let j=-2;j<=2;j++){
    mat.box(j*.277,.072,0,.141,.005,.141,'f#fed484',.7854)
    mat.box(j*.277,.075,0,.088,.003,.088,'f'+accent,.7854)
  }
  for(const q of [-1,1]){
    for(let i=0;i<14;i++)mat.soft(1.074*q,.062,(i-6.5)*.065,.106,.012,.019,'f#d0ad77')
  }
  for(let j=-2;j<=2;j++)g.box(cx+j*.706,.059,2.289,.572,.006,.124,'m#ba8c57')
}

// 后墙展柜只往室内探出约一米。两侧各自围绕作坊主件，避免占用员工退场通道。
function workWall23(f,{id,wood,accent,front},span){
  const motif={6:'vineWindow',8:'bamboo',10:'bakerHearth',11:'copperMill',14:'moonPine',
    16:'harvest',17:'harvest',20:'sweetWheel',21:'pineScreen',23:'vineWindow',25:'rail',22:'paper'}
  if(!motif[id])return false
  const key=motif[id],r=(span-.35)/2
  const pedestal=(x,w,y,tone)=>{
    f.soft(x,(y+.055)*.5,.681,w,y-.055,.704,tone)
    f.soft(x,y-.033,.689,w+.032,.066,.789,wood)
    f.box(x,y-.089,1.041,w-.014,.026,.027,'m#d2a561')
    for(let q of [-1,1])f.soft(x+q*w*.23,y*.51+.03,1.035,w*.431,y*.68,.028,wood)
  }
  if(key==='bamboo'){
    const tray=2*r/5
    for(let j=-2;j<=2;j++){
      const x=tray*j,y=.516+.113*(2-Math.abs(j))
      pedestal(x,tray-.074,y,front)
      placeAsset(f,j===-1||j===2?'bambooLid':'wagashiSteamer',x,y,.714,{yaw:.27*j})
      f.soft(x,1.504,.694,tray-.039,.055,.716,wood)
      if(j%2===0)stock23(f,id,1+j*.5,x,1.5315,.708,.86)
      else placeAsset(f,'wagashiSteamer',x,1.5315,.712,{layers:1,scale:.946})
    }
    return true
  }
  if(key==='harvest'){
    const items=id===16?['winterCarrots','winterMushroom','winterCabbage']:['winterFruit']
    const n=Math.floor(2*r/1.16),p=2*r/n
    for(let i=0;i<n;i++){
      const x=(i-(n-1)/2)*p,y=.433+.118*(i%2)
      pedestal(x,p-.045,y,front)
      if(id===16||i%2===0)placeAsset(f,items[i%items.length],x,y,.728,{scale:1.077,yaw:i*.65})
      else stock23(f,id,i,x,y,.743,1.09)
      const h=1.291+.096*(i%2)
      f.soft(x,h,.716,p-.015,.058,.713,wood)
      if(id===16&&i%2===1)placeAsset(f,'winterMushroom',x,h+.029,.732,{scale:.894})
      else stock23(f,id,(i+1)%3,x,h+.029,.747,.98)
      // 果绿色搪瓷标签，黄铜销与两道手写粉笔。
      f.soft(x,y-.145,1.083,.318,.149,.024,front)
      f.soft(x,y-.145,1.098,.281,.117,.015,'#f1d6a0')
      for(let q of [-1,1])f.ball(x+q*.117,y-.106,1.114,.023,.022,.015,'m#a37236')
      for(let k=0;k<2;k++)f.box(x-.027*k,y-.124-k*.041,1.11,.159-.05*k,.018,.018,'#684730')
    }
    return true
  }
  if(key==='paper'||key==='rail'){
    const paper=key==='paper'
    const n=paper?5:3,p=2*r/n
    for(let j=0;j<n;j++){
      const x=(j-(n-1)*.5)*p,top=(paper?.721:.567)+.118*Math.cos(j*2.171)
      pedestal(x,p-.046,top,front)
      if(paper){
        for(let i=0;i<6;i++){
          const h=.614+.068*((i+j)%4)
          tin09(f,x+(i%3-1)*.19,top+h*.5,.55+Math.floor(i/3)*.26,.178,h,['k#f3ce85','k#dbc69f','k#c5756d','k#80a796','k#738399'][(j+i)%5])
          tin09(f,x+(i%3-1)*.19,top+h*.67,.55+Math.floor(i/3)*.26,.184,.056,'k#774232')
          tin09(f,x+(i%3-1)*.19,top+h,.55+Math.floor(i/3)*.26,.097,.005,'#643c2a')
        }
        if(j%2===1)lantern06(f,x,1.73,.68,.66,false)
      }else{
        for(let i=-1;i<=1;i++)f.soft(x+i*.316,top+.148,.722,.284,.295,.317,['p#a74b37','p#d59641','p#357478'][i+1])
        if(j===1)placeAsset(f,'handTrain',x,top+.295,.735,{scale:1.42})
        else stock23(f,id,j,x,top+.295,.735,1.023)
        f.soft(x,1.61,.675,p-.048,.064,.681,wood)
        for(let i=-2;i<=2;i++)f.gable(x+i*.23,1.76,.698,.207,.231,.301,i%2?'#f6b349':front)
      }
    }
    return true
  }
  const compact=key==='copperMill',opener=key==='sweetWheel'
  const scale=compact?1.093:(opener?1.08:(key==='bakerHearth'?.972:1.004))
  const base=compact?.79:(opener?.394:.16)
  const edge=compact?.72:(opener?.89:1.049)
  pedestal(0,edge*2-.031,base,front)
  placeAsset(f,key,0,base,key==='bakerHearth'?.654:.641,{green:id===23,accent,scale,tint:'#9e372e'})
  for(let q of [-1,1]){
    const width=r-edge-.052,x=q*(r+edge)*.5
    const h=.552+.11*q
    pedestal(x,width-.03,h,wood)
    const levels=[h,1.192+.115*q]
    if(compact||key==='vineWindow')levels[1]+=.098
    for(let j=0;j<2;j++){
      if(j)f.soft(x,levels[j]-.037,.73,width,.074,.689,wood)
      if(key==='vineWindow'&&q<0&&!j&&id===6)placeAsset(f,'handBouquet',x,h,.697,{scale:.717})
      else stock23(f,id,j+(q>0?1:0),x,levels[j],.739,Math.min(1.061,width*.956))
    }
    for(let j=0;j<3;j++)f.soft(q*(edge+.071*j),1.082,.483,.045,1.964,.074,j===1?'m#ce9e56':wood)
  }
  return true
}

// 24 号雪灯便利店后墙：两台敞门饮品冷藏陈列柜 + 关东煮/热包暖柜，替换通用三层板墙。
// 只占后墙展陈带（z .45..1.08），不进柜台工作区；碰撞块、柜台中心与桌凳坐标均取自 shop_plan，不在此改动。
function konbiniWall24(f,{accent},span){
  const zinc='m#3d4a52',steel='m#cfd6da',glow='+dff2f4',lamp='+eafcff'
  const pop=['#e8833c','#2e8ba3','#f2dfae','#c9503e','#3f7d5a','#f7f4ea']
  // 左：两台冷藏陈列柜，层灯加价签条，四层分别摆瓶装、利乐、高瓶与礼盒。
  for(let c=0;c<2;c++){
    const u=-1.8+c*2.04,w=1.84,d=.56,zb=.46,zf=zb+d,mid=zb+d*.5
    f.soft(u,.125,mid,w-.02,.14,d-.02,zinc)
    f.soft(u,1.1,zb+.03,w-.1,1.81,.03,glow)
    for(const q of [-1,1])f.soft(u+q*(w/2-.03),1.1,mid,.06,1.81,d,zinc)
    f.soft(u,2.04,mid,w,.07,d,zinc)
    f.soft(u,1.99,mid,w-.24,.016,.05,lamp)
    for(let s=0;s<4;s++){
      const stop=.62+s*.4
      f.detail('tin',u+(s%2?.012:0),stop,mid,w-.16,.03,d-.1,steel)
      for(let k=0;k<3;k++)f.box(u+(k-1)*.52,stop+.026,zf+.006,.12,.034,.006,'+fdfdf2')
      for(let k=0;k<6;k++){
        const x=u+(k-2.5)*.27,col=pop[(k+c*2+s)%6]
        if(s===1){
          f.gable(x,stop+.135,mid-.02,.15,.26,.12,col)
          f.box(x,stop+.16,mid+.045,.09,.14,.004,'#fff6e2')
        }else if(s===2){
          cyl10(f,x,stop+.16,mid,.11,.3,col)
          cyl10(f,x,stop+.33,mid,.075,.045,'m#e6ae52')
          f.box(x,stop+.2,mid+.056,.075,.12,.004,'#fff6e2')
        }else if(s===3){
          f.soft(x,stop+.115,mid-.01,.2,.21,.13,col)
          f.box(x,stop+.12,mid+.058,.13,.12,.005,'#fff6e2')
        }else{
          cyl10(f,x,stop+.115,mid,.105,.21,col)
          cyl10(f,x,stop+.24,mid,.07,.03,'#efeadf')
          f.box(x,stop+.14,mid+.053,.066,.09,.004,'#fff6e2')
        }
      }
    }
  }
  // 右：关东煮/热包暖柜——薄荷柜身、两层玻璃展架，左蒸包右汤锅串签，顶上暖灯。
  const wu=1.99,w=1.46,zb=.46,zf=zb+.5,mid=zb+.25
  f.soft(wu,.3075,mid,w,.505,.46,'w#9c6a43')
  f.soft(wu,.3,zf-.018,w-.12,.4,.018,'f'+accent)
  f.soft(wu+.5,.47,zf+.008,.04,.1,.02,'m#e6ae52')
  for(const q of [-1,1])for(const p of [-1,1])
    f.soft(wu+q*(w/2-.035),.93,zb+.05+p*(zf-zb-.1),.05,.74,.05,'m#a47744')
  f.soft(wu,1.3,mid,w,.05,.5,'w#8b583b')
  f.ball(wu,1.255,mid,.1,.06,.1,'+ffca7a')
  f.soft(wu,1.277,mid,w-.3,.014,.2,'+ffd9a0')
  for(const [y,section] of [[.78,'buns'],[1.04,'oden']]){
    f.soft(wu,y,mid,w-.16,.024,.42,'g#e8f0ea')
    if(section==='buns'){
      f.detail('tin',wu-.4,y+.012,mid-.02,.4,.02,.3,steel)
      for(let k=0;k<2;k++)for(let j=0;j<2;j++)
        f.ball(wu-.46+k*.13,y+.055+j*.07,mid-.02+(k%2)*.02,.125,.075,.125,j?'#fff2dc':'#f7e8cb')
    }else{
      cyl10(f,wu+.33,y+.065,mid+.02,.38,.13,'m#a87543')
      cyl10(f,wu+.33,y+.135,mid+.02,.32,.014,'g#c98f52')
      for(let k=0;k<4;k++){
        const x=wu+.2+k*.09
        limb10(f,x-.02,y+.1,mid+.08,x+.03,y+.3,mid-.04,.012,'w#d9b06a')
        f.ball(x+.005,y+.19,mid+.028,.05,.05,.05,k%2?'#fff2dc':'#f2dfae')
      }
    }
  }
}

function shopWall23(g,kit){
  const {cx,id,wood,board,accent,kind}=kit
  // 工作区一端要留出踏台落脚和离柜转弯用的净空。
  const l=cx>6?.32:cx+3.42,r=cx>6?cx-3.42:11.68
  const span=r-l,mid=(l+r)*.5
  const f=frame(g,mid,0),grill=[18,20].includes(id)
  const backdrop=[11,15,21,26].includes(id)?'w#603c32':'w#764e38'
  f.box(0,1.386,.249,span,2.662,.388,backdrop)
  for(const q of [-1,1]){
    f.soft(q*(span*.5-.064),1.363,.573,.127,2.613,.704,wood)
    for(const y of [.22,2.09,2.52])f.box(q*(span*.5-.064),y,.93,.082,.044,.026,'m#d1a566')
  }
  if(workWall23(f,kit,span)){
    // 店名牌单独安装在所有展柜的压顶上。
  }else if(id===26){
    // 三幅错落的雪夜照片，中景是实物相机和相册。
    for(let k=-1;k<=1;k++){
      const w=span*.291,x=k*span*.303,y=1.177+.077*Math.cos(k*3.)
      f.box(x,y,.486,w,1.567,.109,'m#b99562')
      f.box(x,y,.547,w-.131,1.438,.024,'#ffebc8')
      f.box(x,y,.566,w-.224,1.328,.018,['#516d8b','#6380a1','#624666'][k+1])
      f.ball(x+.28,y+.231,.591,.266,.264,.031,'+fff1b5')
      for(let j=-1;j<=1;j++)f.ball(x+j*w*.229,y-.413,.602,w*.405,.373+.137*Math.cos(k+j*7),.058,frost)
      star07(f,x-.244,y+.192,.629,.151,ivory07)
    }
  }else if(grill){
    const n=Math.max(2,Math.floor((span-.6)/1.54)),gap=(span-.48)/n
    f.box(0,.522,.664,span-.272,.934,.802,wood)
    for(let j=0;j<n;j++){
      const x=(j-(n-1)*.5)*gap
      tin09(f,x,1.242,.761,.777,.506,iron)
      tin09(f,x,1.521,.761,.843,.061,'m#bd8154')
      f.ball(x,1.569,.761,.763,.232,.768,glaze09)
      f.ball(x,1.711,.761,.166,.112,.18,bean09)
      for(let t=-2;t<=2;t++)f.box(x+t*.109,.676,1.067,.057,.206,.022,'+ff7618')
      if(j<n-1)limb10(f,x+gap*.5,1.98,.684,x+gap*.5,1.438,.77,.028,'m#ba8148')
    }
    f.box(0,1.987,.638,span-.257,.12,.827,iron)

  }else if(id===24){
    // 24 号便利店专属后墙：饮品冷藏陈列柜与关东煮/热包暖柜，摆脱通用三层板墙。
    konbiniWall24(f,kit,span)
  }else if([7,11,28].includes(id)){
    const length=span-.36
    curatedShelf10(frame(g,mid-(length+.31)*.5,0),length,wood,kind)
  }else{
    const levels=id===6||id===23?[.29,1.17]:[.286,.912,1.541]
    let n=Math.max(3,Math.floor((span-.315)/1.135))
    const pitch=(span-.315)/n
    for(let i=0;i<n;i++){
      const x=(i-(n-1)*.5)*pitch
      if(i<n-1)f.soft(x+pitch*.5,1.073,.684,.042,2.031,.611,wood)
      for(let j=0;j<levels.length;j++){
        const y=levels[j]
        f.soft(x,y,.728,pitch-.024,.065,.721,wood)
        f.box(x,y,.992,pitch-.068,.063,.019,'m#ba8955')
        // 同类货品不沿墙平铺一整排。中层有的格子只摆一叠包装纸或空木盒。
        if((i*3+j+id)%5===0){
          for(let b=0;b<3;b++)f.soft(x,y+.069+b*.073,.722,pitch*.637,.073,.371,b===1?'k#e3ce9e':wood,b*.049)
          continue
        }
        const size=Math.min(1.01,pitch*.87)
        stock23(f,id,i*2+j,x,y+.0325,.748,size)
      }
    }
  }
  f.box(0,2.421,.548,span,.627,.224,'f'+accent)
  board06(f,board,0,2.417,.712,Math.min(2.378,span*.54),.552)
  for(const q of [-1,1]){
    for(let j=0;j<3;j++)f.box(q*(span*.5-.21-j*.085),2.417,.669,.031,.551,.021,'m#daae68')
    f.box(q*(span*.5-.308),2.793,.517,.694,.072,.672,wood)
    f.box(q*(span*.5-.308),2.748,.746,.526,.028,.047,'+ffe1a4')
  }
}

function shopIsland23(g,kit,[x,z,w,d,kind],row){
  const {id,accent,wood}=kit
  const fresh=['produce','fruit','bins','bouquet','garden','gifts','roast','leaf','mill','plants'].includes(kind)
  const f=frame(g,x,z)
  const top=.885,base=.055
  if(kind==='mill'||kind==='bouquet'||kind==='garden'||kind==='fruit'){
    // 四周都能挑货的小圆岛，台沿嵌两道铜箍。主陈列附在独立圆盘上。
    const s=Math.min(w,d)
    tin09(f,0,.107,0,s*.821,.104,'w#653e2e')
    tin09(f,0,.467,0,s*.787,.641,wood)
    for(let i=0;i<24;i++){
      const a=i*Math.PI/12
      f.soft(s*.399*Math.sin(a),.459,s*.399*Math.cos(a),s*.094,.622,.047,i%3?wood:'w#ad693e',a)
    }
    for(const y of [.248,.685])f.detail('ring',0,y,0,s*.855,.04,s*.855,'m#c99355')
    tin09(f,0,top-.058,0,s,.116,'w#b16a3d')
    if(kind==='mill'){
      tin09(f,0,top+.121,0,s*.746,.242,'#918578')
      tin09(f,0,top+.27,0,s*.668,.056,'m#696153')
      stock23(f,id,1,0,top+.298,0,1.1)
    }else if(kind==='fruit'&&row===0)placeAsset(f,'winterFruit',0,top,0,{scale:1.57})
    else stock23(f,id,kind==='fruit'?row:0,0,top,0,Math.min(1.388,s*.836))
    return
  }
  if(kind==='lens'){
    // 相机架落在碰撞盒内。
    for(let j=0;j<3;j++)rod07(f,0,1.34,0,.532*Math.sin(2.094*j),base,.462*Math.cos(2.094*j),.051,'w#744629')
    f.soft(0,1.527,0,.987,.65,.509,'#393336')
    f.soft(-.173,1.864,0,.362,.147,.372,'m#c4a371')
    for(const [v,diam,mat] of [[.266,.484,'m#c79451'],[.32,.418,'#393336'],[.402,.381,'g#204064']])disk07(f,0,1.531,v,diam,.109,mat)
    return
  }
  const casework=kind==='display'||kind==='wagashi'||kind==='deli'||kind==='ice'
  placeAsset(f,fresh?'slatCabinet':'timberCabinet',0,base,0,{w,d,accent,wood,kind:casework?'bake':kind})
  const rows=d>=1.36?2:1
  const n=kind==='produce'?3:Math.max(1,Math.floor(w/.98)),pitch=(w-.116)/n
  for(let j=0;j<rows;j++){
    const deep=(d-.118)/rows,v=(j-(rows-1)*.5)*deep
    const raise=rows===2&&j===0?.126:0
    if(raise)f.soft(0,top+raise*.5,v,w-.118,raise,deep-.012,wood)
    for(let k=0;k<n;k++){
      const u=(k-(n-1)*.5)*pitch
      if(kind==='scale'&&k===0){
        placeAsset(f,'marketScale',u,top,v,{accent,reading:.15*id,scale:Math.min(1.166,pitch)})
        continue
      }
      if(kind==='produce'){
        const basket=['winterMushroom','winterCabbage','winterCarrots','winterCabbage','winterCarrots','winterMushroom'][j*3+k]
        placeAsset(f,basket,u,top+raise,v,{scale:Math.min(pitch-.058,deep-.022)/.648,yaw:.61*k+.37*j})
        continue
      }
      if(kind==='brew'&&k===0){
        placeAsset(f,'copperMill',u,top,v,{scale:.786})
        continue
      }
      const size=Math.min(casework?1.02:1.248,(pitch-.056)/.96,(deep-.053)/.60)
      stock23(f,id,k+row+j*2,u,top+raise,v,size,rows===2&&j===0&&!casework?Math.PI:0)
    }
  }
  if(casework){
    const posts=kind==='ice'?'m#96adb6':'m#a47744',height=rows===1?.668:.817
    for(const side of [-1,1])for(const q of [-1,1]){
      f.soft(side*(w*.5-.042),top+height*.5,q*(d*.5-.039),.048,height,.046,posts)
      f.box(side*(w*.5-.042),top+height-.02,q*(d*.5-.039),.068,.07,.067,'m#cba164')
    }
    for(const q of [-1,1]){
      f.soft(0,top+height,q*(d*.5-.039),w,.062,.052,posts)
      f.box(0,top+height-.039,q*(d*.5-.043),w-.15,.017,.019,kind==='ice'?'+daf5ff':'+ffe0a6')
      f.soft(q*(w*.5-.042),top+height,0,.058,.052,d,posts)
    }
  }else if(['paper','train','pearls','brew','wrap'].includes(kind)){
    f.soft(0,top+.03,-d*.49,w-.13,.06,.04,'m#b27c48')
    for(const q of [-1,1])f.soft(q*(w*.5-.06),top+.039,0,.047,.078,d-.047,wood)
  }
}

// 低机位能看见天花。散射光场从屋顶采样，另行保留吊灯和窗洞投射的阴影。
function shopCeiling23(g,{id,wood,front}){
  const green=id===23,white=[12,24,27].includes(id),deep=[7,11,18,21,26].includes(id)
  const beam=green||white?front:wood
  g.box(6,3.563,3.7,12.16,.134,7.56,green?'g#b2d6d4':white?'#e7e1d6':deep?'w#915f47':'#f1d3a7')
  for(let j=0;j<7;j++){
    const x=.6+j*1.8
    g.soft(x,3.457,3.7,.117,.112,7.41,beam)
    if(!white)for(let z of [.313,7.08])g.soft(x,3.394,z,.14,.117,.604,beam)
  }
  for(let k=0;k<(green?6:3);k++){
    const z=green?.7+k*1.2:1.3+k*2.4
    g.box(6,3.474,z,12,.059,.072,beam)
  }
  if(green){
    for(let x of [1.5,5.1,8.7,10.5])for(let k=0;k<5;k++){
      g.soft(x,3.487,1.3+k*1.2,1.628,.02,1.066,'g#dfedcc')
    }
  }
}

function shopLamps23(add,path,kit,desk,stands){
  const {id,cx,accent,wood}=kit
  const flavor=[6,8,18,20,22,28].includes(id)?'milkPendant':[7,9,10,14,15,21,25].includes(id)?'ribbonPendant':'fanPendant'
  let index=0
  const row=(x,z,y,n,key)=>{
    for(let i=0;i<n;i++){
      const u=x+(i-(n-1)*.5)*1.91
      add(path+'Pendants/Lamp'+index++,g=>{
        // 首件为正对灯芯的接线座，打包时记录其坐标供相机单独让灯。
        g.soft(u,3.421,z,.294,.153,.201,wood)
        for(let q of [-1,1])tin09(g,u+q*.116,3.342,z,.026,.016,'m#b38458')
        placeAsset(g,key,u,y,z,{h:3.348-y,accent,light:id===12||id===27?'+ffefcf':'+ffda9c'})
      })
    }
  }
  row(cx,1.876,2.412,2,flavor)
  if(id===27){
    row(4.82,4.83,2.66,2,'milkPendant')
    row(8.92,2.29,2.704,2,'milkPendant')
    return
  }
  for(const stand of stands){
    const [x,z,w]=stand
    row(x,z,2.434,w>2.764?2:1,flavor)
  }
  if(desk)row(desk,4.62,2.39,2,id===24?'milkPendant':flavor)
  // 室内小挑牌只悬在柜台上方，留出店员镜头。
  add(path+'Seal',g=>placeAsset(g,'shopSeal',cx+(cx<6?1.62:-1.62),2.28,.69,{id,accent,inside:true,scale:.76}))
}


// 背柜只摆一次货，楼板和模型同时供素材库与实景使用。中间留空让店员转身。
function backStock23(g,kind){
  const id=ROOM10_DEF.find(row=>row[1]===kind)?.[0]
  if(!id||id===19)return
  const low=.92,upper=1.76
  const at=(key,x,y,scale=1,opt={})=>placeAsset(g,key,x,y,.393,{scale,...opt})
  const rows=[7.99,8.672,10.486,11.178]
  const teas=['p#335e55','p#a63739','p#325a74','p#885240','p#376d49']
  if(id===10){
    for(const [i,x] of rows.entries()){
      if(i===1||i===3)at('sourBasket',x,low,.966,{dark:i===1})
      else at('milkLoaf',x,low,1.103,{dark:i===2,cut:true})
    }
    for(let j=0;j<6;j++)at(j%3===1?'sourBasket':'milkLoaf',8.02+j*.613,upper,j%3===1?.867:1.012,{cut:j===2,dark:j>2})
    return
  }
  if(id===7||id===21||id===11){
    for(const [i,x] of rows.entries()){
      if(id===11&&i%2===1)stock23(g,id,i,x,low,.396,.536)
      else if(id===21&&i%2===0)stock23(g,id,i,x,low,.395,.535)
      else for(let j=0;j<2;j++){
        const color=teas[(i*2+j)%5]
        at(id===11?'coffeeFold':'leafTin',x+(j-.5)*.285,low,1.026,{color,height:j?.316:.372,yaw:.126*(j-.5)})
      }
    }
    for(let i=0;i<4;i++){
      const x=7.97+i*1.057
      if(id===21&&i%2===1)at('nurseryPot',x,upper,.618,{color:'g#fff1c6'})
      else for(let j=-1;j<=1;j++)at(id===11?'coffeeFold':'leafTin',x+j*.223,upper,.815,
        {height:j?.269:.332,color:teas[(i*3+1+j)%5],lid:id===21?'w#5f3a27':'m#cf9757'})
    }
    return
  }
  if(id===6||id===23){
    for(const [i,x] of rows.entries()){
      if(i===1&&id===6)stock23(g,id,2,x,low,.397,.519)
      else at('nurseryPot',x,low,.777,{color:['g#247059','g#cc6f53','g#ecd9ac','g#56879b'][i],bloom:id===6||i===2,yaw:1.27*i})
    }
    for(let j=0;j<7;j++)at('nurseryPot',7.926+j*.547,upper,.513+.077*(j%3),{bloom:id===6&&j%2===1,color:j%2?'g#c57d59':'g#eee4c1',yaw:j*.945})
    return
  }
  // 背架以成组小件为主。鲜蔬与奶茶下层分别留给货篮和出杯机。
  if(![16,17,28].includes(id)){
    for(const [i,x] of rows.entries()){
      if(id===8&&i%2===0)at('wagashiSteamer',x,low,.473,{layers:i?1:2})
      else if(id===18&&i===1)at('bambooLid',x,low,.476)
      else stock23(g,id,i+1,x,low,.394,.538)
    }
  }
  if(id===25){
    for(let j=0;j<5;j++)mascot07(g,8.2+j*.68,upper+.006,.392,.3,palette07[j])
    return
  }
  if(id===22)return // 纸鹤留在上层，下层为各色信笺和纸卷。
  for(let j=0;j<5;j++){
    const x=8.034+j*.773
    if(id===28&&j%2===0)at('leafTin',x,upper,.79,{color:j===0?'p#992e34':'p#22736c',height:.312})
    else if(id===8&&j===2)at('bambooLid',x,upper,.425)
    else stock23(g,id,j+id,x,upper,.387,.477)
  }
}

// 店窗分为细木格、咖啡店织帘、花房挂藤、磨砂横百叶及小铺暖帘。
function shopGlazing23(g,kit,sign){
  const {id,wood,accent,front}=kit
  const f=frame(g,sign*1.788,0)
  window10(f,0,1.98,.164,2.736,wood,false,true)
  if([7,14,21,8].includes(id)){
    const copper=id===7?'m#c19755':wood
    for(let k=-4;k<=4;k++){
      const x=k*.297
      f.soft(x,2.018,.378,.027,1.369,.027,copper)
      if(id===21||id===8)for(let j of [-1,1])limb10(f,x,2.085,.392,x+.1485*j,2.269,.392,.017,copper)
    }
    for(let k of [1.554,2.087,2.474])f.soft(0,k,.381,2.634,.028,.032,copper)
    if(id===21||id===7)placeAsset(f,'nurseryPot',sign*.844,1.215,.399,{bloom:id===21,scale:.551})
  }else if([6,23].includes(id)){
    const rail=id===23?'m#427977':'w#65422b'
    f.soft(0,2.874,.418,2.838,.051,.054,rail)
    for(let j=-2;j<=2;j++){
      const x=j*.527,top=2.886,low=top-.242-.124*(Math.abs(j+sign)%3)
      for(let q of [-1,1])limb10(f,x,top,.419,x+.105*q,low-.064,.421,.01,'k#bd945d')
      placeAsset(f,'nurseryPot',x,low-.119,.436,{scale:.597,bloom:id===6||j===0,yaw:j*.59,color:id===6?'g#e9a79a':'g#a86a44'})
      for(let i=0;i<4+((j+4)%3);i++){
        const px=x+.058*Math.sin(i*1.781+j),h=low-.102-i*.096
        limb10(f,px,h,.451,x+.058*Math.sin((i+1)*1.781+j),h-.096,.451,.009,'u#487b43')
        f.ball(px+(i%2?.024:-.024),h-.04,.469,.087,.062,.027,i%2?'u#5a9b4a':'u#448047')
      }
    }
  }else if([12,13,24,26,27].includes(id)){
    const rail=id===26?'m#5e4e45':'m#c4d6d7'
    for(let j=0;j<(id===26?8:4);j++)f.soft(0,2.678-j*.116,.406,2.645,.122,.045,rail,0,-.388)
    for(let q of [-1,1])f.box(q*.964,2.462-(id===26?.189:0),.451,.021,id===26?1.024:.586,.018,front)
    if(id===24)for(let j=0;j<3;j++)f.box(0,1.733-j*.098,.381,2.632,.077,.019,['p#16735c','#faf2db','p#e69632'][j])
  }else if([10,11,28,17].includes(id)){
    f.soft(0,2.891,.429,2.894,.051,.054,'m#c39751')
    for(let j=-6;j<=6;j++){
      const w=.207,h=id===11?.362:.418+.061*Math.cos(j*1.12),x=j*w
      const cloth=j%2?'f'+accent:'f#fff0d4'
      f.soft(x,2.883-h*.5,.422,w+.005,h,.084,cloth)
      f.ball(x,2.883-h,.422,w+.001,.129,.078,cloth)
      f.soft(x,2.92-h,.471,w-.016,.015,.01,'f#e2b376')
    }
    if(id===11)for(let j=-2;j<=2;j++)f.soft(j*.534,1.976,.379,.019,1.418,.023,'m#4a3730')
  }else{
    for(let j=-2;j<=2;j++){
      const x=.505*j
      f.box(x,2.69,.437,.49,.51,.065,'f'+accent)
      f.box(x,2.507,.478,.459,.027,.031,gold09)
      if(j%2===0)f.ball(x,2.692,.487,.116,.116,.038,ivory07)
      else for(let s of [-1,1])f.soft(x+s*.067,2.69,.487,.033,.2,.033,'f#fce6b7')
    }
  }
}
