// 三张表共用项目索引快照。只给仓库内 Markdown 出处加链接。
import fs from "node:fs/promises";
import assert from "node:assert/strict";
import { Workbook, SpreadsheetFile, FileBlob } from "@oai/artifact-tool";

const data = JSON.parse(await fs.readFile("data.json", "utf8"));
const book = Workbook.create({defaultFont: "Helvetica Neue"});
const specs = [
  ["项目记忆", "Memory", ["编号","模块","状态","决定与进度","原文","行号","出处摘录或复核原因"],
    [80,108,100,454,222,76,244], 4, "C"],
  ["文档待办", "Checklist", ["模块","原文勾选","文档中的事项","原文","行号"],
    [120,115,600,240,80], 3, "B"],
  ["文件目录", "ProjectFiles", ["模块","类型","仓库相对路径","大小（字节）","直接引用数"],
    [124,130,650,136,126], -1, null],
];
function link(path) {
  assert(path.endsWith(".md") && !path.includes("..") && !/[:\\"]/.test(path));
  return '=HYPERLINK("..\\..\\..\\' + path.replaceAll("/", "\\") + '","' + path.split("/").pop() + '")';
}
function units(s) {
  return Array.from(String(s)).reduce((n, c) => n + (c.charCodeAt(0) > 255 ? 15 : 8), 0);
}
for (const [i, [name, id, labels, widths, source, status]] of specs.entries()) {
  const sheet = book.worksheets.add(name);
  const rows = data[i], end = rows.length + 1, last = String.fromCharCode(64+labels.length);
  const range = sheet.getRange("A1:" + last + end);
  range.values = [labels,...rows.map(row => row.map((v,j) => j===source ? null :
    typeof v==="string" && v.startsWith("=") ? "'"+v : v))];
  const table = sheet.tables.add("A1:" + last + end, true, id);
  table.showFilterButton = true;
  table.style = "TableStyleLight9";
  range.format.font = {name:"Helvetica Neue", size:10, color:"#253E43"};
  range.format.verticalAlignment = "center";
  range.format.wrapText = true;
  range.format.rowHeight = i===2 ? 21 : 36;
  widths.forEach((w,j)=>{sheet.getCell(0,j).format.columnWidthPx=w;});
  const header = sheet.getRange("A1:" + last + "1");
  header.format.fill="#D8EDE8";
  header.format.font={name:"Helvetica Neue",size:10,bold:true,color:"#104D48"};
  header.format.rowHeight=27;
  header.format.horizontalAlignment="center";
  sheet.freezePanes.freezeRows(1);
  const numbers=sheet.getRange(i===0?"F2:F"+end:i===1?"E2:E"+end:"D2:E"+end);
  numbers.format.horizontalAlignment="right";
  numbers.setNumberFormat("#,##0");
  if (source>=0) {
    const links=sheet.getRangeByIndexes(1,source,rows.length,1);
    links.formulas=rows.map(row=>[link(row[source])]);
    links.format.font={name:"Helvetica Neue",size:10,color:"#1864A0",underline:"single"};
  }
  if (status) {
    const cells=sheet.getRange(status+"2:"+status+end);
    cells.format.horizontalAlignment="center";
    for(const [label,fill,color] of [["待复核","#FCE1DE","#962E20"],["待验证","#FFF0CD","#774B00"],
         ["待核实","#FFF0CD","#774B00"],["暂停","#EBEAF5","#504479"],["未勾选","#FFF0CD","#774B00"]]){
      cells.conditionalFormats.addCustom('='+status+'2="'+label+'"',{fill,font:{bold:true,color}});
    }
  }
  rows.forEach((row,n)=>{
    const lines=Math.max(...row.map((v,j)=>Math.ceil(units(j===source?v.split("/").pop():v)/(widths[j]-20))));
    if(i===1 || lines>(i===2?1:2)) sheet.getCell(n+1,0).format.rowHeight=Math.min(405,lines*16+18);
  });
}
book.recalculate();
const output=await SpreadsheetFile.exportXlsx(book);
await output.save("book.xlsx");
if (process.argv[2]==="check") {
  const saved=await SpreadsheetFile.importXlsx(await FileBlob.load("book.xlsx"));
  for (const [i,[name,,fields,,source]] of specs.entries()){
    const sheet=saved.worksheets.getItemAt(i);
    assert.equal(sheet.name,name);
    const matrix=sheet.getRangeByIndexes(0,0,data[i].length+1,fields.length).values;
    assert.deepEqual(matrix[0],fields);
    for(const [n,row] of data[i].entries()){
      row.forEach((v,j)=>{ if(j!==source)assert.equal(matrix[n+1][j],v); });
    }
    if(source>=0){
      const formulas=sheet.getRangeByIndexes(1,source,data[i].length,1).formulas;
      assert.deepEqual(formulas,data[i].map(r=>[link(r[source])]));
    }
    await saved.inspect({kind:"table",range:name+"!A1:E4",tableMaxRows:4,tableMaxCols:5});
    const preview=await saved.render({sheetName:name,range:i===0?"A1:G7":"A1:E7",scale:1,format:"png"});
    await fs.writeFile("../sheet"+i+".png",new Uint8Array(await preview.arrayBuffer()));
    console.log(name, data[i].length, "行核对通过");
  }
}
