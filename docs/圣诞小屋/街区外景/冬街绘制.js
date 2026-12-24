// 06B 独立预览。几何缓冲及屏幕空间阴影沿用雪夜模型，使用室外材质和光照。
function winterRenderer(canvas,boards) {
  const gl = canvas.getContext('webgl2', {antialias:true, alpha:true})
  if (!gl) throw new Error('请在支持 WebGL 2 的浏览器里打开此预览')
  let program = gl.createProgram()
  function shader(kind, source) {
    const s = gl.createShader(kind)
    gl.shaderSource(s, '#version 300 es\n'+source)
    gl.compileShader(s)
    if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(s))
    gl.attachShader(program, s)
  }
  shader(gl.VERTEX_SHADER, `
    layout(location=0) in vec3 pos;
    layout(location=1) in vec3 norm;
    layout(location=2) in vec3 center;
    layout(location=3) in vec3 size;
    layout(location=4) in vec4 paint;
    layout(location=5) in vec4 turn;
    uniform mat3 view;
    uniform vec3 eye;
    uniform vec2 zoom;
    out vec3 world, normal, local, fiber;
    flat out float material, grainSeed;
    out vec4 color;
    void main(){
      mat2 yaw=mat2(turn.x,-turn.y,turn.y,turn.x);
      mat2 pitch=mat2(turn.z,turn.w,-turn.w,turn.z);
      vec3 p=pos*size;
      normal=norm/size;
      if(abs(pos.x)>1.5){
        float r=min(.135,min(size.x,min(size.y,size.z))*.31);
        p=sign(pos)*(.5*size-r)+norm*r;
        normal=norm;
      }
      if(paint.a==20.)p+=normalize(normal)*.012;
      material=paint.a;
      grainSeed=dot(center,vec3(18.7,52.19,63.42));
      fiber=p;
      if(material==2.||material==10.){
        if(size.y>max(size.x,size.z))fiber=p.yzx;
        else if(size.z>size.x)fiber=p.zxy;
      }
      p.yz=pitch*p.yz;
      p.xz=yaw*p.xz;
      world=p+center;
      normal.yz=pitch*normal.yz;
      normal.xz=yaw*normal.xz;
      color=vec4(paint.rgb,paint.a==1.?1.:0.);local=pos;
      vec3 q=(world-eye)*view;
      gl_Position=vec4(q.xy*zoom,-q.z*1.0002-.060006,-q.z);
    }`)
  shader(gl.FRAGMENT_SHADER, `
    precision highp float;
    in vec3 world, normal, local, fiber;
    flat in float material, grainSeed;
    in vec4 color;
    uniform vec3 eye;
    uniform sampler2D shop,portraits;
    uniform float seconds;
    out vec4 frag;
    uniform sampler2D lights;
    uniform float night;
    void main(){
      vec3 n=normalize(normal);
      vec3 V=normalize(eye-world);
      if(dot(n,V)<0.)n=-n;
      float lit=.74+.27*dot(n,vec3(-.42,.83,.35));
      vec3 base=color.rgb*lit*vec3(.68,.78,1.);
      float bright=color.a;
      vec2 p=world.xz;
      if(material==2.||material==10.){
        float grain=sin(102.*fiber.y+sin(fiber.x*9.)+grainSeed+sin(18.*fiber.z));
        base*=.98+.073*grain;
      }
      if(material==4.||material==5.)base+=vec3(.45,.43,.4)*pow(max(0.,dot(n,normalize(V+vec3(-.55,.82,.44)))),30.);
      if(material==18.)base*=.74+.35*local.z;
      if(material==6.){
        float b=fract(p.y*1.8);
        float a=fract(p.x*.93+.5*mod(floor(p.y*1.8),2.));
        vec2 line=vec2(min(a,1.-a),min(b,1.-b));
        base*=.87+.13*smoothstep(.004,.024,min(line.x,line.y)+fwidth(world.x)*.07);
      }
      if(material==26.){
        // 细小常绿叶沿三维表面分布，远景衰减，避免垂直墙面拉丝。
        vec3 q=world*vec3(6.,8.,6.);
        float leaf=sin(3.3*q.y+sin(q.x*3.)+cos(q.z*3.5));
        float fleck=sin(q.x*9.3+sin(q.z*5.9)+q.y*4.1)*sin(q.z*8.2+cos(q.y*9.8)-q.x*5.1);
        float nearMix=1.-smoothstep(6.,28.,distance(eye,world));
        base*=1.+nearMix*(.078*leaf+.14*fleck);
        base+=vec3(.029,.046,.022)*nearMix*smoothstep(.59,.93,leaf)*fleck;
      }
      if(material==12.){
        float noise=fract(sin(dot(floor(p*49.),vec2(12.98,48.16)))*423.76);
        base*=.96+.09*noise;
      }
      // 每根灯杆将自己的灯罩位置写入光照图，院门和斑马线避让后仍能对齐。
      float lane=texture(lights,p/192.+.5).r*(1.-smoothstep(1.,4.7,world.y));
      float market=exp(-.036*(p.x+49.)*(p.x+49.))*smoothstep(-42.,-35.,p.y)*(1.-smoothstep(17.,22.,p.y));
      float home=exp(-length((p-vec2(11.,14.))*vec2(.16,.38)))+.67*exp(-length(p-vec2(14.,20.))*.41);
      float store=exp(-length((p-vec2(-51.,35.))*vec2(.156,.48)));
      float shopLight=(.4+.6*smoothstep(33.,35.,p.y))*(1.-smoothstep(41.,44.,p.y))*(1.-smoothstep(5.9,7.4,abs(p.x+51.)));
      float light=lane*.96+market*.69+home+store*.7+.72*shopLight;
      base*=mix(vec3(1.),vec3(.48,.55,.72),night);
      if(p.x>76.&&p.x<91.&&world.y< -2.7&&material==4.){
        float flow=seconds*.62;
        float wave=.53*sin(p.y*8.3+cos(3.*p.x+flow)+flow*1.7)+.54*sin(p.y*13.-p.x+flow);
        wave+=.38*cos(p.x*5.+p.y*3.+sin(p.y*11.+flow))+.36*sin(p.y*35.-p.x*2.7+flow);
        float reed=sin(p.x*3.1+sin(p.y*.69)+wave*1.28);
        float lamp=pow(max(0.,cos(3.14159*(p.x-75.)+.57*wave)),10.)*exp(-.17*abs(p.y+3.));
        lamp+=.92*pow(max(0.,cos(1.0472*(p.x-74.5)+.49*wave)),8.)*exp(-.18*abs(abs(p.y-26.8)-6.));
        base=mix(vec3(.105,.235,.326),vec3(.055,.116,.211),night)+vec3(.018,.026,.038)*(wave+.37*reed);
        base+=vec3(.96,.72,.36)*lamp*.44;
        base*=.58+.42*smoothstep(4.,8.,abs(p.y-26.8));
        light=0.;
      }
      base+=vec3(.41,.225,.067)*light*max(.21,lit)*(.36+color.r*.6);
      if(material==12.)base+=vec3(.37,.22,.096)*lane*pow(1.-abs(dot(V,n)),2.);
      if(p.x< -45.&&p.x> -57.&&p.y<=42.&&p.y>=34.86&&world.y<3.)
        base=mix(base,color.rgb*.85+vec3(.14,.118,.081),.72);
      if(abs(p.x+49.)<6.&&p.y>-35.&&p.y<17.&&world.y<3.1)
        base+=color.rgb*.26;
      if(p.x< -79.&&abs(p.y-26.8)<4.38&&world.y<6.26)base*=.33+.61*smoothstep(-87.,-79.,p.x);
      if(abs(p.y-26.8)<6.28&&p.x>74.&&p.x<93.&&world.y>0.){
        base+=vec3(.26,.104,.032)*exp(-.32*abs(p.x-83.5))*max(0.,1.-abs(world.y-1.)*.19);
      }
      if(abs(p.x-6.)<2.35&&abs(p.y-59.53)<2.05&&world.y>.17){
        base+=vec3(.286,.124,.037)*color.rgb*exp(-.29*abs(world.y-1.82));
      }
      if(material==1.)base=color.rgb;
      if(p.x< -83.&&abs(p.y-26.8)<4.37&&world.y<6.35)base=mix(vec3(.016,.023,.048),base,smoothstep(-99.,-83.,p.x));
            // 角色色块与笔触绑定到头部坐标，保持背面毛色连续。
      if(material==20.){
        // 描边批次单独剔除正面，保留背面的扩展轮廓。
        base=vec3(.136,.086,.099);
      }
      if((material>=21.&&material<=25.)||material>=64.){
        vec3 coat=color.rgb;
        vec3 cream=vec3(1.,.96,.887),walnut=vec3(.35,.199,.161);
        if(material==23.)coat=mix(coat,cream,smoothstep(.683,.716,local.y+.043*sin(local.x*19.)));
        if(material==24.)coat=mix(coat,walnut,.86*smoothstep(.66,.71,cos(18.*local.y+3.7*local.x)));
        if(material==25.)coat=mix(coat,walnut,.9*smoothstep(.72,.8,cos(39.*local.y+6.*local.x)));
        if(material>=64.){
          float tile=material-64.,kind=mod(tile,6.);
          vec3 q=local;
          float front=smoothstep(.03,.25,q.z),x=abs(q.x);
          if(kind==1.||kind==5.){
            float chin=-.14+.37*x*x+.065*cos(x*7.);
            coat=mix(coat,cream,1.-smoothstep(chin-.023,chin+.013,q.y));
          }
          if(kind==2.){
            float band=.16+max(0.,q.y)*.74;
            float spot=smoothstep(.55,.58,length(vec2(q.x*.69,q.y+q.z*.49-.23)));
            coat=mix(coat,q.x>0.?vec3(.97,.625,.304):vec3(.322,.269,.291),
              (1.-spot)*smoothstep(.08,.11,q.y+.34*x)*smoothstep(.02,.05,x+band-.53));
          }
          if(kind==5.){
            float stripe=min(x,abs(x-.23));
            coat=mix(coat,walnut,.88*smoothstep(.031,.055,.1-stripe)*smoothstep(.11,.26,q.y+.19-abs(q.z+.34)*.42));
          }
          vec2 cell=vec2(mod(tile,3.),floor(tile/3.));
          vec4 ink=texture(portraits,(cell+clamp(vec2(q.x,-q.y)*.5+.5,.005,.995))/vec2(3.,4.));
          coat=mix(coat,ink.rgb,front*ink.a);
        }
        float rim=pow(1.-abs(dot(n,V)),3.);
        float soft=.96+.08*n.y+.036*n.x-.102*rim;
        base=coat*soft*mix(vec3(1.,.978,.973),vec3(.77,.778,.87),night);
        base+=min(light,.95)*vec3(.128,.072,.014)*coat;
        base+=.027*rim;
      }
      if(material>=32.&&material<64.){
        vec2 uv=vec2(local.x+.5,.5-local.y);
        float k=material-32.;
        uv=(vec2(mod(k,4.),floor(k/4.))+clamp(uv,.006,.994))/vec2(4.,8.);
        base=texture(shop,uv).rgb;
        bright=.46;
      }
      float fog=smoothstep(24.,160.,distance(eye,world))*(1.-.74*smoothstep(35.,102.,eye.y));
      frag=vec4(mix(base,mix(vec3(.379,.447,.604),vec3(.126,.174,.303),night),fog*(.9-.18*night)),bright*(1.-fog));
    }`)
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program))
  gl.useProgram(program)
  gl.enable(gl.DEPTH_TEST)
  const uniform = name => gl.getUniformLocation(program,name)
  const clock=uniform('seconds'),eye=uniform('eye'), view=uniform('view'), zoom=uniform('zoom')
  function texture(image,unit,name){
    if(image.width>gl.getParameter(gl.MAX_TEXTURE_SIZE)){
      const tmp=document.createElement('canvas');tmp.width=4096;tmp.height=1024
      tmp.getContext('2d').drawImage(image,0,0,4096,1024);image=tmp
    }
    gl.activeTexture(gl.TEXTURE0+unit)
    gl.bindTexture(gl.TEXTURE_2D,gl.createTexture())
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image)
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE)
    gl.generateMipmap(gl.TEXTURE_2D)
    gl.uniform1i(uniform(name),unit)
  }
  const board=signBoard06(boards)
  texture(board,3,'shop')
  texture(villagerInk06(),6,'portraits')
  function lightMap(sites){
    const map=lampAtlas06(sites)
    gl.useProgram(geometry)
    gl.activeTexture(gl.TEXTURE4)
    gl.bindTexture(gl.TEXTURE_2D,gl.createTexture())
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,map)
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR)
    gl.uniform1i(gl.getUniformLocation(geometry,'lights'),4)
  }
  const {mesh,ranges,shapes}=streetMeshes06()
  gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer())
  gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(mesh),gl.STATIC_DRAW)
  function attrib(i,n,off,stride,rate){
    gl.enableVertexAttribArray(i)
    gl.vertexAttribPointer(i,n,gl.FLOAT,false,stride*4,off*4)
    gl.vertexAttribDivisor(i,rate)
  }
  attrib(0,3,0,6,0); attrib(1,3,3,6,0)
  const rgb=streetPaint06()
  // 静态层只上传一次，车流、行人和雪单独刷新。
  function layer(build) {
    const batches=build?ranges:[...ranges,...ranges]
    const buffers=batches.map(()=>gl.createBuffer())
    const data=batches.map(()=>[])
    function put(k,x,y,z,w,h,d,c,a=0,tilt=0){
      if(k===undefined||!Number.isFinite(x+y+z+w+h+d+a+tilt))throw Error('无效网格 '+k+' / '+[x,y,z,w,h,d])
      data[!build&&c[0]==="o"?k+ranges.length:k].push(x,y,z,w,h,d,...rgb(c),Math.cos(a),Math.sin(a),Math.cos(tilt),Math.sin(tilt))
    }
    const g={detail:(name,...v)=>put(shapes[name],...v),soft:(...v)=>put(4,...v),gable:(...v)=>put(3,...v),box:(...v)=>put(0,...v),ball:(...v)=>put(1,...v),
      cone:(x,y,z,r,h,c)=>put(2,x,y,z,2*r,h,2*r,c)}
    function update(fn){
      data.forEach(a=>a.length=0)
      fn(g)
      data.forEach((a,i)=>{
        if(!a.length)return
        gl.bindBuffer(gl.ARRAY_BUFFER,buffers[i])
        gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(a),build?gl.STATIC_DRAW:gl.DYNAMIC_DRAW)
      })
    }
    if(build) update(build)
    return fn=>{
      if(fn) update(fn)
      data.forEach((a,i)=>{
        if(!a.length)return
        gl.bindBuffer(gl.ARRAY_BUFFER,buffers[i])
        attrib(2,3,0,14,1);attrib(3,3,3,14,1);attrib(4,4,6,14,1);attrib(5,4,10,14,1)
        if(i>=ranges.length){gl.enable(gl.CULL_FACE);gl.cullFace(i===ranges.length+1?gl.BACK:gl.FRONT)}
        gl.drawArraysInstanced(gl.TRIANGLES,...batches[i],a.length/14)
        if(i>=ranges.length)gl.disable(gl.CULL_FACE)
      })
    }
  }
  // 屏幕空间的近接阴影和灯串光晕，沿深度边缘衰减。
  const geometry=program
  program=gl.createProgram()
  shader(gl.VERTEX_SHADER,`
    out vec2 uv;
    void main(){
      uv=vec2((gl_VertexID<<1)&2,gl_VertexID&2);
      gl_Position=vec4(uv*2.-1.,0.,1.);
    }`)
  shader(gl.FRAGMENT_SHADER,`
    precision highp float;
    in vec2 uv;
    uniform highp sampler2D depth;
    uniform sampler2D image;
    out vec4 result;
    float z(vec2 p){return .030003/(1.0001-texture(depth,p).x);}
    uniform float night;
    uniform sampler2D horizon;
    uniform mat3 skyAxes;
    uniform vec2 skyZoom;
    vec4 skyColor(){
      vec3 dir=normalize(skyAxes*vec3((2.*uv-1.)/skyZoom,-1.));
      float a=atan(dir.x,-dir.z);
      vec2 coord=vec2(.125+a*.159154943,.5-asin(clamp(dir.y,-1.,1.))*.63662);
      vec3 color=textureLod(horizon,coord,0.).rgb;
      color=mix(color,color*vec3(.26,.34,.6)+vec3(.018,.034,.089),night*(1.-smoothstep(.79,.99,color.b)));
      return vec4(mix(color,vec3(.067,.095,.215),smoothstep(.6,.82,dir.y)),1.);
    }
    void main(){
      vec2 pixel=1./vec2(textureSize(image,0));
      float d=z(uv);
      if(d>290.){result=skyColor();return;}
      vec4 c=texture(image,uv);
      vec2 v=vec2(.81,.59);
      float ao=0.;
      vec3 glow=vec3(0.);
      for(int i=0;i<12;i++){
        float r=1.+float(i)*.94;
        vec2 offset=v*r*pixel;
        float a=d-z(uv+offset),b=d-z(uv-offset);
        float threshold=d*pixel.y*r;
        float edge=smoothstep(.02,.9,(a+b)/threshold);
        ao+=edge*(1.-smoothstep(.45,1.4,max(abs(a),abs(b))));
        vec4 lamp=texture(image,uv+offset*1.55);
        glow+=lamp.rgb*lamp.a*max(.0,lamp.r-.36);
        v=mat2(-.737,.676,-.676,-.737)*v;
      }
      vec3 color=c.rgb*(1.-ao*.049*(1.-c.a))+glow*.045;
      color*=1.02-.21*dot(uv-.5,uv-.5);
      result=vec4(color,1.);
    }`)
  gl.linkProgram(program)
  if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program))
  gl.useProgram(program)
  gl.uniform1i(uniform('image'),0)
  gl.uniform1i(uniform('depth'),1)
  const skyView=uniform('skyAxes'), skyScale=uniform('skyZoom')
  texture(skyBand(gl),7,'horizon')
  const target=gl.createFramebuffer(), textures=[gl.createTexture(),gl.createTexture()]
  const empty=gl.createVertexArray()
  let width=0,height=0
  const nightLocation=[geometry,program].map(p=>gl.getUniformLocation(p,"night"))
  function setNight(n){
    for(const [i,p] of [geometry,program].entries()){gl.useProgram(p);gl.uniform1f(nightLocation[i],n)}
  }
  function present(){
    gl.bindFramebuffer(gl.FRAMEBUFFER,null)
    gl.bindVertexArray(empty)
    gl.disable(gl.DEPTH_TEST)
    gl.useProgram(program)
    gl.drawArrays(gl.TRIANGLES,0,3)
    gl.bindVertexArray(null)
    gl.useProgram(geometry)
  }
  function camera(origin,axes,f,t){
    const scale=Math.min(1.8,devicePixelRatio,1600/innerWidth)
    const w=Math.round(innerWidth*scale),h=Math.round(innerHeight*scale)
    if(canvas.width!==w || canvas.height!==h){canvas.width=w;canvas.height=h}
    gl.useProgram(program)
    gl.uniformMatrix3fv(skyView,false,axes.flat())
    gl.uniform2f(skyScale,f*h/w,f)
    gl.useProgram(geometry)
    gl.uniform1f(clock,t)
    gl.enable(gl.DEPTH_TEST)
    gl.bindFramebuffer(gl.FRAMEBUFFER,target)
    if(width!==w||height!==h){
      width=w;height=h
      textures.forEach((t,i)=>{
        gl.activeTexture(gl.TEXTURE0+i)
        gl.bindTexture(gl.TEXTURE_2D,t)
        gl.texImage2D(gl.TEXTURE_2D,0,i?gl.DEPTH_COMPONENT24:gl.RGBA8,w,h,0,i?gl.DEPTH_COMPONENT:gl.RGBA,i?gl.UNSIGNED_INT:gl.UNSIGNED_BYTE,null)
        for(const p of [gl.TEXTURE_MAG_FILTER,gl.TEXTURE_MIN_FILTER])gl.texParameteri(gl.TEXTURE_2D,p,i?gl.NEAREST:gl.LINEAR)
        for(const p of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,p,gl.CLAMP_TO_EDGE)
        gl.framebufferTexture2D(gl.FRAMEBUFFER,i?gl.DEPTH_ATTACHMENT:gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,t,0)
      })
    }
    gl.viewport(0,0,w,h)
    gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT)
    gl.uniform3fv(eye,origin)
    gl.uniformMatrix3fv(view,false,axes.flat())
    gl.uniform2f(zoom,f*h/w,f)
  }
  return {gl,layer,camera,present,lightMap,setNight}
}

function skyBand(gl){
const W=8192,H=2048,mid=1024,P=Math.PI,T=2*P
const image=document.createElement('canvas');image.width=W;image.height=H
const c=image.getContext('2d'),{sin,cos,floor}=Math
let seed=19238
function rand(){seed=(1664525*seed+1013904223)>>>0;return seed/4294967296}
function rect(x,y,w,h,a){c.fillStyle=a;c.fillRect(x,y,w,h)}
function poly(a,fill,stroke,w=1){
 c.beginPath();for(let i=0;i<a.length;i+=2)c.lineTo(a[i],a[i+1])
 if(fill){c.closePath();c.fillStyle=fill;c.fill()}
 if(stroke){c.strokeStyle=stroke;c.lineWidth=w;c.stroke()}
}
function dot(x,y,r,col){c.beginPath();c.arc(x,y,r,0,T);c.fillStyle=col;c.fill()}
function glow(x,y,r,col){
 const a=c.createRadialGradient(x,y,0,x,y,r);a.addColorStop(0,col);a.addColorStop(1,col.slice(0,7)+'00');rect(x-r,y-r,r*2,r*2,a)
}
function grad(top,bot,colors){const a=c.createLinearGradient(0,top,0,bot);colors.forEach((q,i)=>a.addColorStop(i/(colors.length-1),q));return a}
function wrap(x,f){for(const dx of [0,W,-W]){if(x+dx< -900||x+dx>W+900)continue;c.save();c.translate(x+dx,0);f();c.restore()}}
const sky=grad(0,1110,['#111837','#1e305a','#364f83','#6475aa','#ce94a0','#ffc98d'])
rect(0,0,W,H,sky)
glow(6580,971,780,'#ffab67be')
glow(1317,564,195,'#fff7ce70');glow(1317,564,88,'#ffe5b277');dot(1317,564,40,'#fff9db')
for(let i=0;i<2000;i++){
 const x=rand()*W,y=rand()*819,r=rand()**6*1.7+.4
 dot(x,y,r,'#fff7e1a6')
 if(r>1.96){glow(x,y,12,'#fff9d07f');poly([x-6,y,x+6,y],null,'#fff4cfb8');poly([x,y-7,x,y+7],null,'#fff4cfb8')}
}
for(let i=0;i<58;i++){
 const x=rand()*W,y=565+rand()*356,size=90+rand()*380
 const p=[0,y]
 for(let j=1;j<19;j++)p.push(j*size/19,y-sin(P*j/19)*(rand()*12+7))
 p.push(size,y+4,size*.47,y+7)
 wrap(x,()=>poly(p,i%2?'#ffdfc11d':'#a3a4d437'))
}
const high=x=>Math.pow((1+cos((x-1024)*T/W))/2,6)
for(let layer=0;layer<3;layer++){
 const h=x=>945+layer*43-(170-layer*49)*high(x)+sin(x*T*5/W+layer)*36+sin(x*T*17/W+layer)*25+cos(x*T*39/W+2*layer)*12+cos(x*T*103/W)*4
 const p=[0,H]
 for(let x=0;x<=W;x+=4)p.push(x,h(x))
 p.push(W,H)
 poly(p,['#8b83a3','#66719b','#4b5e85'][layer])
 if(layer<2){
  let q=[]
  for(let x=0;x<=W;x+=4)q.push(x,h(x))
  for(let x=W;x>=0;x-=4)q.push(x,h(x)+(5+high(x)*43)*(1.1+.56*sin(91*T*x/W)+.22*sin(281*T*x/W)+.16*cos(x*T*339/W)))
  poly(q,layer?'#b6c4e1a8':'#ffd7c9bf')
 }
}
function tree(x,y,h,col,cap){
 const a=h*.22
 rect(x-h*.018,y-h*.8,h*.036,h*.81,col)
 for(let i=0;i<6;i++){
  const w=a*(.27+i*.152),v=y-h+i*h*.126
  const p=[x,v,x+w*.6,v+h*.146,x+w,v+h*.236,x+w*.44,v+h*.227,x+w*.56,v+h*.253,x,v+h*.24,x-w*.82,v+h*.253,x-w*.71,v+h*.228,x-w,v+h*.234]
  poly(p,col)
  if(cap)poly([x,v,x+w*.83,v+h*.194,x+w*.37,v+h*.163,x+w*.23,v+h*.181,x-w*.19,v+h*.148,x-w*.83,v+h*.195],cap)
 }
}
for(let i=0;i<1380;i++){
 const x=rand()*W,y=1068-100*high(x)-27*cos(x*T*13/W),h=30+rand()*97
 wrap(x,()=>tree(0,y,h,'#394d71'))
}
rect(0,1070,W,978,grad(1070,1750,['#93a2cb','#8395bb','#607ba6']))
return image
}


function streetMeshes06(){
  const mesh=[], ranges=[]
  function quad(a,b,c,d) {
    for(const v of [a,b,c,a,c,d]) mesh.push(...v)
  }
  function finish() {
    const start=ranges.reduce((s,r)=>s+r[1],0)
    ranges.push([start,mesh.length/6-start])
  }
  for(let k=0;k<3;k++) for(const sign of [-1,1]) {
    function v(x,y) {
      const p=[0,0,0], n=[0,0,0]
      p[k]=sign*.5; n[k]=sign
      p[(k+1)%3]=x; p[(k+2)%3]=y
      return [...p,...n]
    }
    quad(v(-.5,-.5),v(.5,-.5),v(.5,.5),v(-.5,.5))
  }
  finish()
  const count=14, step=Math.PI*2/count
  function sphere(i,j){
    const a=step*i,b=Math.PI*(j/9-.5)
    const n=[Math.sin(a)*Math.cos(b),Math.sin(b),Math.cos(a)*Math.cos(b)]
    return [...n.map(x=>x*.5),...n]
  }
  for(let i=0;i<count;i++)for(let j=0;j<9;j++)
    quad(sphere(i,j),sphere(i,j+1),sphere(i+1,j+1),sphere(i+1,j))
  finish()
  for(let i=0;i<count;i++){
    const a=i*step,b=a+step
    const p=[Math.sin(a)*.5,-.5,Math.cos(a)*.5],q=[Math.sin(b)*.5,-.5,Math.cos(b)*.5]
    const n=[Math.sin(a+step/2),.5,Math.cos(a+step/2)]
    mesh.push(...p,...n,...q,...n,0,.5,0,...n, ...p,0,-1,0,...q,0,-1,0,0,-.5,0,0,-1,0)
  }
  finish()
  // 沿东西延伸的三角棱柱，用于人字山墙。
  for(const x of [-.5,.5]){
    const n=[Math.sign(x),0,0]
    mesh.push(x,-.5,-.5,...n,x,.5,0,...n,x,-.5,.5,...n)
  }
  finish()
  // 带圆角的长方体，半径按最短边限制，不把倒角随长边拉伸。
  for(let k=0;k<3;k++)for(const s of [-1,1]){
    function corner(i,j){
      const p=[0,0,0],n=[0,0,0]
      p[k]=s*2;n[k]=s
      for(const [q,r] of [[(k+1)%3,i],[(k+2)%3,j]]){
        p[q]=r<2?-2:2
        n[q]=[-1,0,0,1][r]
      }
      const l=Math.hypot(...n)
      return [...p,...n.map(v=>v/l)]
    }
    for(let i=0;i<3;i++)for(let j=0;j<3;j++)
      quad(corner(i,j),corner(i+1,j),corner(i+1,j+1),corner(i,j+1))
  }
  finish()
  const shapes={}
  homeSurfaces((name,make)=>{
    if(name.startsWith('ladle'))return // 室内汤勺依赖厨房动作参数，外景不加载。
    shapes[name]=ranges.length;make();finish()
  },quad)
  cedarMeshes(shapes,ranges,quad,finish)
  hedgeMeshes06(shapes,ranges,quad,finish)
  gardenSurfaces06(shapes,ranges,quad,finish)
  animalSurfaces06(shapes,ranges,quad,finish)
  if(typeof snowMeshes10==='function')snowMeshes10(shapes,ranges,quad,finish)
  if(typeof fittingMeshes23==='function')fittingMeshes23(shapes,ranges,quad,finish)
  if(typeof coniferMeshes24==='function')coniferMeshes24(shapes,ranges,quad,finish)
  if(typeof hollyMeshes24==='function')hollyMeshes24(shapes,ranges,quad,finish)
  return {mesh,ranges,shapes}
}

function signBoard06(boards){
  const board=document.createElement('canvas')
  board.width=2048;board.height=1024
  const ctx=board.getContext('2d')
  boards.forEach(([name,bg,fg],i)=>{
    ctx.save();ctx.translate(i%4*512,Math.floor(i/4)*128)
    ctx.fillStyle=bg;ctx.fillRect(0,0,512,128)
    ctx.strokeStyle=fg+'9a';ctx.lineWidth=2;ctx.strokeRect(10,10,492,108)
    ctx.font='bold 76px "Microsoft YaHei",sans-serif';ctx.fillStyle=fg
    ctx.textAlign='center';ctx.textBaseline='middle'
    ctx.fillText(name.length<6?name.split('').join(' '):name,256,66,455)
    ctx.restore()
  })
  return board
}

function lampAtlas06(sites){
    const map=document.createElement('canvas')
    map.width=map.height=1024
    const brush=map.getContext('2d')
    brush.fillStyle='#000';brush.fillRect(0,0,1024,1024)
    brush.globalCompositeOperation='lighter'
    const unit=1024/192
    for(const [x,z,h] of sites){
      const X=512+x*unit,Z=512+z*unit,r=unit*h*1.46
      const lamp=brush.createRadialGradient(X,Z,0,X,Z,r)
      lamp.addColorStop(0,'#ffb673');lamp.addColorStop(.46,'#994914');lamp.addColorStop(1,'#000')
      brush.fillStyle=lamp;brush.fillRect(X-r,Z-r,r*2,r*2)
    }
  return map
}

function streetPaint06(){
  const colors=new Map()
  // 前缀为木、布、釉、金属、藤、帘、格纹、靠垫和漆木。未标注的旧道具仍用原色。
  const finishes={w:2,f:3,g:4,m:5,k:6,t:7,r:8,l:9,p:10,v:11,h:12,s:13,d:14,b:15,c:16,e:17,a:18,i:19,o:20,j:21,x:23,y:24,z:25,u:26}
  function rgb(s){
    if(!colors.has(s)){
      const tag=s[0]==='@'?32+Number(s.slice(1,-7)):finishes[s[0]]||+(s[0]==='+')
      const c=parseInt(s.slice(-6),16)
      colors.set(s,[(c>>16)/255,((c>>8)&255)/255,(c&255)/255,tag])
    }
    return colors.get(s)
  }
  return rgb
}
