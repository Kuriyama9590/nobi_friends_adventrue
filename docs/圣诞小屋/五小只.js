// 项目样角的离线绘制层。比例、部件变换、拓扑和五官由导出器从 Godot 取得。
const bathPairs=[[0,1],[0,2],[1,2],[3,4]]
const spaOrder=[3,0,1,2,4]
const lounge=[
  [[4.8,5.3],[6,5.3],[7.2,5.3],[5.46,6.04],[6.54,6.04]],
  [[4.74,5.12],[6,4.32],[7.26,5.12],[5.23,6.52],[6.77,6.52]]
]
function castFor(mode,pose,occupied,pair){
  const cast=[]
  if((mode===1||mode===4)&&pose)lounge[pose-1].forEach(([x,z],id)=>{
    cast.push({id,x,y:.538,z,yaw:pose===1?0:Math.atan2(6-x,5.55-z),sit:pose===2})
  })
  const index=mode===6||mode===2?0:1
  if(!occupied[index]||![0,2,3,5,6,7,8].includes(mode))return cast
  const pool=baths[index]
  seats[index].forEach(([dx,dz],j)=>{
    const id=(index?spaOrder:bathPairs[pair])[j]
    const yaw=index?[.28,.32,-.28,-.71,-1.05][j]:(j?-.33:.32)
    const immersion=[46,46,46,46,56][id]*friendsData[id].scale
    cast.push({id,x:pool.x+dx,y:pool.y-immersion,z:pool.z+dz,yaw,bathing:true})
  })
  return cast
}

async function friendsPass(gl){
  const packed=Uint8Array.from(atob(friendsBytes),s=>s.charCodeAt(0))
  const gzip=new Blob([packed]).stream().pipeThrough(new DecompressionStream('gzip'))
  const bytes=await new Response(gzip).arrayBuffer()
  const program=gl.createProgram()
  function shader(type,source){
    const s=gl.createShader(type)
    gl.shaderSource(s,'#version 300 es\nprecision highp float;precision highp int;\n'+source)
    gl.compileShader(s)
    if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw Error(gl.getShaderInfoLog(s))
    gl.attachShader(program,s)
  }
  shader(gl.VERTEX_SHADER,`
    layout(location=0) in vec3 vertex;
    layout(location=1) in vec3 normal;
    layout(location=2) in vec2 coords;
    uniform vec3 origin,eye,joint;
    uniform int feature,marking;
    uniform mat3 view,model,part;
    uniform float scale,outline;
    uniform vec2 zoom;
    out vec3 local,normal_in_model,NORMAL,viewPosition;
    out vec2 UV;
    out float height;
    void main(){
      local=vertex/128.;
      normal_in_model=normal;
      UV=coords;
      bool fold=feature==1&&marking==2;
      float width=fold?mix(outline,outline*.712,UV.x):outline;
      vec3 pos=origin+scale*model*(joint+part*(local+normal*width));
      height=pos.y;
      NORMAL=(model*transpose(inverse(part))*normal)*view;
      vec3 q=(pos-eye)*view;
      viewPosition=q;
      // 褶皱处的背面描边仅退深度，透视投影下不缩小外轮廓。
      float depth=-q.z;
      if(fold&&outline>0.){
        depth+=mix(.47*smoothstep(9.,36.,local.y),.002+.52*smoothstep(26.,57.,local.y),UV.x);
      }
      gl_Position=vec4(q.xy*zoom,(-q.z)*(1.0002-.060006/depth),-q.z);
    }`)
  // 直接沿用 fur.gdshader 的毛色分区、脸部投影、垂耳背光和笔触。
  const body=friendsFur.replace(/\bpatch\b/g,'furPatch').replace(/void fragment\(\)\s*\{/,'void main(){if(height<clipHeight)discard;')
    .replace('mat3(VIEW_MATRIX)*mat3(MODEL_MATRIX)*vec3(0.,0.,1.)','forwardAxis')
    .replace('ALBEDO=mix','vec3 ALBEDO=mix')
    .replace(/}\s*$/,'frag=outline>0.?vec4(.18,.106,.103,0.):vec4(pow(max(ALBEDO,vec3(0.)),vec3(.4545)),0.);}')
  shader(gl.FRAGMENT_SHADER,`
    in vec3 local,normal_in_model,NORMAL,viewPosition;
    in vec2 UV;
    in float height;
    uniform float clipHeight;
    uniform sampler2D lines;
    uniform vec3 coat,forwardAxis,environment_tint;
    uniform mat4 PROJECTION_MATRIX;
    uniform int marking,feature;
    uniform float outline;
    // 与 Godot 空间着色器一致：VIEW 为视图空间片元指向相机的向量，不影响 VIEW_MATRIX 标识符。
    #define VIEW (-viewPosition)
    out vec4 frag;
    `+body)
  gl.linkProgram(program)
  if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(program))
  const u={}
  for(const name of 'eye view zoom origin model scale part joint coat marking feature lines forwardAxis outline clipHeight PROJECTION_MATRIX environment_tint'.split(' '))
    u[name]=gl.getUniformLocation(program,name)
  const buffer=gl.createBuffer()
  gl.bindBuffer(gl.ARRAY_BUFFER,buffer)
  gl.bufferData(gl.ARRAY_BUFFER,bytes,gl.STATIC_DRAW)
  const meshes=friendsMeshes.map(([offset,count,size])=>{
    const vao=gl.createVertexArray()
    gl.bindVertexArray(vao)
    for(let i=0;i<3;i++){
      gl.enableVertexAttribArray(i)
      gl.vertexAttribPointer(i,i===2?2:3,gl.SHORT,i>0,16,offset+i*6)
    }
    // WebGL 要求索引缓冲与顶点缓冲独立。
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,gl.createBuffer())
    gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,new Uint16Array(bytes,offset+count*16,size),gl.STATIC_DRAW)
    gl.bindVertexArray(null)
    return {vao,size}
  })
  async function texture(png){
    const img=new Image()
    img.src='data:image/png;base64,'+png
    await img.decode()
    const tex=gl.createTexture()
    gl.activeTexture(gl.TEXTURE4)
    gl.bindTexture(gl.TEXTURE_2D,tex)
    gl.texImage2D(gl.TEXTURE_2D,0,gl.SRGB8_ALPHA8,gl.RGBA,gl.UNSIGNED_BYTE,img)
    gl.generateMipmap(gl.TEXTURE_2D)
    for(const v of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,v,gl.CLAMP_TO_EDGE)
    return tex
  }
  const faces=await Promise.all(friendsData.map(actor=>texture(actor.face)))
  const moods=await Promise.all(storyFaces.png.map(texture))
  return (cast,eye,axes,f,t,clip=-100,environmentTint)=>{
    if(!cast.length)return
    gl.useProgram(program)
    gl.uniform3fv(u.eye,eye)
    gl.uniformMatrix3fv(u.view,false,axes.flat())
    const zoomX=f*gl.drawingBufferHeight/gl.drawingBufferWidth,zoomY=f
    gl.uniform2f(u.zoom,zoomX,zoomY)
    // 此处为透视投影（w=-q.z），PROJECTION_MATRIX[3][3]=0，走真实视线夹角而非正交的 n.z。
    gl.uniformMatrix4fv(u.PROJECTION_MATRIX,false,[zoomX,0,0,0,0,zoomY,0,0,0,0,-1.0002,-1,0,0,-.060006,0])
    gl.uniform3fv(u.environment_tint,environmentTint||[1,1,1])
    gl.activeTexture(gl.TEXTURE4);gl.uniform1i(u.lines,4)
    gl.uniform1f(u.clipHeight,clip)
    gl.frontFace(clip>0?gl.CCW:gl.CW)
    for(const player of cast){
      const {id,x,y,z,yaw,bathing,sit,reach=0,face}=player
      const actor=friendsData[id],c=Math.cos(yaw),s=Math.sin(yaw)
      // 模型自带 smile，其他表情按角色查找。合影镜头为 Banban 补了眨眼和疑问。
      const expression=face&&face!=='smile'?moods[storyFaces.index[id][face]]:faces[id]
      gl.bindTexture(gl.TEXTURE_2D,expression)
      gl.uniform1i(u.marking,id)
      gl.uniform1f(u.scale,actor.scale)
      gl.uniform3f(u.origin,x,y+(bathing ? .008*Math.sin(t*1.94+id):0),z)
      gl.uniformMatrix3fv(u.model,false,[c,0,-s,0,1,0,s,0,c])
      gl.uniform3fv(u.forwardAxis,axes.map(a=>a[0]*s+a[2]*c))
      for(const [k,feature,coat,transform,name] of actor.pieces){
        const {vao,size}=meshes[k],joint=transform.slice(9),part=transform.slice(0,9)
        if(player.story){
          storyJoint(player,feature,name,joint,part)
        }else if(reach&&name.endsWith('_hand')){
          joint[1]+=22*reach
          joint[2]+=41*reach
          joint[0]*=1-.17*reach
        }
        if(!player.story&&(bathing||sit)&&name.endsWith('_hand')){
          joint[1]+=bathing?12:3
          joint[2]+=30
          joint[0]*=.935
        }
        if(!player.story&&(bathing||sit)&&name.endsWith('_foot'))joint[2]+=29
        if(!player.story&&bathing&&(feature===1||id===4)){
          const a=-.19+.027*Math.sin(t*1.9+id)
          const tilt=(v,i,base)=>{
            const y=v[i+1]-base,z=v[i+2]
            v[i+1]=base+y*Math.cos(a)-z*Math.sin(a)
            v[i+2]=y*Math.sin(a)+z*Math.cos(a)
          }
          for(let i=0;i<9;i+=3)tilt(part,i,0)
          if(id===4)tilt(joint,0,102)
        }
        gl.bindVertexArray(vao)
        gl.uniformMatrix3fv(u.part,false,part)
        gl.uniform3fv(u.joint,joint)
        gl.uniform1i(u.feature,feature)
        gl.uniform3fv(u.coat,coat)
        gl.uniform1f(u.outline,0)
        gl.drawElements(gl.TRIANGLES,size,gl.UNSIGNED_SHORT,0)
        gl.enable(gl.CULL_FACE);gl.cullFace(gl.FRONT)
        gl.uniform1f(u.outline,feature===1?2.95:feature>=5?3.1:1.77)
        gl.drawElements(gl.TRIANGLES,size,gl.UNSIGNED_SHORT,0)
        gl.disable(gl.CULL_FACE)
      }
    }
    gl.frontFace(gl.CCW);gl.cullFace(gl.BACK);gl.bindVertexArray(null)
  }
}
