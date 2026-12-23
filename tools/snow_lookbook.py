"""离线样衣册。每次补拍后运行 python -X utf8 tools/snow_lookbook.py 更新索引。"""
import argparse
import csv
import json
import os
import re
from pathlib import Path
from urllib.parse import quote

GAME = Path(__file__).resolve().parents[1] / "game"
BUILDS = GAME / "builds"
DESIGN = GAME / "nobi_study/atelier/designs.gd"
SHOOT = GAME / "tests/snow_lookbook.gd"
ACTIONS = {"walk": "走路", "wave": "招手", "bow": "鞠躬", "sit": "坐下"}
FAMILIES = {20: "冬装", 21: "圣诞装", 22: "开场毛衫"}


def capture_rules():
    source = SHOOT.read_text(encoding="utf-8-sig")

    def match(pattern):
        found = re.search(pattern, source)
        if not found:
            raise ValueError("请核对 snow_lookbook.gd 的出片规则")
        return found[1]

    directory = GAME / match(r'const DIR\s*:=\s*"res://([^"]+)"')
    key = match(r'var code\s*:=\s*"([^"]+)"')
    suffix = match(r'var url\s*:=\s*code\s*\+\s*"([^"]+)"')
    actions = json.loads(match(r'states\.append_array\((\[[^]]+])\)'))
    return directory, key, suffix, [ACTIONS[name] for name in actions]


def designs():
    src = DESIGN.read_text(encoding="utf-8-sig")

    def read(name):
        # 只解析造型表的字面值，不运行 GDScript。
        raw = re.search(rf"(?ms)^const {name}\s*:=\s*(\{{.*?^\}}|\[.*?\])", src)[1]
        raw = re.sub(r'(?m)^\s*(\d+)\s*:', r'"\1":', raw)
        return json.loads(re.sub(r",\s*}", "}", raw))

    heroes, studio = read("HEROES"), read("STUDIO")
    for key, names in read("FAMILY").items():
        for hero, name in zip(heroes, names, strict=True):
            yield int(key), [hero], name, FAMILIES[int(key)], False
    for key, (name, roles, category) in read("ROWS").items():
        yield int(key), [heroes[i] for i in roles], name, category, int(key) in studio


def boards():
    """从两份来源索引核对板序、排数，只取本地四面稿。"""
    result = {}
    for batch in (1, 2):
        folder = BUILDS / f"表情包衣橱-{batch:02}"
        index = folder / "来源索引.csv"
        if not index.exists():
            continue
        positions = {}
        with index.open(encoding="utf-8-sig", newline="") as f:
            for item in csv.DictReader(f):
                if batch == 1:
                    m = re.fullmatch(r"(\d+)([上下])排", item["用途"])
                    if not m:
                        continue
                    board, row = int(m[1]), "上下".index(m[2]) + 1
                    number = 100 + (board - 1) * 2 + row
                else:
                    board, row = int(item["图板"]), int(item["排"])
                    number = 200 + board * 10 + row
                positions.setdefault(board, {})[row] = number
        for board, entries in positions.items():
            png = next((folder / "四面稿").glob(f"{board:02}-*.png"), None)
            count = max(entries)
            for row, number in entries.items():
                label = ("上下" if count == 2 else "上中下")[row - 1]
                result[number] = (png, f"第 {board:02} 板 · {label}排", row, count)
    return result


def catalog(out, rules):
    directory, key_format, suffix, actions = rules
    originals = boards()

    def url(path):
        if not path or not path.is_file() or not path.stat().st_size:
            return ""
        return quote(Path(os.path.relpath(path, out)).as_posix(), safe="/-._~")

    records = []
    for number, heroes, title, category, studio in designs():
        key = key_format % (number, "Duo" if len(heroes) > 1 else heroes[0])
        frames = [url(directory / (key + suffix % i)) for i in range(8 if studio else 8 + len(actions))]
        if number in (20, 21):
            group = "五小只转面"
            png = BUILDS / "五小只服装转面-01" / (heroes[0] + ".png")
            row, count = (1 if number == 21 else 2), 2
            caption = heroes[0] + (" · 上排" if row == 1 else " · 下排")
        elif number == 22:
            group, png, caption, row, count = "开场毛衫", None, "这款没有单独的转面稿", 1, 1
        else:
            group = "表情包衣橱 01" if number < 200 else "表情包衣橱 02"
            png, caption, row, count = originals.get(number, (None, "转面稿待补", 1, 1))
        records.append(dict(key=key, number=number, title=title, people=heroes, group=group,
                            category=category, frames=frames, ready=all(frames), board=url(png),
                            caption=caption, row=row, count=count))
    return {"looks": records, "actions": actions}


def main():
    rules = capture_rules()
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=rules[0].parent, help="index.html 的输出目录")
    args = parser.parse_args()
    out = args.output.resolve()
    if out.is_relative_to(rules[0].resolve()):
        parser.error("请把样衣页放在样衣图片目录以外")
    try:
        data = catalog(out, rules)
    except ValueError as exc:
        parser.error(f"无法建立相对路径或读取图册数据，请确认输出目录与游戏在同一盘。{exc}")
    out.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("<", r"\u003c")
    (out / "index.html").write_text(PAGE.replace("__DATA__", payload), encoding="utf-8")
    looks = data["looks"]
    print(f"共 {len(looks)} 款，已拍齐 {sum(x['ready'] for x in looks)} 款，"
          f"实拍 {sum(bool(f) for x in looks for f in x['frames'])} 张")


PAGE = r"""<!doctype html>
<html lang="zh-CN">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>雪灯街坊 · 冬日样衣册</title>
<style>
*{box-sizing:border-box} [hidden]{display:none!important}
:root{--paper:#fffdf7;--ink:#253c38;--pine:#24574d;--red:#a13640;--line:#d9dace;--muted:#66756b}
body{margin:0;background:#f6f3ea;color:var(--ink);font:15px/1.6 "Microsoft YaHei","PingFang SC",sans-serif}
header,main{width:min(1520px,96%);margin:auto}
header,.bar,.row{display:flex;align-items:center;justify-content:space-between;gap:10px}
header{padding:18px 0;border-bottom:1px solid var(--line);margin-bottom:18px}
h1,h2,h3,p{margin:0}h1,h2{font:700 clamp(22px,2vw,32px)/1.4 "Songti SC","SimSun",serif}
h1:before{content:"✻";color:var(--red);padding-right:.4em}h3{font-size:17px}
small,.hint,summary{color:var(--muted);font-size:13px}
main{display:grid;grid-template-columns:minmax(260px,22%) minmax(345px,1fr) minmax(300px,29%);gap:clamp(14px,2vw,32px);padding-bottom:28px;align-items:start}
aside,article,section{min-width:0}
aside{background:var(--paper);border:1px solid var(--line);border-radius:15px;overflow:hidden}
.filters{display:grid;grid-template-columns:1fr 1fr;gap:7px;padding:12px;border-bottom:1px dashed var(--line)}
.filters>*{min-width:0}.full{grid-column:1/-1}
input,select,button,a{color:inherit;font:inherit;font-size:14px}
input,select,button{border-radius:9px;border:1px solid var(--line);background:var(--paper);padding:7px 10px}
button,select{cursor:pointer}button:hover:not(:disabled),a:hover{color:var(--red);border-color:var(--red)}
button:disabled{color:#928d80;cursor:default;opacity:.6}
button[aria-pressed=true]{color:#fff;background:var(--pine);border-color:var(--pine)}
button[aria-pressed=true]:hover:not(:disabled){color:#fff;background:#286858}
:focus-visible{outline:3px solid #cd8535;outline-offset:-3px}
#list{overflow:auto;height:calc(100dvh - 359px);min-height:265px;scrollbar-width:thin}
#list button{display:flex;align-items:center;text-align:left;gap:10px;border:0;border-bottom:1px solid #eae6db;border-radius:0;width:100%;padding:10px 12px}
#list button[aria-current=true]{background:#e1eee5;box-shadow:inset 4px 0 var(--pine)}
#list img,.stub{width:54px;height:54px;border-radius:9px;object-fit:contain;background:#f5ead7;flex:none}
.stub{display:grid;place-items:center;font:19px Georgia;color:#92604b}
#list small{display:block;color:#516962;font-size:12px}#list em{color:var(--red);font-style:normal;font-size:12px}
#meta{color:var(--red);font-size:14px;font-weight:600;letter-spacing:.04em}
#stage{position:relative;margin:12px auto;background:#f5ead7;border-radius:18px;overflow:hidden;touch-action:pan-y;user-select:none;cursor:grab;display:grid;place-items:center}
#stage:active{cursor:grabbing}
#photo{display:block;width:100%;height:min(55dvh,610px);min-height:300px;object-fit:contain}
#stage small,#stage a{position:absolute;top:12px;background:#fffdf7ec;border-radius:9px;padding:4px 10px}
#stage small{left:12px}#stage a{right:12px}#pending{padding:52px 24px;text-align:center;color:var(--red)}
#orbit,#poses{display:flex;flex-wrap:wrap;justify-content:center;gap:6px;margin-bottom:10px}
#orbit button{flex:1;min-width:40px;padding:7px 3px;font-size:13px}
#poses button{min-width:60px}.hint{text-align:center}
#board{padding:16px;background:var(--paper);border:1px solid var(--line);border-radius:15px}
#sheet{display:block;position:relative;margin-top:14px}
#sheet img,#strip img{width:100%;display:block}#sheet:after{content:"";position:absolute;inset:var(--top) 0 auto;height:var(--h);box-shadow:inset 0 0 0 2px var(--red);border-radius:8px}
#strip{overflow:hidden;border-radius:9px;position:relative}
#strip img{position:absolute;top:0;transform:translateY(calc(-1 * var(--top)))}
#card{margin-top:12px;border:1px solid var(--line);border-radius:10px;overflow:hidden}
#board p{margin:7px 0 12px}#reset{padding:2px 8px}
#empty{padding:34px 12px}
@media(max-width:1010px){main{grid-template-columns:265px 1fr}#board{grid-column:2}aside{position:sticky;top:12px}#photo{height:min(50dvh,55vw)}}
@media(max-width:695px){main{display:flex;flex-direction:column}aside,article,#board{width:100%;position:static}header{padding:9px 0;flex-wrap:wrap;margin-bottom:8px;gap:3px}#list{height:125px;min-height:0}.filters{padding:8px;grid-template-columns:1fr 1fr}.filters input,.filters select{padding:4px;font-size:13px}.filters input{grid-column:1}.filters .bar{grid-column:2;grid-row:1}#list button{padding:5px 9px}#list img,.stub{width:48px;height:48px}#photo{min-height:200px;height:min(78vw,49dvh)}#orbit button{min-width:33px}#poses button{min-width:0;padding:6px 10px}}
</style>
<header><h1>雪灯街坊 · 冬日样衣册</h1><small id="summary"></small></header>
<main>
<aside>
<div class="filters">
<input class="full" type="search" id="query" placeholder="搜衣名、编号或角色" aria-label="搜索样衣">
<select id="people" aria-label="角色"><option value="">全部角色</option></select>
<select id="group" aria-label="参考图组"><option value="">全部图组</option></select>
<select id="category" aria-label="分类"><option value="">全部分类</option></select>
<select id="status" aria-label="进度"><option value="">全部进度</option><option value="done">已拍齐</option><option value="work">制作中</option></select>
<div class="bar full"><small id="count" aria-live="polite"></small><button id="reset">重置筛选</button></div>
</div>
<nav id="list" aria-label="款式"></nav>
</aside>
<p id="empty" hidden>没有符合条件的样衣，试试重置筛选。</p>
<article id="sample">
<div class="bar"><div><div id="meta"></div><h2 id="name" aria-live="polite"></h2></div>
<div class="row"><button id="prev" aria-label="上一款">↑</button><button id="next" aria-label="下一款">↓</button></div></div>
<div id="stage" tabindex="0" aria-label="左右拖动或使用左右方向键转身">
<img id="photo" draggable="false" alt=""><p id="pending"></p>
<small id="view" aria-live="polite"></small><a id="zoom" target="_blank" rel="noopener">看大图 ↗</a>
</div>
<div id="orbit" role="group" aria-label="转面"></div>
<div id="poses" role="group" aria-label="动作"></div>
<p id="help" class="hint"></p>
</article>
<section id="board">
<div class="bar"><h3>转面原稿</h3><a id="open" target="_blank" rel="noopener">看整板 ↗</a></div>
<p id="source"></p>
<div id="card"><div id="strip"><img id="crop" alt="当前款式原稿"></div></div>
<a id="sheet" target="_blank" rel="noopener"><img id="original" alt="原稿整板"></a>
</section>
</main>
<script>
const {looks,actions}=__DATA__;
const $=id=>document.getElementById(id), text=(id,s)=>$(id).textContent=s;
const angles=['正面','右前','朝右','右后','背面','左后','朝左','左前'];
const filters=['people','group','category'];
const total=looks.filter(l=>l.ready).length;
text('summary','共 '+looks.length+' 款　'+total+' 款已拍齐　'+(looks.length-total)+' 款制作中');
let results=[], look=looks.find(l=>l.key===location.hash.slice(1))||looks.find(l=>l.ready)||looks[0], angle=0, action=-1;
for(const field of filters){
  for(const value of new Set(looks.flatMap(l=>l[field]))) $(field).add(new Option(value,value));
}
function button(label,fn){
  const b=document.createElement('button');
  b.textContent=label;b.onclick=fn;return b;
}
function rebuild(){
  const query=$('query').value.trim().toLowerCase(), status=$('status').value;
  results=looks.filter(l=>{
    if(status && (status==='done')!==l.ready)return false;
    if(!filters.every(k=>!$(k).value||(k==='people'?l.people.includes($(k).value):l[k]===$(k).value)))return false;
    return [l.title,l.key,l.category,l.group,l.caption,...l.people].join(' ').toLowerCase().includes(query);
  });
  text('count',results.length+' 款');
  $('empty').hidden=!!results.length;
  $('sample').hidden=$('board').hidden=!results.length;
  $('list').replaceChildren();
  for(const l of results){
    const b=button('',()=>choose(l));
    const thumb=l.frames.find(Boolean);
    const icon=document.createElement(thumb?'img':'span');
    if(thumb){icon.loading='lazy';icon.alt='';icon.src=thumb}
    else{icon.className='stub';icon.textContent=l.number}
    const name=document.createElement('strong'), detail=document.createElement('small');
    name.textContent=l.title;
    detail.textContent=l.people.join(' 和 ')+' · '+l.category;
    if(!l.ready){
      const note=document.createElement('em');note.textContent='　制作中';detail.append(note);
    }
    name.append(detail);b.append(icon,name);$('list').append(b);
  }
  if(results.length)choose(results.includes(look)?look:results[0]);
}
function choose(l){
  look=l;
  if(action>=0&&l.frames.length===8)action=-1;
  const i=results.indexOf(l);
  [...$('list').children].forEach((b,k)=>b.setAttribute('aria-current',String(i===k)));
  const b=$('list').children[i], container=$('list');
  const dy=b.getBoundingClientRect().top-container.getBoundingClientRect().top;
  if(dy<0||dy+b.offsetHeight>container.clientHeight)container.scrollTop+=dy-(container.clientHeight-b.offsetHeight)/2;
  $('prev').disabled=$('next').disabled=results.length<2;
  text('meta',l.people.join(' 和 ')+' · '+l.category+'　№ '+l.number);
  text('name',l.title);
  text('source',l.group+' · '+l.caption);
  for(const id of ['open','sheet','card'])$(id).hidden=!l.board;
  if(l.board){
    $('open').href=$('sheet').href=l.board;
    $('board').style.setProperty('--top',100*(l.row-1)/l.count+'%');
    $('board').style.setProperty('--h',100/l.count+'%');
    const img=$('crop');
    const resize=()=>{if(img.naturalWidth)$('strip').style.aspectRatio=String(img.naturalWidth*l.count/img.naturalHeight)};
    img.onload=resize;
    img.src=$('original').src=l.board;
    if(img.complete)resize();
  }
  $('poses').hidden=l.frames.length===8;
  const n=l.frames.filter(Boolean).length;
  text('help',(l.ready?'':'制作中 · 已拍 '+n+' / '+l.frames.length+' 张　')+
    (l.frames.length===8?'仅展示转面　':'')+'左右拖动或按 ← → 转身，↑ ↓ 换款');
  show();
}
function show(){
  const i=action<0?angle:8+action;
  const name=action<0?angles[i]:actions[action];
  const src=look.frames[i];
  text('view',name);
  $('photo').hidden=$('zoom').hidden=!src;
  $('pending').hidden=!!src;
  if(src){
    $('photo').alt=look.title+' · '+name;
    $('photo').src=$('zoom').href=src;
  }else{
    $('photo').removeAttribute('src');
    text('pending',look.frames.some(Boolean)?'这张还在制作中，试试其他角度':'样衣制作中');
  }
  for(const [k,b] of [...$('orbit').children].entries())b.setAttribute('aria-pressed',String(i===k));
  for(const [k,b] of [...$('poses').children].entries())b.setAttribute('aria-pressed',String(action===k-1));
}
function turn(k){angle=((k%8)+8)%8;action=-1;show()}
function move(delta){
  if(results.length)choose(results[(results.indexOf(look)+results.length+delta)%results.length]);
}
angles.forEach((a,k)=>$('orbit').append(button(a,()=>turn(k))));
['站立',...actions].forEach((a,k)=>$('poses').append(button(a,()=>{action=k-1;show()})));
$('prev').onclick=()=>move(-1);
$('next').onclick=()=>move(1);
for(const k of [...filters,'status'])$(k).onchange=rebuild;
$('query').oninput=rebuild;
$('reset').onclick=()=>{for(const k of [...filters,'status','query'])$(k).value='';rebuild()};
document.addEventListener('keydown',e=>{
  if(!results.length||e.altKey||e.ctrlKey||e.metaKey||e.target.matches('input,select,textarea'))return;
  const keys={ArrowLeft:()=>turn(angle-1),ArrowRight:()=>turn(angle+1),ArrowUp:()=>move(-1),ArrowDown:()=>move(1)};
  if(Object.hasOwn(keys,e.key)){e.preventDefault();keys[e.key]()}
});
const stage=$('stage');
let drag=null;
stage.onpointerdown=e=>{
  if(e.button!==0||e.target.closest('a'))return;
  stage.setPointerCapture(e.pointerId);
  drag={id:e.pointerId,x:e.clientX,from:angle};
};
stage.onpointermove=e=>{
  if(!drag||e.pointerId!==drag.id)return;
  const steps=Math.round((e.clientX-drag.x)/Math.max(34,stage.clientWidth/9));
  if(steps||action<0)turn(drag.from+steps);
};
stage.onlostpointercapture=()=>drag=null;
$('photo').onerror=()=>{
  $('photo').hidden=$('zoom').hidden=true;
  $('pending').hidden=false;text('pending','未找到这张实拍，请检查本地样衣文件。');
};
rebuild();
</script>
</html>
"""


if __name__ == "__main__":
    main()
