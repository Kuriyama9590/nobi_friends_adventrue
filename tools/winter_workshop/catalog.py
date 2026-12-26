"""为冬日场景母版建立离线索引。只读 .blend 和原始复开报告。"""
import argparse
from html import escape
import json
from pathlib import Path


HOME = ['house_bottom', 'house_top', 'facade', 'garden', 'house_bits', 'house_linen']
LABELS = ['主宅与后院', '商店', '电玩城', '街道与市集', '街坊与远景']


def category(key):
    if key in HOME:
        return 0
    if key.startswith("shop_"):
        return 1
    if key.startswith("arcade_"):
        return 2
    if key.startswith(("background_", "buildings_")):
        return 4
    return 3


def read_json(p):
    return json.loads(p.read_text(encoding="utf8"))


def build(root):
    inventory = read_json(root/"exchange"/"inventory.json")
    files = inventory["files"]
    cards, entries = [], {}
    def order(key):
        return category(key), HOME.index(key) if key in HOME else 0, key
    parts = groups = 0
    for key in sorted(files, key=order):
        report = read_json(root/"records"/(key+".model.json"))
        check = read_json(root/"records"/(key+".check.json"))
        if check["layout"] != inventory["layout"] or check["changes"] or check["checked"] != report["parts"]:
            raise ValueError("复开记录与迁移清单不一致 " + key)
        for name in ["rooms/"+key+".blend", "preview/"+key+".png"]:
            if not (root/name).is_file():
                raise FileNotFoundError(name)
        n, g, title = report["parts"], report["units"], escape(report["title"])
        parts += n
        groups += g
        entries[key] = list(report["items"].values())
        note = {"house_linen": "展示一种被褥状态", "garden": "局部预览", "facade": "局部预览"}.get(key, "")
        cards.append(f"""<article data-key="{key}" data-group="{category(key)}">
<a class="pic" href="preview/{key}.png" title="查看{title}大图"><img loading="lazy" src="preview/{key}.png" alt="{title}预览"></a>
<section><h2>{title}</h2><p>{g:,} 组　{n:,} 个零件　{note}</p>
<a class="file" href="rooms/{key}.blend">{key}.blend</a>
<details><summary>查看分组</summary><ol></ol></details></section></article>""")
    filters = "".join(f'<button type="button" data-group="{i}" aria-pressed="false">{title}</button>' for i,title in enumerate(LABELS))
    encoded = json.dumps(entries, ensure_ascii=False, separators=(",",":")).replace("<", "\\u003c")
    page = PRELUDE + f"""
<header><p>圣诞小屋　/　BLENDER 5.2</p>
<h1>雪镇场景目录</h1>
<p>{len(files)} 份源文件　·　{groups:,} 个分组　·　{parts:,} 个静态零件</p>
<p>选择缩略图看大图。在 Blender 的「00 · 按件移动」中按组名查找。源文件都在 <a href="rooms/">rooms</a>，预览保留迁移时的外观。</p>
</header>
<nav aria-label="按场景筛选"><input id="search" aria-label="搜索场景和物件" type="search" placeholder="搜索场景、文件或物件，如 小红沙发">
<div><button type="button" data-group="all" aria-pressed="true">全部</button>{filters}</div>
<output aria-live="polite"></output></nav>
<main>{''.join(cards)}</main>
<script type="application/json" id="data">{encoded}</script>""" + SCRIPT
    (root/"index.html").write_text(page, encoding="utf8")
    print(len(cards), groups, parts)


PRELUDE = """<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>雪镇场景目录 · 圣诞小屋</title>
<style>
*{box-sizing:border-box}body{background:#f5f3ed;color:#243f3c;font:16px/1.6 system-ui,"Microsoft YaHei",sans-serif;max-width:1540px;padding:28px 4vw 56px;margin:auto}
h1,h2,p{margin:0}p,output{font-size:14px;color:#4b625f}h1{font-size:clamp(28px,3.6vw,44px);letter-spacing:1px}
header p:first-child{color:#964138;font-weight:bold;letter-spacing:.12em}a{color:#10645c;text-underline-offset:3px}
nav{padding:20px 0 12px;display:flex;align-items:center;gap:10px;flex-wrap:wrap}output{margin-left:auto}
input,button{font:inherit;font-size:15px;border:1px solid #c7cfc9;color:inherit;background:white;padding:.55em .85em;border-radius:9px}
input{width:min(100%,340px)}button{cursor:pointer;margin:3px 4px 3px 0}button[aria-pressed=true]{color:#fff;background:#24584e;border-color:#24584e}
button:hover,summary:hover{border-color:#24584e}main{display:grid;gap:18px;grid-template-columns:repeat(auto-fill,minmax(min(300px,100%),1fr));align-items:start}
article{background:#fff;min-width:0;overflow:hidden;border:1px solid #dedfd8;border-radius:15px}section{padding:14px 18px}h2{font-size:19px}
img,.pic{display:block;width:100%;aspect-ratio:16/10;object-fit:contain;background:#e8eced}
.file{display:inline-block;margin:.4em 0 .75em;font:14px/1.5 ui-monospace,monospace;overflow-wrap:anywhere}
summary{font-size:14px;cursor:pointer;padding-top:.55em;border-top:1px solid #e7ebe6}ol{max-height:220px;overflow:auto;font:14px/1.85 system-ui;margin:6px 0;padding-left:0;list-style:none}
li{border-bottom:1px solid #f0f1ef;overflow-wrap:anywhere}a:focus-visible,input:focus-visible,summary:focus-visible,button:focus-visible{outline:3px solid #b36c1a}
</style><body>"""


SCRIPT = """
<script>
const data=JSON.parse(document.querySelector('#data').textContent);
const search=document.querySelector('#search'), cards=[...document.querySelectorAll('article')];
const buttons=[...document.querySelectorAll('button')];
let group='all';
function refresh(){
  const query=search.value.trim().toLowerCase();
  let total=0;
  for(const card of cards){
    const key=card.dataset.key, rows=data[key];
    const title=card.querySelector('h2').textContent;
    const found=(title+' '+key).toLowerCase().includes(query);
    const matches=found?rows:rows.filter(([zone,name])=>(zone+' '+name).toLowerCase().includes(query));
    card.hidden=(group!=='all'&&card.dataset.group!==group)||matches.length===0;
    if(card.hidden)continue;
    total++;
    const detail=card.querySelector('details');
    detail.open=!found;
    detail.querySelector('summary').textContent=found?'查看分组':'找到 '+matches.length+' 个分组';
    const populate=()=>{
      if(!detail.open)return;
      detail.querySelector('ol').replaceChildren(...matches.map(([zone,name,n])=>{
        const li=document.createElement('li');
        li.textContent=zone+' / '+name+' · '+n+' 件';
        return li;
      }));
    };
    detail.ontoggle=populate;
    populate();
  }
  document.querySelector('output').textContent=total?'显示 '+total+' 份':'没有结果，请换个词或切回全部';
}
for(const button of buttons)button.onclick=()=>{
  group=button.dataset.group;
  for(const b of buttons)b.setAttribute('aria-pressed',String(button===b));
  refresh();
};
search.addEventListener('input',refresh);
refresh();
</script></body></html>
"""


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root", type=Path)
    build(parser.parse_args().root)
