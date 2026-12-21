// 各层共用的器物、花叶和枝梢。米制，竖直轴为 Y，花冠局部朝上，叶片从原点向 +Z 展开。
function smallSurfaces(register,grid,lathe){
  const {cos,sin,PI,sqrt}=Math, T=2*PI
  lathe('flask',[[0,-.47],[.268,-.47],[.29,-.5],[.347,-.5],[.362,-.449],[.352,-.412],[.456,-.286],[.5,-.124],[.488,.031],[.429,.122],[.265,.221],[.204,.308],[.201,.432],[.244,.459],[.247,.49],[.227,.5],[.175,.496],[.159,.29],[.308,-.058],[.296,-.385],[0,-.4]],36)
  lathe('planter',[[0,-.498],[.309,-.498],[.335,-.45],[.421,.242],[.487,.255],[.489,.442],[.46,.485],[.406,.5],[.38,.443],[.357,.144],[.248,-.356],[0,-.356]],24)
  lathe('pawn',[[0,-.49],[.429,-.49],[.485,-.413],[.493,-.29],[.471,-.209],[.301,-.12],[.22,.126],[.238,.173],[.317,.232],[.324,.351],[.221,.464],[0,.5]],20)
  lathe('kettle',[[0,-.497],[.306,-.497],[.392,-.45],[.461,-.32],[.5,-.1],[.477,.114],[.412,.282],[.365,.368],[.374,.435],[.344,.462],[.312,.469],[.281,.424],[.1,.439],[0,.419]])
  lathe('spout',[[.49,-.5],[.334,-.19],[.251,.137],[.232,.416],[.287,.476],[.256,.5],[.191,.486],[.169,.351],[0,.239]],26)
  // 两排花瓣错位，外瓣反卷，内瓣合抱。叶脉沿中央折线延伸。
  for(const layer of [0,1])register(layer?'heart':'petals',()=>{
    const N=layer?5:7
    for(let i=0;i<N;i++)grid(6,5,(u,v)=>{
      const t=2*u-1,a=T*i/N+.28*layer+.115*v
      const w=(.07+Math.sqrt(.006+v*(1.25-v))*.27)*(1-.48*v*t*t)
      const lateral=w*t,radial=.014+v*(.472-.082*t*t)
      const h=.04+v*(.316+.043*cos(2*i))+.103*t*t*v+.084*sin(PI*v)-.092*Math.pow(v,5)+.027*sin(9*u+i)*v
      return [radial*sin(a)+lateral*cos(a),h,radial*cos(a)-lateral*sin(a)]
    })
  })
  register('leaf',()=>grid(4,8,(u,v)=>{
    const k=2*u-1,span=.004+.486*Math.pow(Math.max(0,sin(PI*v)),.83)
    return [k*span,(.226*Math.abs(k)-.052*k*k)*span+.152*sin(v*3.8),v]
  }))
  register('sprig',()=>{
    for(let j=-4;j<=4;j++)grid(2,3,(u,v)=>{
      const n=Math.abs(j),sg=Math.sign(j),a=sg*(.89-.084*n)
      const x=(2*u-1)*(.009+.103*sin(PI*v)),z=v*(.457-.034*n)
      return [x*cos(a)+z*sin(a),.156*v*v+.054*(n%2)+.083*Math.abs(2*u-1),.054+(j===0?.532:n*.127)+z*cos(a)-x*sin(a)]
    })
  })
  register('mound',()=>grid(24,9,(u,v)=>{
    const a=T*u,p=(v-.5)*3.125
    const r=.475*cos(p)*(1+.063*cos(5*a)+.041*sin(7*a+p))
    return [sin(a)*r,.44*sin(p)+r*(.123*sin(5*a+.3)+.086*sin(3*a)),cos(a)*r]
  }))
  // 雪松层片，沿着枝梢形成不齐的边线，积雪单独覆盖在上面。
  register('branch',()=>grid(68,8,(u,v)=>{
    const a=T*u,p=(v-.5)*3.127
    const r=.432*cos(p)*(1+.139*cos(12*a+1.36*sin(3*a))+.083*cos(7*a+.7)+.062*sin(4*a))
    return [r*sin(a),.356*sin(p)-r*.23+.065*sin(9*a+1.3*cos(4*a))*cos(p),r*cos(a)]
  }))
  register('star',()=>{
    for(let j=0;j<10;j++)for(const d of [-1,1])grid(1,1,(u,v)=>{
      const a=j*T/10,b=(j+1)*T/10,r=j%2?.218:.5,s=.718-r,t=.0003+v*.9997
      return [t*((1-u)*r*sin(a)+u*s*sin(b)),t*((1-u)*r*cos(a)+u*s*cos(b)),d*(.5-.468*t)]
    })
  })
  register('arch',()=>grid(30,8,(u,v)=>{
    const a=PI*u,r=.479+.033*cos(v*T)
    return [cos(a)*r,sin(a)*r,.5*sin(T*v)]
  }))
  register('bow',()=>grid(28,4,(u,v)=>{
    const a=T*u
    return [.03+.406*(1-cos(a)),.216*sin(a)+.205*u+(v-.5)*.033,(v-.5)*.323+.155*u]
  }))
}

function stem(g,x,y,z,X,Y,Z,r,col){
  const dx=X-x,dy=Y-y,dz=Z-z,len=Math.hypot(dx,dy,dz)
  if(len>.0001)g.box((x+X)/2,(y+Y)/2,(z+Z)/2,r,len,r,col,Math.atan2(dx,dz),Math.acos(dy/len))
}
function leafSpray(g,x,y,z,r,seed,count=9){
  const greens=['#174d3c','#35744e','#3e8257','#266552','#629453']
  for(let i=0;i<count;i++){
    const a=i*2.399+seed,L=r*(.84+.18*Math.cos(i*4.1+seed))
    g.detail('leaf',x,y,z,L*.49,L,L,'a'+greens[i%5],a,-.19-.88*(i%4)/4)
  }
}
function winterFlower(g,x,y,z,r,yaw,tilt,k){
  const col=['#c41f36','#fff2d3','#ec7181','#ed474b','#fff6ea'][k%5]
  const high=['#ef4352','#ffdab3','#ffb0ac','#ff877a','#ffcb86'][k%5]
  const d=g.detail
  d('petals',x,y,z,r,r,r,'e'+col,yaw,tilt)
  d('heart',x,y,z,r*.67,r*1.26,r*.67,'e'+high,yaw,tilt)
  const sn=Math.sin(tilt),cs=Math.cos(tilt),sx=Math.sin(yaw),cz=Math.cos(yaw)
  for(let j=0;j<6;j++){
    const a=j*1.257,dx=j===5?0:.085*r*Math.cos(a),dz=j===5?0:.085*r*Math.sin(a),h=r*(j===5?.375:.33)
    g.ball(x+dx*cz+sx*(dz*cs+h*sn),y+h*cs-dz*sn,z-dx*sx+cz*(dz*cs+h*sn),.083*r,.194*r,.083*r,j%2?'#ffbe32':'#ffdf69',yaw,tilt)
  }
}
function woodyPlant(g,x,y,z,r,seed=0){
  g.detail('planter',x,y+r*.5,z,r*1.26,r,r*1.26,'g#bc6245')
  g.detail('ring',x,y+r*.851,z,1.257*r,.054*r,1.257*r,'g#f9d89c')
  g.detail('tin',x,y+r*.851,z,.963*r,.063*r,.963*r,'#432d26')
  leafSpray(g,x,y+.891*r,z,r*1.319,seed,16)
  for(let j=0;j<3;j++){
    const X=x+r*.386*Math.sin(j*2.15),Z=z+r*.385*Math.cos(j*2.15),Y=y+r*(j===1?2.116:1.747)
    stem(g,x,y+.864*r,z,X,Y,Z,.037*r,pine)
    winterFlower(g,X,Y,Z,r*.649,j*2.15,1.019,(j+seed)%5)
  }
}
function winterBough(g,x,y,z,r,angle,white){
  const d=g.detail
  d('branch',x,y,z,r,r*.372,r*.862,'#164739',angle)
  d('branch',x,y+.047*r,z,.954*r,r*.343,r*.85,'#276453',angle)
  if(white)d('mound',x-.026*r,y+.139*r,z,.831*r,.192*r,.714*r,snow,angle)
  for(let j=0;j<10;j++){
    const a=angle+j*.628
    d('sprig',x+r*.252*Math.sin(a),y-r*.04,z+r*.23*Math.cos(a),r*.249,r*.265,r*.304,j%2?'a#337451':'a#27553d',a,.23)
  }
}
function gardenCluster(g,x,y,z,r,seed,dir=0){
  const d=g.detail
  d('mound',x,y,z,r*.86,r*.376,r*.836,'#204b39',seed)
  leafSpray(g,x,y+.095*r,z,.57*r,seed,12)
  const a=dir+.32*Math.sin(seed*1.58)
  const X=x+.251*r*Math.sin(a),Z=z+.251*r*Math.cos(a)
  winterFlower(g,X,y+.287*r,Z,r*.456,a,.729,seed)
  d('mound',x-.147*r*Math.sin(a),y+.262*r,z-.147*r*Math.cos(a),r*.48,r*.135,r*.454,snow,a)
}
function frontBed(g,x,z){
  for(let i=0;i<18;i++){
    const a=i*tau/18,dx=1.693*Math.sin(a),dz=1.986*Math.cos(a)
    gardenCluster(g,x+dx,.339+.054*Math.cos(i*2),z+dz,.834+.141*Math.sin(i*4),i,a)
  }
  for(let j=0;j<12;j++){
    const a=j*2.39,r=.31+.241*(j%5),X=x+r*Math.sin(a),Z=z+.381+r*.631*Math.cos(a)
    g.detail('mound',X,.221,Z,.853,.188,.616,j%2?snow:'#617369',a)
    if(j%3===0)gardenCluster(g,X,.377,Z,.654,j+3,a)
    else for(let i=-3;i<=3;i++)g.detail('leaf',X,.245,Z,.077,.421,.342+.174*Math.sin(i*2.16),i%2?'#42754b':'#839153',a+i*.951,-.76-.171*Math.cos(i))
  }
}
function floweringBox(g,x,y,z,count,spacing,dir){
  const len=count*spacing+.19
  g.soft(x,y+.15,z,len,.29,.613,'w#925433')
  g.soft(x,y+.292,z,len-.086,.04,.52,'#513124')
  for(const s of [-1,1]){
    g.soft(x,y+.302,z+s*.293,len+.067,.074,.083,'w#bc7d4b')
    for(const d of [-1,1]){
      g.box(x+(len*.5-.134)*d,y+.156,z+.314*s,.064,.309,.022,'m#7c5a40')
      g.ball(x+(len*.5-.134)*d,y+.218,z+.33*s,.032,.032,.024,'m#cf9b5a')
    }
  }
  for(let j=0;j<count;j++){
    const X=x+(j-(count-1)*.5)*spacing,H=y+.392+.061*Math.sin(j*1.34)
    g.detail('mound',X,H-.062,z,.429,.159,.416,'#273e32',j)
    for(let i=-2;i<=2;i++)g.detail('leaf',X,H+.014,z,.133,.262,.325,'a#276344',dir+.362*i,.39)
    leafSpray(g,X,H,z,.343,j*.79,10)
    const a=dir+.498*Math.sin(j*3.74)
    stem(g,X,H,z,X+.036,H+.177,z+.055*Math.cos(a),.014,pine)
    winterFlower(g,X+.036,H+.177,z+.055*Math.cos(a),.324,a,.88,j)
    if(j%2===0)g.detail('mound',X-.088,H+.082,z+.165*Math.cos(a),.196,.071,.149,snow,a)
  }
}
// 杯碟、釜和壶用同一套釉色与黄铜饰边。
function teaCup(g,x,y,z,r,col,a=0){
  const d=g.detail
  d('cup',x,y+r*.5,z,r*.974,r,r*.974,'g'+col)
  d('ring',x,y+.957*r,z,r,.056*r,r,'m#e5ae59')
  d('handle',x+.431*r*Math.cos(a),y+.571*r,z-.431*r*Math.sin(a),.619*r,.53*r,.102*r,'g'+col,a)
  d('tin',x,y+.866*r,z,.854*r,.035*r,.854*r,'g#57342a')
}
function teaKettle(g,x,y,z,r){
  const d=g.detail
  d('kettle',x,y+r*.379,z,r,r*.762,r,'g#14716a')
  d('ring',x,y+.709*r,z,.745*r,.049*r,.745*r,'m#edb962')
  d('tin',x,y+.756*r,z,.656*r,.055*r,.656*r,'g#246758')
  d('tin',x,y+.843*r,z,.157*r,.144*r,.157*r,'w#532e27')
  d('arch',x,y+.59*r,z,.771*r,1.13*r,.072*r,'m#cd9141',0,0)
  // 壶梁沿 X 轴跨过盖子。
  d('ring',x,y+.111*r,z,.856*r,.024*r,.856*r,'m#edb962')
  d('spout',x-.483*r,y+.515*r,z,.311*r,.533*r,.311*r,'g#1e6d60',-1.57,.826)
}
function dressBurners(g){
  const {b,s,o}=kit(g)
  const d=g.detail
  s(16.716,1.602,.756,1.524,.053,.809,'m#32414a')
  for(const x of [16.34,17.09]){
    d('tin',x,1.646,.758,.497,.049,.497,'m#696362')
    d('ring',x,1.671,.758,.392,.026,.392,'m#bd8847')
    d('tin',x,1.683,.758,.288,.039,.288,'m#353e49')
    for(let i=0;i<6;i++){
      const a=i*1.047
      b(x+.209*Math.sin(a),1.703,.758+.209*Math.cos(a),.029,.059,.139,'m#4a4642',a)
    }
    d('tin',x,1.615,1.213,.104,.066,.104,'m#d39857')
    b(x,1.65,1.232,.014,.008,.045,timber)
  }
  teaKettle(g,16.34,1.733,.758,.466)
  s(16.43,2.336,.293,1.64,.027,.033,'m#d7ac66')
  for(let i=0;i<4;i++){
    const x=15.842+i*.391
    d('ring',x,2.314,.31,.072,.013,.078,'m#daa558',0,1.57)
    s(x,2.217,.319,.045,.159,.038,'w#7e4226')
    b(x,2.067,.319,.018,.166,.019,'m#c69f73')
    if(i===0||i===3){
      d('bowl',x,1.921,.316,.144,.058,.193,'m#b4bdc4',0,1.428)
      if(i===3)for(let k=-1;k<=1;k++)for(let j=-1;j<=1;j++)o(x+k*.035,1.921+j*.041,.354,.013,.014,.016,slate)
    }else{
      s(x,1.937,.317,.134,.156,.019,i===1?'w#cb854f':'m#a8afb9')
      if(i===2)for(let j=-1;j<=1;j++)s(x+j*.033,1.932,.33,.011,.092,.006,'#505769')
    }
  }
  // 黄铜弯管的出口和洗碗时的水柱同轴。
  d('tin',14.53,1.852,.409,.071,.574,.071,'m#c7975b')
  d('tin',14.53,1.612,.409,.153,.074,.153,'m#deb273')
  for(let i=0;i<13;i++){
    const a=i*Math.PI/24
    o(14.53,2.123+.152*Math.sin(a),.561-.152*Math.cos(a),.074,.074,.074,'m#deb273')
  }
  d('tin',14.53,2.274,.697,.071,.293,.071,'m#deb273',0,1.571)
  d('tin',14.53,2.198,.889,.09,.174,.09,'m#b48646')
  o(14.53,2.262,.858,.099,.097,.127,'m#deb273')
  for(const dir of [-1,1]){
    d('tin',14.53+dir*.209,1.679,.41,.057,.14,.057,'m#c39b63')
    s(14.53+dir*.209,1.751,.41,.138,.027,.036,dir===1?'g#3d7487':'g#b83e36')
  }
}
function flowerVase(g,x,y,z){
  const d=g.detail
  d('flask',x,y+.246,z,.375,.492,.375,'g#66a8a1')
  for(const [dy,r] of [[.021,.264],[.447,.166],[.488,.192]])d('ring',x,y+dy,z,r,.014,r,'m#d8af6c')
  for(let j=0;j<6;j++){
    const a=tau*j/6+.32,X=x+.195*Math.sin(a),Z=z+.193*Math.cos(a),Y=y+.679+.094*Math.cos(j*2)
    stem(g,x,y+.395,z,X,Y,Z,.011,'#346141')
    g.detail('leaf',(x+X)/2,y+.584,(z+Z)/2,.095,.23,.24,'a#36794a',a+.33,-.26)
    winterFlower(g,X,Y,Z,.211,a,.921,j)
  }
  stem(g,x,y+.441,z,x,y+.827,z,.011,pine)
  winterFlower(g,x,y+.827,z,.235,1.471,.718,0)
}
function pictureBook(g,x,y,z,w,h,d,col,angle,k){
  const {box:b,soft:s}=g
  const X=(a,t)=>x+a*Math.cos(angle)+t*Math.sin(angle),Z=(a,t)=>z-a*Math.sin(angle)+t*Math.cos(angle)
  b(x,y,z,w*.95,h*.74,d*.934,milk,angle)
  for(const v of [-1,1])s(x,y+h*.428*v,z,w,h*.147,d,'f'+col,angle)
  s(X(-w*.473,0),y,Z(-w*.473,0),.066*w,h,d,'f'+col,angle)
  for(const v of [-1,1]){
    b(X(-w*.489,d*.336*v),y,Z(-w*.489,d*.336*v),.048*w,h*.96,.013,'m#d9aa65',angle)
    b(X(0,d*.427*v),y+h*.514,Z(0,d*.427*v),.877*w,.005,.009,gold,angle)
    b(X(w*.441*v,0),y+h*.514,Z(w*.441*v,0),.009,.005,.856*d,gold,angle)
  }
  for(let j=0;j<6;j++){
    const a=j*1.047+k*.29
    g.ball(X(.102*w*Math.sin(a),.102*w*Math.cos(a)),y+h*.534,Z(.102*w*Math.sin(a),.102*w*Math.cos(a)),w*.06,.011,w*.136,'m#e4c27b',a+angle)
  }
  g.box(X(w*.218,.519*d),y,Z(w*.218,.519*d),.071*w,.013,.132*d,cherry,angle)
}
function gramophone(g){
  const d=g.detail,{s,o,b}=kit(g)
  s(11.714,5.676,1.504,1.062,.215,.651,'w#7e402a')
  s(11.714,5.788,1.504,1.005,.027,.614,'m#453b39')
  d('tin',11.625,5.819,1.501,.557,.045,.557,'m#232332')
  for(let i=0;i<5;i++)d('ring',11.625,5.842,1.501,.243+.061*i,.004,.243+.061*i,'#464352')
  d('tin',11.625,5.847,1.501,.19,.012,.19,'g#bd4b39')
  d('tin',11.625,5.868,1.501,.027,.042,.027,'m#ebc56d')
  d('tin',12.078,5.844,1.348,.098,.127,.098,'m#be8949')
  stem(g,12.078,5.908,1.348,11.783,5.89,1.604,.029,'m#eab867')
  s(11.783,5.875,1.604,.08,.043,.052,slate,.227)
  for(const x of [11.36,12.044]){
    d('tin',x,5.679,1.845,.086,.047,.086,'m#ce8d4c',0,1.571)
    b(x,5.694,1.875,.006,.039,.005,slate)
  }
  for(let i=-4;i<=4;i++)s(11.716+i*.044,5.679,1.833,.016,.091,.012,timber)
}
function spruceTree(g,x,z){
  const d=g.detail,{o,c}=kit(g)
  d('planter',x,.714,z,.843,.562,.843,'g#783430')
  for(let i=0;i<7;i++){
    const r=1.19-i*.162,y=.921+.376*i
    c(x,y+.256,z,r*.899,i===6?.762:1.071,i%2?'#0d3a32':'#174134')
    winterBough(g,x,y+.079,z,r*2.031,i*.713,false)
    for(let j=0;j<24;j++){
      const a=j*tau/24+.427*i,R=r*(.943+.064*Math.cos(4*a+i))
      const u=Math.sin(a),v=Math.cos(a)
      const X=x+R*u,Z=z+R*v,Y=y+.075+.095*Math.cos(3*a+i)
      o(X+.064*u,Y+.04,Z+.064*v,.048,.051,.048,j%4?'+ffda79':'+ffeaba')
      d('sprig',X-.286*r*u,Y+.111,Z-.286*r*v,r*.411,.487,r*.465,j%2?'a#217350':'a#205535',a,.468)
      if(j%4===1){
        const H=Y-.12,D=.112+r*.052
        stem(g,X,Y+.096,Z,X,H,Z,.012,'m#daa64f')
        o(X,H,Z,D,D*1.05,D,'g'+[cherry,gold,milk,'#ad3028'][(j+i+Math.floor(j/4))%4])
        d('tin',X,H+D*.514,Z,D*.341,.033,D*.342,'m#d09c46')
      }else if(j%6===2){
        d('star',X,Y,Z,.14,.14,.057,'m#ffce71',a)
      }else if(!(j%2)){
        o(X,Y,Z,.059,.068,.059,'+fff4ac')
      }
    }
  }
  d('star',x,3.728,z,.67,.67,.282,'m#ffcf47')
  d('star',x,3.728,z+.055,.436,.436,.206,'+ffe286')
}
function tiedBow(g,x,y,z,r){
  for(const k of [-1,1]){
    g.detail('bow',x,y,z,r,r,r,'f#ebac46',k===1?0:Math.PI,.173)
    g.soft(x+.413*r*k,y+.016,z+r*.371,.248*r,.031*r,1.076*r,'f#ffbc55',k*.872)
  }
  g.soft(x,y+r*.124,z,r*.328,r*.314,r*.442,'r#db973d')
}
function frontWreath(g){
  for(let i=0;i<27;i++){
    const a=i*tau/27,x=14+.361*Math.sin(a),y=2.253+.367*Math.cos(a)
    g.ball(x,y,14.213,.168,.17,.147,'#184230')
    for(const k of [-1,1])g.detail('sprig',x,y,14.266,.199,.22,.306,k>0?'a#156149':'a#458458',1.57,a+.307*k)
    if(i%4===0){
      g.ball(x,y,14.362,.083,.081,.081,'g#cd2634')
      g.ball(x+.048,y+.044,14.365,.045,.047,.047,'g#efac41')
    }
  }
  g.detail('star',14,2.27,14.294,.265,.265,.08,'m#f8ba48')
  stem(g,14,2.384,14.282,14,2.617,14.282,.015,'m#c9954a')
  for(const k of [1,-1])g.detail('bow',14,1.928,14.37,.29,.291,.334,'r#c41e39',k>0?0:Math.PI,.32)
  g.ball(14,1.949,14.387,.125,.142,.125,'m#deb061')
}
