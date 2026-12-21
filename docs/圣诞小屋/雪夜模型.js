// 独立分镜用的实例化网格。长宽高都按米计，局部原点在积木中心。
function snowModel(canvas) {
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
      if(abs(pos.x)>1.){
        float r=min(.135,min(size.x,min(size.y,size.z))*.31);
        p=sign(pos)*(.5*size-r)+norm*r;
        normal=norm;
      }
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
    uniform sampler2D shop,television;
    uniform float seconds;
    uniform float clipHeight;
    out vec4 frag;
    // 用物体自身的米制坐标排纹，材质跟随物件一起转动。细线小于一个像素就淡出。
    float waves(float a){
      return sin(a)*(1.-smoothstep(1.3,3.6,fwidth(a)));
    }
    float stripe(float a,float w){
      float m=max(.0001,fwidth(a)*.55);
      return (1.-smoothstep(w-m,w+m,abs(fract(a+.5)-.5)))*(1.-smoothstep(.21,.63,m));
    }
    vec3 finishSurface(vec3 base,vec3 n){
      vec3 V=normalize(eye-world);
      if(dot(n,V)<0.)n=-n;
      vec3 L=normalize(vec3(-.42,.81,.39));
      vec3 H=normalize(L+V);
      float nh=max(dot(n,H),0.),rim=pow(1.-max(dot(n,V),0.),3.);
      float lit=.19+.81*max(dot(n,L),0.);
      vec3 p=fiber;
      if(material==16.){
        // 白瓷金边与手绘冬青。用盘子局部坐标绘制，托盘斜放沥水时纹样随器物一起转动。
        float r=length(local.xz),ang=atan(local.x,local.z+.00001);
        float blur=clamp(fwidth(r),.0012,.021);
        float w=r-.0055*cos(12.*ang);
        float border=1.-smoothstep(.004,.005+blur,abs(w-.484));
        float ink=1.-smoothstep(.0025,.003+blur,abs(r-.361));
        vec2 uv=vec2((fract(ang*1.9098593+.5)-.5)*.228,r-.429);
        vec2 leaf=vec2(abs(uv.x)-.042,uv.y-.013);
        leaf=mat2(.896,-.444,.444,.896)*leaf;
        float L=length(leaf*vec2(.45,1.));
        float fruit=min(length(uv-vec2(0.,.008)),length(vec2(abs(uv.x)-.014,uv.y+.011)));
        vec3 clay=vec3(.983,.952,.845);
        clay=mix(clay,vec3(.04,.321,.292),max(ink,.92*(1.-smoothstep(.011,.012+blur,L))));
        clay=mix(clay,vec3(.729,.109,.127),1.-smoothstep(.01,.011+blur,fruit));
        clay=mix(clay,vec3(.81,.51,.165),border);
        base=clay*(.773+.248*lit)+vec3(.094,.026,.01);
        base+=vec3(1.,.95,.86)*(.412*pow(nh,114.)+.171*rim+.19*pow(nh,11.)*border);
      }else if(material==17.){
        float veins=.06*waves(atan(local.x,local.z+.0001)*91.);
        base=mix(base,color.rgb,.456)*(.71+.452*smoothstep(.01,.352,length(local.xz))+veins);
        base+=vec3(.173,.103,.065)*rim;
      }else if(material==18.){
        float v=abs(local.x);
        float mid=1.-smoothstep(.006,.024+fwidth(v),v);
        base=color.rgb*(.62+.41*lit+.29*local.z+.075*waves(46.*local.z-18.*v));
        base+=vec3(.17,.214,.069)*mid+.157*pow(nh,21.);
      }else if(material==19.){
        float r=length(local.xz);
        base*=1.-.26*smoothstep(.312,.512,r)+.068*waves(113.*local.x)*waves(local.z*84.);
      }else if(material==2.||material==10.){
        // 桦木及刷漆木作，木纹沿长边，在端面转为年轮。
        float a=p.x,b=p.y+p.z;
        float q=grainSeed;
        float line=b*96.+q+2.2*sin(a*3.5+q+sin(b*8.3))+.74*sin(a*9.6+b*17.);
        float grain=.047*waves(line)+.031*waves(2.71*line+.53*sin(a*5.))+.019*waves(7.*line);
        float ring=.055*waves(b*23.+.73*sin(a*2.9+q)+q);
        base*=.967+(grain+ring)*(material==10.?.37:1.);
        base+=vec3(1.,.739,.447)*(.104*pow(nh,28.)+.091*rim)*lit;
      }else if(material==3.||material==7.||material==8.||material==9.||material==14.){
        vec2 st=material==14.?vec2(p.z,p.x+p.y):material==8.?p.xz:(abs(n.y)>.58?p.xz:vec2(p.x+p.z,p.y));
        float weave=waves(st.x*1040.+1.22*sin(st.y*453.))*waves(st.y*856.);
        float nap=waves(st.x*305.+sin(st.y*155.))*waves(st.y*330.);
        base*=.95+.129*weave+.055*nap;
        if(material==7.){
          vec2 uv=local.xy+.5;
          float hem=min(uv.y,1.-uv.y);
          float band=stripe(hem-.046,.0038)+stripe(hem-.058,.0017);
          float damask=stripe((uv.y-.095)*12.,.085);
          float x=abs(fract(uv.x*10.+.5)-.5),y=abs(uv.y-.091);
          float diamond=1.-smoothstep(.016,.019,y+x*.067);
          base=mix(base,vec3(.96,.71,.35)*(.74+.37*lit),min(1.,band+diamond*.88));
          base*=.76+.41*smoothstep(-.34,.3,local.z);
          base*=1.-.21*exp(-abs(uv.y-.407)*39.);
          base+=color.rgb*.059*damask*stripe(uv.x*10.+.5,.09);
        }
        if(material==8.||material==14.){
          float checks=stripe(st.x*5.,.193)+stripe(st.y*5.,.204);
          base*=1.-.158*checks;
          base=mix(base,vec3(.96,.809,.573)*(.62+.451*lit),.71*max(stripe(st.x*10.+.32,.025),stripe(st.y*10.+.32,.026)));
        }
        if(material==9.){
          float welt=1.-smoothstep(.018,.042,abs(local.y));
          base*=1.-.26*welt;
        }
        base+=vec3(.196,.143,.099)*rim*(.51+.49*lit);
      }else if(material==4.||material==5.){
        // 釉面反射窄窗及顶灯。拉丝黄铜留一条宽而有色的高光。
        vec3 r=reflect(-V,n);
        float window=pow(max(0.,dot(r,normalize(vec3(-.55,.3,.76)))),42.);
        float line=smoothstep(.965,.999,cos(8.2*r.x+1.1))*smoothstep(.0,.48,r.y);
        if(material==5.){
          base=base*(.57+.29*r.y+.35*lit)+color.rgb*(.43*line+.69*pow(nh,14.)+.37*rim);
          base+=vec3(1.,.87,.63)*(.64*window+.57*pow(nh,83.));
        }else{
          base+=vec3(1.,.939,.853)*(.56*pow(nh,93.)+.38*window+.14*rim+.13*line);
        }
      }else if(material==6.){
        float t=p.y*1354.+p.x*129.+p.z*62.;
        base*=.943+.086*waves(t)+.066*waves(t*.242);
        base*=.86+.18*lit;
        base+=vec3(.14,.074,.026)*pow(nh,19.);
      }
      return base;
    }
    float pool(vec3 p,float r){return 1./(1.+dot(p,p)*r);}
    void main(){
      if(world.y<clipHeight)discard;
      if(material==20.){
        vec2 st=vec2(local.x,-local.y)+.5;
        vec2 edge=max(abs(local.xy)*vec2(1.505,.943)-vec2(.678,.398),vec2(0.));
        if(length(edge)>.074)discard;
        vec3 rgb=texture(television,st).rgb;
        float gloss=.086*(1.-smoothstep(.05,.17,abs(st.x+.49*st.y-.38)));
        frag=vec4(rgb+gloss,.12);return;
      }
      if(abs(world.z-28.37)<.001 && abs(world.x-6.)<=4. && abs(world.y-3.25)<=.37){
        vec3 label=texture(shop,vec2((10.-world.x)/8.,(3.62-world.y)/.74)).rgb;
        frag=vec4(label,label.r);return;
      }
      if(material==15.){
        vec2 p=local.xy*2.;
        float r=length(p);
        if(r>=1.)discard;
        float rim=smoothstep(.67,.96,r);
        vec3 film=.79+.2*cos(vec3(2.7,.6,.1)+p.y*3.9+2.*r);
        float sheen=1.-smoothstep(.074,.225,length(p-vec2(-.4,.51)));
        sheen+=.7*(1.-smoothstep(.018,.092,length(p-vec2(-.18,.68))));
        float edge=1.-smoothstep(.944,1.,r);
        frag=vec4(mix(film,vec3(1.),sheen),(.086+.72*rim+.84*sheen)*edge);return;
      }
      if(material==13.){
        float r=dot(local.xy,local.xy);
        frag=vec4(color.rgb,.49*exp(-r*15.)*(1.-smoothstep(.16,.246,r)));return;
      }
      if(material==12.){
        float pleat=.83+.15*abs(dot(normalize(normal),normalize(vec3(-.27,.22,1.))));
        float glow=1.-.24*abs(local.y);
        frag=vec4(color.rgb*glow*pleat,.61);return;
      }
      if(material==11.){
        vec2 q=local.xy+vec2(0.,.5);
        float v=q.y;
        float phase=v*6.5-seconds*2.3+grainSeed;
        float d=q.x-.088*sin(phase+.52*sin(phase*.72));
        float plume=exp(-d*d/(.004+.033*v))*.27;
        float w=q.x+.156+.067*sin(phase*1.31);
        plume+=.19*exp(-w*w/(.003+.016*v));
        float fade=smoothstep(0.,.137,v)*(1.-smoothstep(.27,.98,v));
        frag=vec4(color.rgb,plume*fade);return;
      }
      vec3 n=normalize(normal);
      float light=.75+.32*dot(n,vec3(-.48,.73,.49));
      vec3 base=color.rgb*light;
      bool inside=world.y>.4 && world.y<7.3 && world.x>0. && world.x<20. && world.z>0. && world.z<14.;
      if(inside){
        vec3 p=world-vec3(0.,world.y>4.?4.05:.45,0.);
        float lamp=pool(p-vec3(10.,1.4,1.9),.57)+pool(p-vec3(1.,1.4,3.3),.6)+pool(p-vec3(8.25,1.7,12.),.32);
        if(world.y<4.){
          float taskLight=pool((p-vec3(14.,1.49,4.6))*vec3(.64,1.,1.),.98);
          float under=pool((p-vec3(15.,1.66,.46))*vec3(.23,1.,1.),2.);
          lamp+=.71*taskLight+.64*under;
          float flame=.88+.075*sin(seconds*6.2)+.049*sin(seconds*10.3);
          lamp+=flame*1.74*pool((world-vec3(10.87,1.18,6.69))*vec3(.63,1.12,1.),1.83);
          if(p.y<.05){
            vec2 island=max(abs(p.xz-vec2(15.06,5.13))-vec2(1.8,.61),0.);
            float cabinets=max(abs(p.z-.68)-.5,0.);
            base*=1.-.35*exp(-dot(island,island)*5.)-.3*exp(-cabinets*cabinets*3.)*smoothstep(11.8,12.5,p.x);
          }
        }else{
          lamp+=.53*pool((p-vec3(6.,1.,1.7))*vec3(.27,1.,1.),.82);
          lamp+=.45*pool(p-vec3(19.1,1.3,2.),2.);
        }
        base=base*vec3(1.11,1.01,.96)+vec3(.35,.15,.038)*lamp;
        float grain=sin(143.*world.z+3.*sin(world.x*1.5)+sin(world.z*22.));
        if(p.y<.014)base*=.971+.025*grain;
        if(p.y<.055){
          vec2 wall=min(world.xz,vec2(20.,14.)-world.xz);
          base*=1.-.32*exp(-min(wall.x,wall.y)*2.);
          vec2 d=max(vec2(0.),abs(world.xz-vec2(1.24,5.))-vec2(.55,1.95));
          float shade=exp(-dot(d,d)*3.)+pool(p-vec3(10.,0.,1.8),.88);
          if(world.y<1.) base*=1.-.43*shade;
        }
      }else{
        float warm=pool(world-vec3(15.3,2.5,14.6),.54)+pool(world-vec3(6.,1.45,14.3),.19)
          +pool(world-vec3(6.,1.,-.7),.18)+pool(world-vec3(14.,.6,21.),.29);
        warm+=.64*pool(world-vec3(8.9,.9,-2.85),.95)+.76*pool(world-vec3(8.45,1.43,27.65),.57);
        warm+=.62*pool(world-vec3(8.,.72,17.2),.67)+.5*pool(world-vec3(2.,1.7,27.68),.84);
        base*=vec3(.66,.757,.97);
        if(world.y<.32){
          vec2 outside=max(abs(world.xz-vec2(10.,7.))-vec2(10.,7.),vec2(0.));
          base*=1.-.51*exp(-length(outside)*1.25);
        }
        base+=vec3(.58,.29,.055)*warm;
      }
      if(world.z>28. && world.z<36.2 && world.x>.02 && world.x<11.98 && world.y<3.8)base=base*1.26+vec3(.12,.088,.059);
      if(world.z<0. && world.x>13.45 && world.x<21.){
        float light=pool(world-vec3(17.4,1.,-6.),.38);
        base+=vec3(.4,.21,.049)*light;
      }
      if(material>1.)base=finishSurface(base,n);
      base=mix(base,color.rgb,color.a);
      if(world.y<.01 && color.a>.5){
        float r=length(local.xz)*2.;
        base=mix(vec3(.104,.154,.263),color.rgb,.53*(1.-smoothstep(.0,1.,r)));
      }
      float fog=smoothstep(38.,78.,length(world.xz-vec2(10.,7.)));
      frag=vec4(mix(base,vec3(.11,.161,.27),fog),color.a);
    }`)
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program))
  gl.useProgram(program)
  gl.enable(gl.DEPTH_TEST)
  const uniform = name => gl.getUniformLocation(program,name)
  const clock=uniform('seconds'),eye=uniform('eye'), view=uniform('view'), zoom=uniform('zoom')
  const clipHeight=uniform('clipHeight')
  gl.uniform1f(clipHeight,-100)
  // 把字烘到店招正面，旋转时随实体一起透视和遮挡。
  const board=document.createElement('canvas')
  board.width=1024;board.height=96
  const ctx=board.getContext('2d')
  ctx.fillStyle='#155057';ctx.fillRect(0,0,1024,96)
  ctx.fillStyle='#fff2c6';ctx.textAlign='center';ctx.textBaseline='middle'
  ctx.font='bold 68px "Microsoft YaHei",sans-serif'
  ctx.fillText('雪 灯 便 利 店',512,50)
  for(const x of [0,792]){
    ctx.fillStyle='#ffbe56';ctx.fillRect(x,39,232,9)
    ctx.fillStyle='#91dccc';ctx.fillRect(x,54,232,5)
  }
  gl.activeTexture(gl.TEXTURE3)
  gl.bindTexture(gl.TEXTURE_2D,gl.createTexture())
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,board)
  gl.generateMipmap(gl.TEXTURE_2D)
  gl.uniform1i(uniform('shop'),3)
  gl.uniform1i(uniform('television'),6)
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
  homeSurfaces((name,make)=>{shapes[name]=ranges.length;make();finish()},quad)
  gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer())
  gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(mesh),gl.STATIC_DRAW)
  function attrib(i,n,off,stride,rate){
    gl.enableVertexAttribArray(i)
    gl.vertexAttribPointer(i,n,gl.FLOAT,false,stride*4,off*4)
    gl.vertexAttribDivisor(i,rate)
  }
  attrib(0,3,0,6,0); attrib(1,3,3,6,0)
  const colors=new Map()
  // 前缀为木、布、釉、金属、藤、帘、格纹、靠垫和漆木。未标注的旧道具仍用原色。
  const finishes={w:2,f:3,g:4,m:5,k:6,t:7,r:8,l:9,p:10,v:11,h:12,s:13,d:14,b:15,c:16,e:17,a:18,i:19,u:20}
  function rgb(s){
    if(!colors.has(s)){
      const tag=finishes[s[0]]||+(s[0]==='+')
      const c=parseInt(s.slice(-6),16)
      colors.set(s,[(c>>16)/255,((c>>8)&255)/255,(c&255)/255,tag])
    }
    return colors.get(s)
  }
  // 静态层只上传一次，车流、行人和雪单独刷新。
  function layer(build) {
    const buffers=ranges.map(()=>gl.createBuffer())
    const data=ranges.map(()=>[])
    function put(k,x,y,z,w,h,d,c,a=0,tilt=0){
      data[k].push(x,y,z,w,h,d,...rgb(c),Math.cos(a),Math.sin(a),Math.cos(tilt),Math.sin(tilt))
    }
    const g={detail:(name,...v)=>put(shapes[name],...v),soft:(...v)=>put(4,...v),gable:(...v)=>put(3,...v),box:(...v)=>put(0,...v),ball:(...v)=>put(1,...v),
      cone:(x,y,z,r,h,c)=>put(2,x,y,z,2*r,h,2*r,c)}
    function update(fn){
      data.forEach(a=>a.length=0)
      fn(g)
      data.forEach((a,i)=>{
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
        gl.drawArraysInstanced(gl.TRIANGLES,...ranges[i],a.length/14)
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
    void main(){
      vec2 pixel=1./vec2(textureSize(image,0));
      float d=z(uv);
      if(d>290.){result=vec4(0.);return;}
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
  const target=gl.createFramebuffer(), textures=[gl.createTexture(),gl.createTexture()]
  const empty=gl.createVertexArray()
  let width=0,height=0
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
    const scale=Math.min(1.8,devicePixelRatio,1800/innerWidth)
    const w=Math.round(innerWidth*scale),h=Math.round(innerHeight*scale)
    if(canvas.width!==w || canvas.height!==h){canvas.width=w;canvas.height=h}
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
  // 透明物在不透明场景就位后叠加。泡泡需在角色与浴缸水面绘制之后做深度测试。
  const thin=layer()
  function transparent(build){
    gl.useProgram(geometry)
    gl.depthMask(false)
    gl.enable(gl.BLEND);gl.blendFuncSeparate(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA,gl.ZERO,gl.ONE)
    thin(build)
    gl.disable(gl.BLEND);gl.depthMask(true)
  }
  const water=waterPass(gl)
  // 以水面为镜像平面。只重画池边的实体和水面以上的角色，半分辨率共用一张贴图。
  const mirror=gl.createFramebuffer(),image=gl.createTexture(),depth=gl.createRenderbuffer()
  let mw=0,mh=0
  function reflect(index,origin,axes,paint){
    const h=baths[index].y
    const reflected=[origin[0],2*h-origin[1],origin[2]]
    const basis=axes.map(([x,y,z])=>[x,-y,z])
    gl.activeTexture(gl.TEXTURE5)
    gl.bindTexture(gl.TEXTURE_2D,image)
    gl.bindFramebuffer(gl.FRAMEBUFFER,mirror)
    if(mw!==Math.ceil(width/2)||mh!==Math.ceil(height/2)){
      mw=Math.ceil(width/2);mh=Math.ceil(height/2)
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,mw,mh,0,gl.RGBA,gl.UNSIGNED_BYTE,null)
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR)
      for(const side of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,side,gl.CLAMP_TO_EDGE)
      gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,image,0)
      gl.bindRenderbuffer(gl.RENDERBUFFER,depth)
      gl.renderbufferStorage(gl.RENDERBUFFER,gl.DEPTH_COMPONENT16,mw,mh)
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER,gl.DEPTH_ATTACHMENT,gl.RENDERBUFFER,depth)
      gl.bindRenderbuffer(gl.RENDERBUFFER,null)
    }
    gl.viewport(0,0,mw,mh)
    gl.clearBufferfv(gl.COLOR,0,index?[.28,.411,.56,0]:[.73,.644,.519,0])
    gl.clear(gl.DEPTH_BUFFER_BIT)
    gl.useProgram(geometry)
    gl.uniform1f(clipHeight,h)
    gl.uniform3fv(eye,reflected)
    gl.uniformMatrix3fv(view,false,basis.flat())
    paint(reflected,basis,h)
    gl.bindFramebuffer(gl.FRAMEBUFFER,target)
    gl.viewport(0,0,width,height)
    gl.useProgram(geometry)
    gl.uniform1f(clipHeight,-100)
    gl.uniform3fv(eye,origin)
    gl.uniformMatrix3fv(view,false,axes.flat())
    return image
  }
  return {gl,layer,camera,present,water,transparent,reflect}
}
