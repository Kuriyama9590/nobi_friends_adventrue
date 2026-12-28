import fs from "node:fs/promises";
import assert from "node:assert/strict";
import {FileBlob, SpreadsheetFile, Workbook} from "@oai/artifact-tool";

const job = JSON.parse(await fs.readFile("job.json","utf8"));
const open = async path => SpreadsheetFile.importXlsx(await FileBlob.load(path));
let wb = job.existing ? await open("input.xlsx") : Workbook.create({defaultFont:"Helvetica Neue"});
if(job.existing){
  // 有的编辑器把本地图片链接复制为无效的 http 地址，还给公式多加一个等号。
  const proto=wb.toProto();
  let repaired=false;
  for(const tab of proto.sheets)for(const row of tab.rows)for(const cell of row.cells){
    if(cell.value==null&&!cell.formula&&!cell.paragraphs?.length){
      delete cell.dataType;
      repaired=true;
    }
    if(/^=?HYPERLINK\("(?:\.\\)?审查截图\\[^"]+","查看原图"\)$/i.test(cell.formula)){
      cell.formula=cell.formula.replace(/^=/,"").replace('("审查截图','(".\\审查截图');
      delete cell.hyperlink;
      repaired=true;
    }
    if(job.photos.some(p=>p.cell===cell.address&&p.sheet===proto.sheets.indexOf(tab)+1)){
      delete cell.valueMetadataIndex;
      repaired=true;
    }
  }
  if(job.photos.length && proto.metadata?.metadataTypes?.every(m=>m.name==="XLRICHVALUE")
      && !proto.sheets.some(t=>t.rows.some(r=>r.cells.some(c=>c.valueMetadataIndex!=null)))){
    delete proto.metadata;
  }
  if(repaired)wb=Workbook.load(proto);
}
const title = "工作与审查";
const columns = ["编号","记录日期","做了什么","截图","你的结论","你的意见","Codex 跟进"];
const sheet = job.existing ? wb.worksheets.getItem(title) : wb.worksheets.add(title);
const font = {name:"Helvetica Neue",size:10,color:"#203D42"};
const options = ["通过","需要修改","想讨论","先放一放"];
const literal = text => text.startsWith("=") ? "'"+text : text;
// 部分编辑器把图片作为扩展单元格保存。用同一份原图生成缩略图和本机链接。
function sizeOf(bytes) {
  if(bytes.toString("ascii",1,4)==="PNG")return [bytes.readUInt32BE(16),bytes.readUInt32BE(20)];
  assert.equal(bytes.readUInt16BE(0),0xffd8);
  let pos=2;
  while(pos+9<bytes.length && bytes[pos]===255){
    const marker=bytes[pos+1];
    if([192,193,194,195].includes(marker))return [bytes.readUInt16BE(pos+7),bytes.readUInt16BE(pos+5)];
    pos+=2+bytes.readUInt16BE(pos+2);
  }
  throw Error("未识别图片尺寸，已保留原表");
}
async function keepPhotos(tab,number){
  for(const {sheet:n,cell,file} of job.photos.filter(p=>p.sheet===number)){
    const row=Number(cell.slice(1))-1, col=n===2?3:2;
    const dest=tab.getCell(row,col);
    if(job.action==="read"){
      dest.values=[["单元格图片 "+file]];
      continue;
    }
    const bytes=await fs.readFile(file);
    const [w,h]=sizeOf(bytes), scale=Math.min(196/w,100/h);
    const widthPx=Math.round(w*scale),heightPx=Math.round(h*scale);
    tab.images.add({blob:bytes,contentType:file.endsWith(".png")?"image/png":"image/jpeg",
      anchor:{from:{row,col,colOffsetPx:8,rowOffsetPx:5},extent:{widthPx,heightPx}}});
    dest.formulas=[['=HYPERLINK(".\\审查截图\\'+file+'","查看原图")']];
    dest.format.font={...font,color:"#1365A0",underline:"single"};
    dest.format.rowHeight=108;
    dest.format.verticalAlignment="bottom";
    dest.format.horizontalAlignment="center";
  }
}
const ticketTitle = "我要提工单";
const fields = ["工单号","你想改什么？只填这列就行","急不急（选填）","截图文件名或补充（选填）","处理进度","Codex 回复"];
let tickets = wb.worksheets.items.find(s=>s.name===ticketTitle);
const createTickets = !tickets;
if(createTickets && job.action!=="read"){
  tickets=wb.worksheets.add(ticketTitle);
  tickets.tabColor="#DE961A";
  tickets.freezePanes.freezeRows(1);
  tickets.getRange("A1:F1").values=[fields];
  [94,356,148,230,126,310].forEach((w,j)=>{tickets.getCell(0,j).format.columnWidthPx=w;});
}
await keepPhotos(tickets,2);
const requests = createTickets ? [fields] : tickets.getUsedRange(true).values;
assert.deepEqual(requests[0],fields,"请保留工单页表头");
const feedbackTitle="玩家反馈";
const labels=["反馈号","玩家原话（只填这里就行）","截图或补充（选填）","整理后的需求","你的决定","合并到哪张工单","处理结果"];
let feedback=wb.worksheets.items.find(s=>s.name===feedbackTitle);
const isNew=!feedback;
if(isNew&&job.action!=="read"){
  feedback=wb.worksheets.add(feedbackTitle);
  feedback.tabColor="#188573";
  feedback.freezePanes.freezeRows(1);
  feedback.getRange("A1:G1").values=[labels];
  [92,300,220,272,150,156,180].forEach((w,j)=>{feedback.getCell(0,j).format.columnWidthPx=w;});
}
await keepPhotos(feedback,3);
const notes=isNew?[labels]:feedback.getUsedRange(true).values;
assert.deepEqual(notes[0],labels,"请保留玩家反馈页表头");
const filled=v=>String(v??"").trim()!=="";
const occupied=r=>r.slice(1).some(filled);
const pending=notes.slice(1).filter(r=>r[4]==="转成工单"&&!r[6]);
if(job.action==="sync-feedback"){
  assert(!isNew && !createTickets,"请保留本机原表及全部工作页");
  let changed=0;
  for(const {id,quote,extra} of job.records){
    const i=notes.findIndex(r=>r[0]===id);
    assert(i>0 && notes.filter(r=>r[0]===id).length===1,"反馈号缺失或重复");
    const pairs=[[1,quote],[2,extra]].filter(([j,v])=>filled(v)&&notes[i][j]!==v);
    if(pairs.some(([j])=>notes[i][j]!=null && notes[i][j]!=="" ||
        feedback.getCell(i,j).formulas[0][0] || job.photos.some(p=>p.sheet===3&&p.cell==="C"+(i+1)&&j===2))){
      console.log(id,"内容冲突，整行保留待核对");
      continue;
    }
    for(const [j,v] of pairs){
      const cell=feedback.getCell(i,j);
      cell.setNumberFormat("@");
      cell.values=[[literal(v)]];
      assert(!cell.formulas[0][0],"不接受公式");
      notes[i][j]=v;
      changed++;
    }
    if(pairs.length)console.log(id,"补入",pairs.length,"格");
  }
  if(!changed){
    await fs.writeFile("unchanged","");
    console.log("没有可补入的空格，原件未改");
    process.exit(0);
  }
  job.records=[];
}
if(job.action!=="read"){
  const codes=notes.slice(1).map(r=>r[0]);
  assert(codes.every(id=>/^P\d+$/.test(id))&&new Set(codes).size===codes.length,"请保留唯一的反馈号");
  if(job.action!=="sync-feedback"&&notes.slice(1).filter(r=>!occupied(r)).length<5){
    const start=notes.length+1,end=start+29;
    const max=Math.max(0,...codes.map(k=>Number(k.slice(1))));
    const blank=Array.from({length:30},(_,j)=>["P"+String(max+j+1).padStart(3,"0"),null,null,null,null,null,null]);
    notes.push(...blank);
    const range=feedback.getRange("A"+start+":G"+end);
    range.values=blank;
    range.format.font=font;
    range.format.verticalAlignment="center";
    range.format.wrapText=true;
    range.format.rowHeight=66;
    range.format.fill="#F0F8F6";
    feedback.getRange("A"+start+":A"+end).format.font={...font,bold:true,color:"#14695C"};
    feedback.getRange("B"+start+":B"+end).format.fill="#FFEFBD";
    for(const c of ["C","E","F"])feedback.getRange(c+start+":"+c+end).format.fill="#FFFAEB";
    for(const c of ["A","E","F"])feedback.getRange(c+start+":"+c+end).format.horizontalAlignment="center";
    feedback.getRange("E"+start+":E"+end).dataValidation={rule:{type:"list",values:["先记录","需要补问","转成工单","合并到已有工单","暂不做"]}};
    if(isNew){
      const table=feedback.tables.add("A1:G"+end,true,"PlayerFeedback");
      table.style="TableStyleLight9";
      table.showFilterButton=true;
      const head=feedback.getRange("A1:G1");
      head.format.fill="#D6EBE6";
      head.format.font={...font,bold:true,color:"#104B43"};
      head.format.rowHeight=32;
      head.format.verticalAlignment="center";
      head.format.horizontalAlignment="center";
      for(const address of ["B1:C1","E1:F1"])feedback.getRange(address).format.fill="#F8D58A";
    }else feedback.tables.items[0].resize("A1:G"+end);
  }
}
const hasInput=r=>r.slice(1,4).some(v=>String(v??"").trim()!=="");
if(job.action!=="read"){
  const keys=requests.slice(1).map(r=>r[0]);
  assert(keys.every(k=>/^T\d+$/.test(k))&&new Set(keys).size===keys.length,"请保留唯一的工单号");
  const available=requests.slice(1).filter(r=>!hasInput(r)&&!r[4]&&!r[5]).length;
  const needed=job.action==="process"?pending.length:0;
  if(job.action!=="sync-feedback"&&available<needed+5){
    const start=requests.length+1, count=Math.max(30,needed+5-available), end=start+count-1;
    const max=Math.max(0,...keys.map(k=>Number(k.slice(1))));
    const blank=Array.from({length:count},(_,j)=>["T"+String(max+j+1).padStart(3,"0"),null,null,null,null,null]);
    requests.push(...blank);
    const range=tickets.getRange("A"+start+":F"+end);
    range.values=blank;
    range.format.font=font;
    range.format.wrapText=true;
    range.format.verticalAlignment="center";
    range.format.rowHeight=55;
    range.format.fill="#F4FAF8";
    tickets.getRange("B"+start+":D"+end).format.fill="#FFFAEB";
    tickets.getRange("B"+start+":B"+end).format.fill="#FFEFBD";
    tickets.getRange("A"+start+":A"+end).format.font={...font,bold:true,color:"#14695C"};
    for(const col of ["A","C","E"]) tickets.getRange(col+start+":"+col+end).format.horizontalAlignment="center";
    tickets.getRange("C"+start+":C"+end).dataValidation={rule:{type:"list",values:["很急","正常","不着急"]}};
    if(createTickets){
      const table=tickets.tables.add("A1:F"+end,true,"UserTickets");
      table.style="TableStyleLight9";
      table.showFilterButton=true;
      const head=tickets.getRange("A1:F1");
      head.format.fill="#D6EBE6";
      head.format.font={...font,bold:true,color:"#104B43"};
      head.format.rowHeight=32;
      head.format.horizontalAlignment="center";
      head.format.verticalAlignment="center";
      tickets.getRange("B1:D1").format.fill="#F8D58A";
    }else tickets.tables.items[0].resize("A1:F"+end);
  }
}
if (!job.existing) {
  sheet.getRange("A1:G1").values = [columns];
  [76,111,245,292,115,236,206].forEach((px,i)=>sheet.getCell(0,i).format.columnWidthPx=px);
  sheet.freezePanes.freezeRows(1);
}
const rows = sheet.getUsedRange(true).values;
assert.deepEqual(rows[0],columns);
if(job.action==="read"){
  const entries=notes.slice(1).filter(occupied);
  for(const [id,quote,extra,summary,decision,merge,result] of entries){
    console.log(JSON.stringify({反馈:id,玩家原话:quote,补充:extra,整理:summary,决定:decision,合并:merge,结果:result}));
  }
  console.log(entries.length,"条玩家反馈");
  const active=requests.slice(1).filter(r=>hasInput(r)||r[4]||r[5]);
  for(const [id,request,priority,extra,status,reply] of active){
    console.log(JSON.stringify({工单:id,内容:request,缓急:priority,补充:extra,进度:status||"待接手",回复:reply}));
  }
  console.log(createTickets?"未建工单页":active.length+" 条工单");
  let count=0;
  for(const [id,,work,,choice,comment,follow] of rows.slice(1)){
    if(choice||comment){
      console.log(JSON.stringify({编号:id,工作:work,结论:choice,意见:comment,跟进:follow}));
      count++;
    }
  }
  console.log(rows.length-1,"条工作，",count,"条已填写意见或结论");
  process.exit(0);
}
const before=rows.length;
if(job.action==="process"){
  const existing=new Set(requests.slice(1).filter(r=>filled(r[1])).map(r=>r[0]));
  for(let i=1;i<notes.length;i++){
    const [id,quote,,summary,decision,merge,result]=notes[i];
    if(result||!["转成工单","合并到已有工单"].includes(decision))continue;
    if(!filled(quote)||!filled(summary)){
      console.log(id,"请先保留玩家原话并整理需求，暂不转单");
      continue;
    }
    const combine=decision==="合并到已有工单";
    const target=String(merge??"").trim().toUpperCase();
    if(combine?!existing.has(target):!!target){
      console.log(id,"请核对合并目标，暂不处理");
      continue;
    }
    const row=requests.findIndex((r,j)=>j>0&&(combine?r[0]===target:!occupied(r)));
    assert(row>0,"没有空白工单");
    const ticket=requests[row];
    if(!combine){
      ticket[1]=String(summary);
      tickets.getCell(row,1).values=[[literal(ticket[1])]];
    }
    const reference="玩家反馈 "+id;
    if(combine){
      ticket[5]=[ticket[5],reference+"  "+summary].filter(Boolean).join("\n");
      tickets.getCell(row,5).values=[[ticket[5]]];
    }else{
      ticket[3]=reference;
      tickets.getCell(row,3).values=[[reference]];
    }
    notes[i][6]=(combine?"已合并到 ":"已转为 ")+ticket[0];
    feedback.getCell(i,6).values=[[notes[i][6]]];
    console.log(id,notes[i][6]);
  }
}
const ids=new Set(rows.slice(1).map(r=>r[0]));
assert(ids.size===before-1&&!ids.has(null),"编号为空或重复，未写入");
for(const item of job.records){
  const {id,date}=item;
  if(job.action==="draft"){
    const i=notes.findIndex(r=>r[0]===id);
    assert(i>0&&filled(notes[i][1])&&!notes[i][6]&&filled(item.summary),"请检查玩家原话、处理结果和整理内容");
    notes[i][3]=item.summary;
    feedback.getCell(i,3).values=[[literal(item.summary)]];
    continue;
  }
  if(job.action==="ticket"){
    const i=requests.findIndex(r=>r[0]===id);
    assert(i>0&&hasInput(requests[i]),"未找到对应的已填写工单");
    const text=[requests[i][5],date+"  "+item.reply].filter(Boolean).join("\n");
    requests[i][4]=item.status;
    requests[i][5]=text;
    tickets.getCell(i,4).values=[[item.status]];
    tickets.getCell(i,5).values=[[text]];
    tickets.getCell(i,5).format.rowHeight=Math.min(405,Math.max(requests[i][3]==="查看原图"?108:55,18*text.split("\n").reduce(
      (n,s)=>n+Math.max(1,Math.ceil(s.length/19)),0)+12));
    continue;
  }
  if(job.action==="reply"){
    const i=rows.findIndex(row=>row[0]===id);
    assert(i>0,"没有找到相应编号");
    const text=[rows[i][6],date+"  "+item.reply].filter(Boolean).join("\n");
    sheet.getCell(i,6).values=[[literal(text)]];
    rows[i][6]=text;
    continue;
  }
  assert(!ids.has(id),"编号重复");
  ids.add(id);
  const i=rows.length, num=i+1;
  const serial=Date.parse(date+"T00:00:00Z")/86400000+25569;
  assert(Number.isFinite(serial));
  const row=[id,serial,literal(item.work),null,null,null,null];
  rows.push(row);
  const range=sheet.getRange("A"+num+":G"+num);
  range.values=[row];
  range.format.font=font;
  range.format.verticalAlignment="center";
  range.format.wrapText=true;
  range.format.rowHeight=133;
  range.format.fill=i%2?"#FFFFFF":"#F4F9F8";
  sheet.getRange("A"+num+":B"+num).format.horizontalAlignment="center";
  sheet.getCell(i,1).setNumberFormat("yyyy-mm-dd");
  sheet.getCell(i,0).format.font={...font,bold:true,color:"#07685F"};
  const input=sheet.getRange("E"+num+":F"+num);
  input.format.fill=i%2?"#FFF5D9":"#FFF0C3";
  sheet.getCell(i,4).format.horizontalAlignment="center";
  sheet.getCell(i,4).dataValidation={rule:{type:"list",values:options}};
  if(item.image){
    const png=await fs.readFile(id+".png");
    assert.equal(png.toString("ascii",1,4),"PNG");
    const w=png.readUInt32BE(16),h=png.readUInt32BE(20);
    const ratio=Math.min(267/w,143/h);
    const widthPx=Math.round(w*ratio),heightPx=Math.round(h*ratio);
    sheet.images.add({blob:png,contentType:"image/png",anchor:{
      from:{row:i,col:3,rowOffsetPx:Math.round((152-heightPx)/2),colOffsetPx:Math.round((285-widthPx)/2)},
      extent:{widthPx,heightPx}}});
    const cell=sheet.getCell(i,3);
    cell.formulas=[['=HYPERLINK(".\\审查截图\\'+id+'.png","查看原图")']];
    cell.format.font={...font,color:"#1365A0",underline:"single"};
    cell.format.horizontalAlignment="center";
    cell.format.verticalAlignment="bottom";
  }
}
if(!job.existing){
  const table=sheet.tables.add("A1:G"+rows.length,true,"ReviewLog");
  table.style="TableStyleLight9";
  table.showFilterButton=true;
  const head=sheet.getRange("A1:G1");
  head.format.fill="#D6EBE6";
  head.format.font={...font,bold:true,color:"#104B43"};
  head.format.rowHeight=29;
  head.format.horizontalAlignment="center";
  head.format.verticalAlignment="center";
  sheet.getRange("E1:F1").format.fill="#F7D78D";
} else if(before!==rows.length){
  sheet.tables.items[0].resize("A1:G"+rows.length);
}
wb.recalculate();
for(let i=1;i<requests.length;i++){
  if(tickets.getCell(i,3).formulas[0][0])requests[i][3]=tickets.getCell(i,3).values[0][0];
}
for(let i=1;i<notes.length;i++){
  if(feedback.getCell(i,2).formulas[0][0])notes[i][2]=feedback.getCell(i,2).values[0][0];
}
await (await SpreadsheetFile.exportXlsx(wb)).save("out.xlsx");
const saved=await open("out.xlsx");
const savedTickets=saved.worksheets.getItem(ticketTitle);
assert.deepEqual(saved.worksheets.getItem(feedbackTitle).getUsedRange(true).values,notes,"玩家反馈与原表不符");
await saved.inspect({kind:"table",range:feedbackTitle+"!A1:G5",tableMaxRows:5,tableMaxCols:7});
assert.deepEqual(savedTickets.getUsedRange(true).values,requests,"工单内容不一致，未替换原表");
await saved.inspect({kind:"table",range:ticketTitle+"!A1:F5",tableMaxRows:5,tableMaxCols:6});
const log=saved.worksheets.getItem(title);
const matrix=log.getUsedRange(true).values;
assert.equal(matrix.length,rows.length);
for(const [n,row] of rows.entries()){
  for(const j of [0,1,2,4,5,6])assert.deepEqual(matrix[n][j],row[j],"行 "+(n+1)+" 列 "+(j+1)+" 内容不一致");
}
assert.deepEqual(log.getRange("D1:D"+rows.length).formulas,sheet.getRange("D1:D"+rows.length).formulas);
await saved.inspect({kind:"table",range:title+"!A1:G5",tableMaxRows:5,tableMaxCols:7});
if(job.preview){
  const sample=await saved.render({sheetName:feedbackTitle,range:"A1:G6",scale:1,format:"png"});
  await fs.writeFile("../feedback-preview.png",new Uint8Array(await sample.arrayBuffer()));
  const ticketPreview=await saved.render({sheetName:ticketTitle,range:"A1:F6",scale:1,format:"png"});
  await fs.writeFile("../ticket-preview.png",new Uint8Array(await ticketPreview.arrayBuffer()));
  const preview=await saved.render({sheetName:title,range:"A1:G"+rows.length,scale:1,format:"png"});
  await fs.writeFile("../review-preview.png",new Uint8Array(await preview.arrayBuffer()));
}
console.log("已核对",rows.length-1,"行记录");
