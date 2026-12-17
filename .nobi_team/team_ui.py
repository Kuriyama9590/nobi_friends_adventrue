"""工作台成员、工作负荷和独立会话。统计只使用本机真实派单。"""
import sys
import time
from collections import defaultdict
from datetime import datetime
from PySide6.QtCore import Qt, QSignalBlocker
from PySide6.QtWidgets import QFrame, QCheckBox, QSizePolicy, QPlainTextEdit
import bridge
import core

if hasattr(sys.modules["__main__"], "MainWindow"):
    ui=sys.modules["__main__"]
else:
    import gui as ui


def choice(options, width=134):
    box=ui.WorkerChoice()
    for text,value in options:
        box.addItem(text,value)
    box.setFixedHeight(36)
    box.setFixedWidth(width)
    box.setMinimumContentsLength(3)
    return box


def stats(tasks, start, now):
    """用时间区间并集合并同一人的重叠任务，累计用时则按请求分别求和。"""
    rows=[t for t in tasks if t["source"]=="pi"]
    resumed={t["parent"] for t in rows if t["started"] and t["parent"]}
    spans=[]
    done=rejected=rework=live=waiting=review=0
    for t in rows:
        state=t["status"]
        live+=state in ui.ACTIVE
        waiting+=state=="queued"
        review+=state=="review"
        if start<=t["updated"]<=now:
            done+=state=="done"
            rejected+=state=="rejected"
            rework+=state=="rejected" and t["id"] in resumed
        if t["started"]:
            a,b=max(start,t["started"]),min(now,t["finished"] or now)
            if b>a:
                spans.append((a,b))
    right=start
    busy=0
    for a,b in sorted(spans):
        busy+=max(0,b-max(a,right))
        right=max(b,right)
    count=done+rejected
    return dict(live=live,waiting=waiting,review=review,busy=busy,load=busy/max(.001,now-start),
                seconds=sum(b-a for a,b in spans),count=count,done=done,rejected=rejected,
                passed=f"{done/count:.1%}" if count else "—",rework=rework,
                rate=f"{rework/count:.1%}" if count else "—")


def duration(seconds):
    t=round(seconds)
    if t>=3600: return f"{t//3600}时{t%3600//60}分"
    if t>=60: return f"{t//60}分{t%60}秒"
    return f"{t}秒"


def sessions(tasks):
    # 续派可以从同一轮分出多条支线，展示整组，并为每项保留实际的父任务。
    index={t["id"]:t for t in tasks if t["source"]=="pi"}
    roots={}
    chains=defaultdict(list)
    for row in index.values():
        current=row
        seen=set()
        while current["parent"] in index and current["id"] not in roots and current["id"] not in seen:
            seen.add(current["id"])
            parent=index[current["parent"]]
            if parent["worker"]!=row["worker"]: break
            current=parent
        root=roots.get(current["id"],current["id"])
        for tid in seen|{row["id"]}: roots[tid]=root
        chains[root].append(row)
    for chain in chains.values(): chain.sort(key=lambda t:t["created"])
    return sorted(chains.items(), key=lambda pair:max(t["updated"] for t in pair[1]),reverse=True)


class Members(QFrame):
    def __init__(self,owner):
        super().__init__()
        self.owner=owner
        self.signature=None
        outer=ui.layout(self,vertical=True,margin=19,gap=14)
        head=ui.layout()
        outer.addLayout(head)
        head.addWidget(ui.label("成员管理",22,ui.INK,True),1)
        self.period=choice([("近 1 小时",3600),("近 24 小时",86400),("今天",0),("近 7 天",604800)],126)
        self.period.setCurrentIndex(1)
        head.addWidget(self.period)
        self.hire=ui.button("新增成员",self.edit,"main","plus",38)
        head.addWidget(self.hire)
        stats_row=ui.layout(gap=8)
        outer.addLayout(stats_row)
        self.values=[]
        for caption in ("当前并发","平均并发","通过率","返工率"):
            tile,box=ui.panel("paper",vertical=True,margin=(12,10,12,10),gap=3)
            box.addWidget(ui.label(caption,12,ui.MUTED))
            value=ui.Line(20,ui.INK,True)
            box.addWidget(value)
            self.values.append(value)
            stats_row.addWidget(tile,1)
        bar=ui.layout()
        outer.addLayout(bar)
        self.scope=choice([("在岗成员",True),("已解聘",False),("全部成员",None)],132)
        bar.addWidget(self.scope)
        self.search=ui.field(hint="搜索成员、编号或职责")
        bar.addWidget(self.search,1)
        self.pending=ui.label("",12,ui.MUTED)
        bar.addWidget(self.pending)
        block,self.list=ui.panel(vertical=True,margin=(0,0,5,0),gap=9)
        self.scroll=ui.scroll(block)
        outer.addWidget(self.scroll,1)
        outer.addWidget(ui.label("仅统计本机模型任务。忙碌占比按所选时段计算，同一成员并行用时只计一次。通过率与返工率以期间已复核任务为分母，返工只计退回后已开始续派的任务。",12,ui.MUTED,wrap=True))
        for combo in (self.scope,self.period): combo.currentIndexChanged.connect(self.invalidate)
        self.search.textChanged.connect(self.invalidate)

    def invalidate(self,*_):
        self.signature=None
        self.refresh()

    def refresh(self):
        data=self.owner.data
        if not data: return
        now=time.time()
        period=self.period.currentData()
        start=now-period if period else datetime.fromtimestamp(now).replace(hour=0,minute=0,second=0,microsecond=0).timestamp()
        total=stats(data["tasks"],start,now)
        for value,text in zip(self.values,[f"{total['live']} / {data['limit']}",f"{total['seconds']/max(.001,now-start):.2f}",total["passed"],total["rate"]]):
            value.put(text)
        self.pending.setText(f"排队 {total['waiting']}   待复核 {total['review']}   已复核 {total['count']}")
        needle=self.search.text().strip().casefold()
        current=self.scope.currentData()
        items=[w for w in data["workers"] if (current is None or w["active"]==current)
                and needle in " ".join([w["name"],w["id"],w["description"],w["model"]]).casefold()]
        key=[items,ui.is_dark()]
        if self.signature!=key:
            self.signature=key
            ui.clear(self.list)
            self.cards={}
            if not items:
                self.list.addWidget(ui.label("没有匹配的成员",14,ui.MUTED))
            for member in items: self.card(member)
            self.list.addStretch()
        groups=defaultdict(list)
        for t in data["tasks"]: groups[t["worker"]].append(t)
        for member in items:
            stat=stats(groups[member["id"]],start,now)
            line,progress=self.cards[member["id"]]
            line.put(f"忙碌 {stat['load']:.1%}  ·  {duration(stat['busy'])}      通过 {stat['done']}    退回 {stat['rejected']}    返工 {stat['rework']}（{stat['rate']}）")
            progress.setText("已解聘" if not member["active"] else
                             f"执行 {stat['live']}    排队 {stat['waiting']}    待复核 {stat['review']}")

    def card(self,w):
        key=w["id"]
        tile,box=ui.panel("paper",vertical=True,margin=(13,10,13,11),gap=4)
        self.list.addWidget(tile)
        row=ui.layout(gap=8)
        box.addLayout(row)
        row.addWidget(ui.symbol("avatar", list(self.owner.workers).index(key),29))
        name=ui.Line(15,ui.INK,True)
        name.put(w["name"]+"   ·   "+key)
        row.addWidget(name,1)
        state=ui.label("",12,ui.ACCENT)
        row.addWidget(state)
        if w["active"]:
            row.addWidget(ui.button("编辑",lambda:self.edit(w),"link",height=28))
        row.addWidget(ui.button("解聘" if w["active"] else "恢复",lambda:self.toggle(w),"link",height=28))
        role=ui.Line(13,"subtle")
        role.put(w["description"]+"   ·   "+w["model"]+("" if w["ready"] else "（未配置）"))
        box.addWidget(role)
        line=ui.Line(12,ui.MUTED)
        box.addWidget(line)
        self.cards[key]=(line,state)

    def edit(self,member=None):
        m=member or {}
        form=ui.Form(self.owner,"编辑成员" if member else "新增成员",
                     "成员名称和职责将随任务发送。请勿填写密钥或私人信息。")
        name=form.add("成员名称",ui.field(m.get("name",""),"例如　地形设计"))
        code=form.add("成员编号",ui.field(m.get("id",""),"如 terrain，使用小写字母、数字、短横线或下划线"))
        model=form.add("模型",choice([("DeepSeek V4.1 Flash",core.DS),("GLM-5.4",core.GLM),("GLM-5.3-Flash",core.FLASH)],300))
        if member:
            code.setReadOnly(True)
            model.setCurrentIndex(model.findData(m["model"]))
            model.setEnabled(False)
        job=form.add("岗位职责",ui.editor("具体分工与负责的交付物，最多 400 字符"))
        job.setPlainText(m.get("description",""))
        job.setFixedHeight(94)
        tip=form.hint("")
        def explain():
            provider=core.provider_for_model(model.currentData())
            status="已配置" if self.owner.data["keys"][provider] else "未配置，派单前需在连接设置中配置"
            tip.setText(ui.PROVIDERS[provider]+"  ·  "+status+"。编号与模型固定。更换模型或交给新人时请另建成员，单独管理历史经验。")
        model.currentIndexChanged.connect(explain)
        explain()
        def save():
            if member:
                core.edit_member(m["id"],name.text(),job.toPlainText())
            else:
                core.hire(code.text().strip(),name.text(),model.currentData(),job.toPlainText())
        if form.run("保存修改" if member else "确认新增",save,635):
            self.scope.setCurrentIndex(0)
            self.search.clear()
            self.owner.refresh()
            if not member:
                ui.QTimer.singleShot(0,lambda:self.scroll.verticalScrollBar().setValue(self.scroll.verticalScrollBar().maximum()))

    def toggle(self,w):
        action="解聘" if w["active"] else "恢复"
        form=ui.Form(self.owner,action+"成员",f"{w['name']}   ·   {w['id']}")
        form.hint("解聘后停止派单，保留会话、用量和经验，之后可恢复。请先交接未完事项并完成复核。" if w["active"] else "恢复后可继续派单，保留原编号、模型和成员经验。")
        if form.run("确认"+action,lambda:core.set_active(w["id"],not w["active"]),280,"danger" if w["active"] else "main"):
            if not w["active"]:
                self.scope.setCurrentIndex(0)
            self.owner.refresh()


class Sessions(QFrame):
    def __init__(self, owner):
        super().__init__()
        self.owner=owner
        self.key=None
        self.last_query=None
        self.record=None
        self.signature=None
        outer=ui.layout(self,vertical=True,margin=18,gap=12)
        head=ui.layout()
        outer.addLayout(head)
        head.addWidget(ui.label("会话管理",22,ui.INK,True),1)
        self.new=ui.button("新会话",self.start,"main","plus",38)
        head.addWidget(self.new)
        filters=ui.layout()
        outer.addLayout(filters)
        self.member=choice([("全部成员","")],155)
        filters.addWidget(self.member)
        self.search=ui.field(hint="搜索任务、编号或成员")
        filters.addWidget(self.search,1)
        self.count=ui.label("",12,ui.MUTED)
        filters.addWidget(self.count)
        body=ui.layout(gap=12)
        outer.addLayout(body,1)
        content,self.list=ui.panel(vertical=True,margin=(0,0,4,0))
        self.scroller=ui.scroll(content)
        body.addWidget(self.scroller,34)
        frame,info=ui.panel("paper",vertical=True,margin=14,gap=10)
        body.addWidget(frame,66)
        self.title=ui.Line(16,ui.INK,True)
        info.addWidget(self.title)
        self.round=choice([],130)
        self.round.setMinimumWidth(0)
        self.round.setMaximumWidth(16777215)
        self.round.setSizePolicy(QSizePolicy.Ignored,QSizePolicy.Fixed)
        info.addWidget(self.round)
        self.input_meter=ui.label("",13,ui.ACCENT,True,wrap=True)
        info.addWidget(self.input_meter)
        self.reader=QPlainTextEdit()
        self.reader.setReadOnly(True)
        self.reader.setObjectName("reader")
        info.addWidget(self.reader,1)
        self.controls=ui.layout(gap=6)
        info.addLayout(self.controls)
        self.inspect=ui.button("看任务",lambda:owner.open_record(self.record["id"]),"link",height=34)
        self.handoff=ui.button("换人交接",lambda:owner.dispatch(handoff=self.record),height=34)
        self.follow=ui.button("续派",lambda:owner.dispatch(self.record),"main",height=34)
        self.controls.addWidget(self.inspect)
        self.controls.addStretch()
        self.controls.addWidget(self.handoff)
        self.controls.addWidget(self.follow)
        outer.addWidget(ui.label("仅列模型会话。占用按本轮上报输入量与本地配置的上下文窗口估算。每次请求独立执行，累计用量不代表本轮上下文。",12,ui.MUTED,wrap=True))
        self.member.currentIndexChanged.connect(self.invalidate)
        self.search.textChanged.connect(self.invalidate)
        self.round.currentIndexChanged.connect(self.select_round)

    def start(self):
        key=self.member.currentData()
        self.owner.dispatch(worker=key if key and self.owner.workers[key]["active"] else "")

    def invalidate(self,*_):
        self.signature=None
        self.refresh()

    def refresh(self):
        data=self.owner.data
        if not data or data is self.signature: return
        self.signature=data
        self.new.setEnabled(any(w["active"] for w in data["workers"]))
        worker=self.member.currentData()
        with QSignalBlocker(self.member):
            self.member.clear()
            self.member.addItem("全部成员","")
            for key,m in self.owner.workers.items():
                self.member.addItem(m["name"]+("" if m["active"] else "（已解聘）"),key)
            self.member.setCurrentIndex(max(0,self.member.findData(worker)))
        needle=self.search.text().strip().casefold()
        chains=sessions(data["tasks"])
        self.groups={key:rows for key,rows in chains if (not worker or rows[0]["worker"]==worker)
                      and any(needle in " ".join((r["id"],r["title"],r["worker"],self.owner.workers[r["worker"]]["name"])).casefold() for r in rows)}
        self.count.setText(f"{len(self.groups)} 个会话")
        ui.clear(self.list)
        self.links={}
        for key,rows in self.groups.items():
            first=rows[0]
            name=self.owner.workers[first["worker"]]["name"]
            btn=ui.button("",lambda k=key:self.focus(k),"row",height=79)
            btn.setCheckable(True)
            btn.setAccessibleName(first["title"])
            box=ui.layout(btn,vertical=True,gap=1,margin=(11,7,11,7))
            for text,size,color in [(name+f"   ·   {len(rows)} 轮",12,ui.ACCENT),(first["title"],14,ui.INK),
                                    (ui.stamp(rows[-1]["updated"])+"   "+ui.STATES[rows[-1]["status"]],12,ui.MUTED)]:
                line=ui.Line(size,color,size==14)
                line.put(text)
                box.addWidget(line)
            self.links[key]=btn
            self.list.addWidget(btn)
        self.list.addStretch()
        key=self.key if self.key in self.groups else next(iter(self.groups),None)
        if not key:
            self.key=self.record=None
            self.title.put("暂无匹配会话")
            self.input_meter.setText("")
            self.reader.setPlainText("派发模型任务后，可以在这里查看每次交接、上下文用量和复核记录。")
            with QSignalBlocker(self.round): self.round.clear()
            for btn in (self.inspect,self.follow,self.handoff): btn.setEnabled(False)
            return
        self.focus(key,needle if self.last_query!=needle else "")
        self.last_query=needle

    def focus(self,key,query=""):
        previous=self.round.currentData() if key==self.key else None
        self.key=key
        for root,btn in self.links.items(): btn.setChecked(root==key)
        rows=self.groups[key]
        with QSignalBlocker(self.round):
            self.round.clear()
            target=len(rows)-1
            for i,r in enumerate(rows):
                self.round.addItem(f"第 {i+1} 轮   ·   {ui.STATES[r['status']]}   ·   #{r['id']}   {r['title']}",r["id"])
                if r["id"]==previous: target=i
            if query:
                hits=[i for i,r in enumerate(rows) if query in r["id"] or query in r["title"].casefold()]
                if hits: target=hits[-1]
            self.round.setCurrentIndex(target)
        self.select_round()

    def select_round(self,*_):
        tid=self.round.currentData()
        if not tid: return
        r=self.record=core.detail(tid)
        member=self.owner.workers[r["worker"]]
        self.title.put(member["name"]+"   ·   "+r["title"])
        cap=bridge.context_window(r["model"])
        if r["metered"] and cap:
            amount=r["input"]
            self.input_meter.setText(f"本轮输入 {amount:,} / {cap:,} token    ·    约 {amount/cap:.2%}")
        else:
            self.input_meter.setText("本轮输入量待上报" if r["status"] in (*ui.ACTIVE,"queued") else "本轮输入量未知")
        path=" → ".join("#"+x for x in r["session"])
        mode="本轮独立开始"
        if r["brief"]: mode="仅交接摘要，未带旧对话\n"+r["brief"]
        elif r["parent"]: mode="续派带入上一轮题面、答复与复核意见"
        lines=[r["model"]+"   ·   "+ui.stamp(r["created"]),path,mode,"任务要求\n"+r["prompt"],
               "本轮经验\n"+("、".join(r["lessons"]) or "无"),"本轮附件\n"+("\n".join(r["files"]) or "无")]
        if r["note"]: lines.append("复核意见\n"+r["note"])
        if r["error"]: lines.append("错误\n"+r["error"])
        if r["answer"]: lines.append("交付\n"+r["answer"])
        text="\n\n".join(lines)
        if text!=self.reader.toPlainText(): self.reader.setPlainText(text)
        self.inspect.setEnabled(True)
        self.follow.setEnabled(bool(member["active"] and r["answer"]))
        self.handoff.setEnabled(any(w["active"] and w["id"]!=r["worker"] for w in self.owner.workers.values()))


class LessonPicker(QFrame):
    """手选项以成员为界，换人自动清空。"""
    def __init__(self):
        super().__init__()
        self.worker=None
        self.items=[]
        self.checks={}
        box=ui.layout(self,vertical=True,gap=6)
        top=ui.layout()
        box.addLayout(top)
        self.mode=choice([("自动选择","auto"),("手动选择","manual"),("不带经验","none")],145)
        top.addWidget(self.mode)
        self.summary=ui.Line(12,ui.MUTED)
        top.addWidget(self.summary,1)
        content,self.list=ui.panel(vertical=True,gap=3)
        self.scroller=ui.scroll(content)
        self.scroller.setFixedHeight(132)
        box.addWidget(self.scroller)
        self.caption=ui.label("",12,ui.MUTED,wrap=True)
        box.addWidget(self.caption)
        self.mode.currentIndexChanged.connect(self.redraw)

    def bind(self,worker,rows):
        if self.worker==worker: return
        self.worker=worker
        self.items=[r for r in rows if r["worker"] in ("",worker)]
        self.checks={}
        ui.clear(self.list)
        for r in self.items:
            item=QCheckBox(("全员  ·  " if not r["worker"] else "本人  ·  ")+r["title"].replace("&","&&"))
            item.setToolTip(r["body"].replace("<","＜"))
            item.setSizePolicy(QSizePolicy.Ignored,QSizePolicy.Fixed)
            item.toggled.connect(self.redraw)
            self.list.addWidget(item)
            self.checks[r["id"]]=item
        self.list.addStretch()
        self.redraw()

    def selection(self):
        mode=self.mode.currentData()
        if mode=="manual": return [k for k,v in self.checks.items() if v.isChecked()]
        if mode=="none": return []
        return [r["id"] for r in core.select_lessons(self.items,self.worker)]

    def redraw(self,*_):
        manual=self.mode.currentData()=="manual"
        self.scroller.setVisible(manual and bool(self.items))
        ids=set(self.selection())
        chosen=[r for r in self.items if r["id"] in ids]
        chars=sum(len(r["body"])+len(r["title"])+5 for r in chosen)
        self.summary.put(f"{len(ids)} 条   ·   {chars:,} / 5,000 字符"+("   已超限" if chars>5000 else ""))
        self.caption.setText("、".join(r["title"] for r in chosen) or "本次不带历史经验。")
