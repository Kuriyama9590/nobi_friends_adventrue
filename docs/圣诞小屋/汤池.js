// 两片水面共用动态网格。高度在顶点阶段计算，池底来自本帧不透明几何。
const baths=[
  {x:18,y:4.762,z:2.44,w:2.914,d:1.706,feed:[-.97,-.495]},
  {x:17.45,y:.506,z:-5.07,w:5.65,d:4.16,feed:[1.77,-.96]}
]
function waterPass(gl){
  const p=gl.createProgram()
  const shared=`#version 300 es
    precision highp float;
    uniform vec3 eye,center;
    uniform mat3 view;
    uniform vec2 zoom,span,feed;
    uniform float t,spa,stream,steam;
    uniform vec3 hit;
    uniform vec3 sit[5];
    float ripple(vec2 q){
      float r=length(q-hit.xy),a=t-hit.z;
      float drop=length(q-feed);
      float rings=stream*.012*sin(drop*36.-9.*t)*exp(-drop*2.1);
      float front=r-1.24*a;
      float pulse=.061*cos(front*21.)*exp(-front*front*10.-a*1.72);
      return .011*sin(6.*q.x+q.y*4.+1.62*t)+.006*sin(q.x*4.-q.y*10.-2.42*t)
          +.004*sin(-q.x*17.+q.y*6.+t*2.1)+rings+pulse;
    }
  `
  function add(type,s){
    const shader=gl.createShader(type)
    gl.shaderSource(shader,shared+s);gl.compileShader(shader)
    if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(shader))
    gl.attachShader(p,shader)
  }
  add(gl.VERTEX_SHADER,`
    out vec3 world;
    out vec2 q;
    void main(){
      // 128×80，每格两三角。第二遍使用朝向镜头的薄雾平面。
      int k=gl_VertexID%6,cell=gl_VertexID/6;
      vec2 v=vec2(k==1||k==2||k==4?1.:0.,k==2||k==4||k==5?1.:0.);
      if(steam<.5){
        q=((vec2(cell%128,cell/128)+v)/vec2(128.,80.)-.5)*span;
        world=center+vec3(q.x,ripple(q),q.y);
      }else{
        q=v;
        world=center+view[0]*((v.x-.5)*span.x)+view[1]*(v.y*(.89+spa*.57)) + vec3(0.,.076,0.);
      }
      vec3 pt=(world-eye)*view;
      gl_Position=vec4(pt.xy*zoom,-pt.z*1.0002-.060006,-pt.z);
    }`)
  add(gl.FRAGMENT_SHADER,`
    in vec3 world;
    in vec2 q;
    uniform sampler2D bottom,reflection;
    uniform float hasMirror;
    out vec4 frag;
    float shine(vec3 ray,vec3 dir,float power){return pow(max(dot(ray,normalize(dir)),0.),power);}
    void main(){
      if(steam>.5){
        float x=q.x+.023*sin(q.y*7.-t*1.12)+.018*sin(q.y*15.-t*.86+q.x*8.);
        float puff=.5+.5*sin(26.*x+t*.61+1.85*sin(7.*x+t*.42));
        float haze=.103+.245*pow(puff,3.)+.069*sin(52.*x+t+q.y*4.);
        float a=smoothstep(.0,.16,q.y)*(1.-smoothstep(.2,1.,q.y))*(1.-smoothstep(.32,.48,abs(q.x-.5)));
        frag=vec4(.92,.977,1.,haze*a);return;
      }
      vec2 uv=q/(span*.5);
      float rim=spa>.5?length(uv):length(pow(abs(uv),vec2(5.)));
      if(rim>1.)discard;
      float h=ripple(q);
      vec3 n=normalize(vec3(h-ripple(q+vec2(.009,0.)),.009,h-ripple(q+vec2(0.,.009))));
      vec3 v=normalize(eye-world),ray=reflect(-v,n);
      float face=clamp(dot(n,v),0.,1.);
      vec2 screen=gl_FragCoord.xy/vec2(textureSize(bottom,0));
      vec3 bed=texture(bottom,screen+(n*view).xy*.027*(1.-smoothstep(.8,1.,rim))).rgb;
      float s=sin(16.*q.x+6.*q.y+1.9*t+2.*sin(q.y*9.-t));
      float b=sin(19.*q.y-9.*q.x-1.4*t+1.2*sin(q.x*16.+t));
      float light=pow(max(0.,1.-abs(s+b)*.65),6.);
      vec3 deep=mix(vec3(.024,.46,.534),vec3(.009,.43,.411),spa);
      vec3 col=mix(deep,bed,.28+rim*.11)+vec3(.07,.19,.18)*light;
      col+=vec3(.055,.14,.17)*smoothstep(.33,1.,rim);
      float fresnel=.085+.88*pow(1.-face,2.5);
      vec3 sky=mix(vec3(.24,.54,.73),vec3(.94,.967,.98),clamp(ray.y,0.,1.));
      col=mix(col,sky,fresnel);
      vec2 grid=ray.xz/max(ray.y+.55,.2);
      float window=(1.-smoothstep(.265,.29,abs(grid.x+.085)))*(1.-smoothstep(.164,.18,abs(grid.y+.37)));
      float pane=step(.13,fract(grid.x*8.))*step(.11,fract(grid.y*11.));
      if(hasMirror>.5){
        vec2 bend=(n*view).xy*vec2(.043,.056)*(1.-smoothstep(.79,1.,rim));
        vec3 reflected=texture(reflection,screen+bend).rgb;
        col=mix(col,reflected*vec3(.88,.97,.99)+vec3(.018,.076,.081),.36+.29*fresnel);
      }else col+=vec3(.44,.327,.152)*window*pane*(.9-.6*spa);
      col+=vec3(.93,.93,.84)*shine(ray,vec3(.24,.85,-.46),115.);
      col+=vec3(.9,.62,.24)*shine(ray,vec3(-.58,.56,-.61),39.);
      float r=length(q-feed);
      col+=vec3(.5,.41,.32)*stream*exp(-5.*r)*(.6+.4*sin(47.*r-10.*t));
      col+=vec3(.14,.238,.21)*smoothstep(.935,1.,rim);
      for(int i=0;i<5;i++){
        if(sit[i].z<=0.)break;
        float edge=length(sit[i].xy-q)-sit[i].z;
        col*=1.-.22*exp(-abs(edge)*12.);
        col+=vec3(.12,.22,.21)*exp(-abs(edge)*9.)*(.53+.47*cos(41.*edge-t*4.1));
      }
      frag=vec4(col,0.);
    }`)
  gl.linkProgram(p)
  if(!gl.getProgramParameter(p,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(p))
  const u=name=>gl.getUniformLocation(p,name)
  const vao=gl.createVertexArray(),tex=gl.createTexture()
  let w=0,h=0
  const hits=[[0,0,-30],[0,0,-30]]
  function draw(eye,axes,f,t,indices,on,mist,cast,mirror,pool){
    if(!indices.length)return
    gl.bindVertexArray(vao);gl.useProgram(p)
    gl.activeTexture(gl.TEXTURE2);gl.bindTexture(gl.TEXTURE_2D,tex)
    if(w!==gl.drawingBufferWidth||h!==gl.drawingBufferHeight){
      w=gl.drawingBufferWidth;h=gl.drawingBufferHeight
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,w,h,0,gl.RGBA,gl.UNSIGNED_BYTE,null)
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR)
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE)
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE)
    }
    gl.copyTexSubImage2D(gl.TEXTURE_2D,0,0,0,0,0,w,h)
    gl.uniform1i(u('bottom'),2)
    gl.activeTexture(gl.TEXTURE5);gl.bindTexture(gl.TEXTURE_2D,mirror||tex)
    gl.uniform1i(u('reflection'),5)
    gl.uniform3fv(u('eye'),eye);gl.uniformMatrix3fv(u('view'),false,axes.flat())
    gl.uniform2f(u('zoom'),f*h/w,f);gl.uniform1f(u('t'),t)
    for(const i of indices){
      const bath=baths[i]
      gl.uniform3f(u('center'),bath.x,bath.y,bath.z)
      gl.uniform2f(u('span'),bath.w,bath.d)
      gl.uniform2fv(u('feed'),bath.feed)
      gl.uniform1f(u('hasMirror'),mirror&&pool===i?1:0)
      gl.uniform1f(u('spa'),i);gl.uniform1f(u('stream'),+on[i])
      gl.uniform3fv(u('hit'),hits[i])
      const rings=new Float32Array(15)
      let k=0
      for(const a of cast)if(a.bathing&&Math.abs(a.z-bath.z)<2)
        rings.set([a.x-bath.x,a.z-bath.z,a.id===4?.127:a.id===3?.175:.234],k++*3)
      gl.uniform3fv(u('sit[0]'),rings)
      gl.uniform1f(u('steam'),0)
      gl.drawArrays(gl.TRIANGLES,0,128*80*6)
      if(mist){
        gl.enable(gl.BLEND)
        gl.blendFuncSeparate(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA,gl.ZERO,gl.ONE)
        gl.depthMask(false)
        gl.uniform1f(u('steam'),1)
        gl.drawArrays(gl.TRIANGLES,0,6)
        gl.depthMask(true);gl.disable(gl.BLEND)
      }
    }
    gl.bindVertexArray(null)
  }
  return {draw,hits}
}

// 木桶、洗浴用具和室内浴池。浴池做四面池壁和下沉的马赛克池底。
function pail(g,x,y,z,r){
  const {s,o}=kit(g,y)
  for(let i=0;i<16;i++){
    const a=i*tau/16
    s(x+Math.sin(a)*r,r*.71,z+Math.cos(a)*r,r*.408,1.4*r,r*.18,i%2?'w#cc8645':'w#db9a58',a)
    for(const h of [.28,1.15])s(x+Math.sin(a)*r*1.085,h*r,z+Math.cos(a)*r*1.085,r*.45,r*.113,r*.063,timber,a)
  }
  o(x,.169*r,z,r*2,.25*r,r*2,cedar)
  g.detail('tin',x,y+.844*r,z,r*1.838,.018,r*1.838,'g#628f8c')
  for(const dir of [-1,1])o(x+dir*r,.955*r,z,.082,.082,.083,'m#bc8b46')
  g.detail('arch',x,y+.961*r,z,2.141*r,2.274*r,.036,'m#b48956',0,-.412)
}
function washroom(g){
  const {b,s,o}=kit(g,4.05)
  for(let i=0;i<10;i++)for(let j=0;j<14;j++)
    b(16.2+i*.4,.018,1.196+j*.393,.391,.034,.383,['g#648582','g#718f86','g#809991'][(i+2*j+j%3)%3])
  const wood='w#ca8749',edge='w#edb971'
  b(18,.118,2.44,3.24,.18,2.14,'g#265962')
  for(let i=0;i<11;i++)for(let j=0;j<6;j++)
    b(16.675+.265*i,.219,1.74+j*.28,.256,.03,.27,['#379191','#64a596','#539aa5'][(i*j+j)%3])
  for(const side of [-1,1]){
    const z=2.44+side*.942,x=18+side*1.532
    b(18,.486,z,3.24,.856,.188,wood)
    b(x,.486,2.44,.16,.856,1.716,wood)
    s(18,.929,z,3.36,.121,.269,edge)
    s(x,.929,2.44,.247,.121,1.813,edge)
    for(let i=0;i<19;i++)
      s(16.47+i*.17,.474,z+side*.097,.161,.806,.041,i%2?'w#b67843':wood)
  }
  for(const y of [.215,.788])b(18,y,3.523,3.22,.039,.033,timber)
  // 出水口在池边内侧，落点与着色器中的波心同轴。
  s(17.03,.884,1.257,.116,1.04,.119,slate)
  s(17.03,1.372,1.59,.152,.119,.821,'#bd853f')
  s(17.03,1.307,1.946,.142,.151,.14,'#d5ab67')
  for(const x of [16.78,17.28])s(x,1.087,1.341,.124,.16,.134,x<17?cherry:pine)
  // 一侧搁板、洗发瓶和玻璃皂碟
  for(const x of [16.39,19.61]){
    s(x,1.323,2.18,.384,.096,1.469,cedar)
    for(let j=0;j<3;j++){
      const z=1.7+j*.414,h=.26+j*.08
      g.detail('jam',x,5.421+h*.5,z,.222,h,.227,'g'+[pine,'#edac65','#cb6856'][j])
      g.detail('tin',x,5.436+h,z,.087,.081,.089,'m#bd8946')
      s(x,1.45+h,z,.167,.04,.063,milk)
      s(x+(18-x)*.067,1.49,z,.032,.098,.137,milk)
    }
  }
  // 洗身区、花洒与毛巾架
  b(16.21,1.236,4.47,.053,1.982,.053,'m#ceb27a')
  s(16.393,2.206,4.47,.447,.054,.054,'m#d1ae73')
  s(16.596,2.15,4.47,.055,.147,.055,'m#d1ae73')
  g.detail('tin',16.596,6.143,4.47,.405,.076,.405,'m#ddc191')
  g.detail('tin',16.596,6.105,4.47,.35,.02,.35,'m#827368')
  for(let i=0;i<19;i++){
    const a=2.4*i,r=.034*Math.sqrt(i)
    o(16.596+r*Math.sin(a),2.043,4.47+r*Math.cos(a),.02,.014,.02,slate)
  }
  s(16.29,.756,4.47,.24,.149,.632,'w'+cedar)
  for(const z of [4.262,4.67]){
    g.detail('tin',16.452,4.819,z,.155,.136,.155,'m#d5ac73',1.57,1.57)
    g.detail('tin',16.522,4.819,z,.075,.022,.075,z<4.46?'g#bd2934':'g#34898b',1.57,1.57)
    s(16.493,.858,z,.043,.15,.04,'m#e7b86f')
  }
  for(const z of [4.01,4.84]){
    for(const k of [-1,1])s(17.053+k*.252,.229,z,.099,.429,.096,'w'+cedar)
    s(17.053,.302,z,.587,.084,.079,'w'+cedar)
  }
  for(let i=0;i<5;i++)s(17.053,.459,4.011+i*.205,.758,.135,.194,'w'+edge.slice(1))
  pail(g,17.85,4.09,4.56,.268)
  for(let j=0;j<9;j++)s(18.513,.066,3.876+j*.118,.924,.075,.106,wood)
  s(19.635,.477,5.287,.527,.901,1.923,timber)
  s(19.635,.949,5.287,.585,.124,1.96,edge)
  for(let j=0;j<3;j++)g.detail('cushion',19.555,5.123+j*.14,5.697,.622,.144,.75,'l'+(j===1?'#56aba7':milk))
  s(19.505,1.684,5.531,.049,.074,1.299,wood)
  for(const z of [5.21,5.83])s(19.44,1.468,z,.076,.568,.479,z>5.5?milk:pine)
  // 跨缸木托与蜡烛
  s(19.137,1.014,2.44,.382,.067,2.274,'w'+cedar)
  for(const z of [1.749,2.19]){
    g.detail('tin',19.137,5.183,z,.228,.193,.225,milk)
    g.detail('ring',19.137,5.27,z,.228,.015,.228,'m#daa454')
    o(19.137,1.268,z,.075,.123,.079,'+ffc868')
  }
  for(const z of [2.724,2.955])o(19.137,1.137,z,.338,.184,.201,z>2.8?milk:pine)
}
function winterBed(g,x,z,count,spacing){
  floweringBox(g,x,.057,z,count,spacing,z< -5?0:Math.PI)
}
function hotSpring(g){
  const {o,b,s}=kit(g,0),x=17.45,z=-5.07
  o(x,.149,z,5.973,.265,4.287,'#305858')
  for(let i=0;i<32;i++){
    const a=tau*i/32,dx=Math.cos(a),dz=Math.sin(a),w=.894+.09*Math.cos(i*7),h=.78+.139*Math.sin(i*3.71)
    const px=x+dx*2.884,pz=z+dz*2.103
    o(px,.314,pz,w,h,.839,i%3?'#6f6963':'#918574')
    if(i<8||i>17)g.detail('mound',px,.336+h*.43,pz,w*.868,.172,.634,snow,a)
    o(x+dx*2.67,.233,z+dz*1.935,.54,.352,.53,i%2?'#484f48':'#8d8877')
  }
  for(let i=0;i<12;i++){
    const a=i*tau/12
    o(x+1.81*Math.sin(a),.27,z+1.211*Math.cos(a),.226,.101,.202,i%2?'#c4ab79':'#84977a')
  }
  // 出水竹筒和石座
  o(19.72,.549,-6.79,1.25,1.247,1.199,'#625e59')
  o(19.82,1.102,-6.86,.843,.165,.836,snow)
  s(19.22,.85,-6.91,.214,1.519,.224,'#77934c')
  s(19.22,1.391,-6.53,.242,.208,1.078,'#8aa455',0,.234)
  s(19.22,1.269,-5.996,.156,.122,.036,'#3c593e')
  for(const y of [.756,1.143,1.566])s(19.22,y,-6.91,.248,.05,.239,'#c2b679')
  for(let i=0;i<9;i++)s(16.812,.139,-2.504+.179*i,4.925,.18,.167,i%2?'#b57b4e':'#b88256')
  pail(g,18.69,.231,-1.847,.313)
  for(let i=0;i<3;i++)s(17.758,.309+i*.155,-1.609,.772,.155,.657,i%2?'#579190':milk)
  for(let j=0;j<6;j++){
    const px=10.489+j*.729
    o(px,.081,-1.781+.212*Math.sin(j),.904,.151,.719,'#7a7975')
  }
  winterBed(g,9.79,-2.991,7,.396)
  winterBed(g,1.63,-3.994,5,.408)
  winterBed(g,13.044,-.591,6,.413)
  winterBed(g,15.23,-7.45,6,.38)
  for(let k=0;k<9;k++){
    const px=13.965+Math.sin(k*1.73)*.118
    o(px,.471,-7.514+k*.535,.701,.879,.771,pine)
    o(px,.791,-7.514+k*.535,.571,.242,.666,snow)
  }
}
function spaScreen(g){
  const {s,b}=kit(g,0)
  // 防止邻居直接看入水面。花坛与围屏在草坪东侧。
  for(let i=0;i<36;i++){
    const x=13.87+i*.196
    s(x,1.235,-8.14,.192,2.42,.152,i%3?'#997345':'#86633c')
    if(i<22)s(20.843,1.235,-8+i*.204,.152,2.42,.201,i%3?'#997345':'#86633c')
  }
  for(const h of [.294,1.736,2.433]){
    b(17.307,h,-8.038,7.222,.124,.161,timber)
    b(20.736,h,-5.857,.146,.124,4.533,timber)
  }
  s(17.307,2.527,-8.066,7.227,.089,.311,snow)
  for(const px of [14,16.15,18.553,20.681]){
    s(px,1.32,-7.953,.197,2.629,.188,timber)
    s(px,1.853,-7.737,.33,.571,.304,'+ffcb77')
    for(const h of [1.532,2.17])s(px,h,-7.736,.395,.078,.379,timber)
  }
}
function changeWater(g,index,t,on,occupied,actors){
  const {x,y,z,feed}=baths[index]
  if(on){
    const top=index?1.243:5.292
    for(let j=0;j<18;j++){
      const u=j/17
      const r=.085+.045*u+.019*Math.sin(t*15-u*19)
      g.ball(x+feed[0]+.009*Math.sin(u*9+t*6),top-u*(top-y),z+feed[1]+.067*Math.sin(Math.PI*u),r,.119,r,'+a8e5e5')
    }
    for(let j=0;j<13;j++){
      const a=j*2.4,r=.066+.128*(.5+.5*Math.sin(t*5.2+j*.96))
      g.ball(x+feed[0]+Math.cos(a)*r,y+.043+.023*Math.sin(t*6+j),z+feed[1]+Math.sin(a)*r,.049,.041,.049,'+e9fafa')
    }
  }
  for(let j=0;j<(index?6:3);j++){
    const a=t*.106+j*2.327,dx=(index?1.744:.78)*Math.sin(a),dz=(index?1.08:.51)*Math.cos(a)
    const u=x+dx,v=z+dz,h=y+.047+.015*Math.sin(6*dx+dz*4+1.62*t),r=index?.211:.157
    if(actors?actors.some(a=>Math.hypot(a.x-u,a.z-v)<.522)
      :occupied&&seats[index].some(([a,b])=>Math.hypot(dx-a,dz-b)<.522))continue
    g.ball(u,h,v,r,r*.879,r,j%2?'#f0a425':'#ffcc38')
    g.ball(u+.023,h+r*.419,v,.066,.033,.042,'#447744')
  }
}
// 两处泡汤中心相对水面的偏移，单位为米。
const seats=[
  [[-.457,-.032],[.436,.027]],
  [[-1.77,-.12],[-.98,-1.18],[.36,-1.33],[1.799,.019],[1.138,1.163]]
]
