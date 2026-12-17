"""原生用量页。只读取已完成请求的本机计量，不请求服务商后台。"""
import csv
import sys
import time
import datetime as dt
from collections import defaultdict
from pathlib import Path
from PySide6.QtCore import Qt,QRectF
from PySide6.QtGui import QPainter,QColor,QFont,QPen
from PySide6.QtWidgets import (QWidget,QFrame,QDialog,QLabel,QScrollArea,QComboBox,
      QVBoxLayout,QHBoxLayout,QGridLayout,QCheckBox,QLineEdit,QFileDialog,QMessageBox,QSizePolicy)
import billing,core,usage
if hasattr(sys.modules["__main__"],"MainWindow"):
    ui=sys.modules["__main__"]
else:
    import gui as ui

def fmt(x):
    return "—" if x is None else f"{x:,}"
def rate(x):
    return "—" if x is None else f"{x:.1%}"
def info(text):
    return ui.label(text,12,"muted",wrap=True)
def combo(items):
    v=ui.WorkerChoice()
    for val,key in items:v.addItem(val,key)
    v.setFixedHeight(35)
    v.setMinimumContentsLength(4)
    v.setSizePolicy(QSizePolicy.Expanding,QSizePolicy.Fixed)
    return v

class Bars(QWidget):
    def __init__(self):
        super().__init__()
        self.data=[]
        self.setMinimumHeight(113)
        self.setMouseTracking(True)
    def mouseMoveEvent(self,event):
        if not self.data:return
        i=int((event.position().x()-50)/(max(1,self.width()-58))*len(self.data))
        if 0<=i<len(self.data):
            name,a,b=self.data[i]
            self.setToolTip(f"{name}　输入 {a:,}　输出 {b:,}　合计 {a+b:,}")
        else:self.setToolTip("")
    def paintEvent(self,e):
        if not self.data:return
        p=QPainter(self)
        p.setRenderHint(QPainter.Antialiasing)
        f=QFont("Microsoft YaHei UI")
        f.setPixelSize(11)
        p.setFont(f)
        w,h=self.width(),self.height()-28
        maximum=max(max(a+b for _,a,b in self.data),1)
        step=(w-58)/len(self.data)
        for y,x in [(9,maximum),(h//2+4,maximum/2),(h,0)]:
            p.setPen(QColor(ui.color("edge")))
            p.drawLine(51,y,w-7,y)
            p.setPen(QColor(ui.color("muted")))
            t=f"{x/1e6:.1f}M" if x>=1000000 else f"{x/1000:.1f}k" if x>=1000 else str(int(x))
            p.drawText(QRectF(0,y-10,44,20),Qt.AlignRight|Qt.AlignVCenter,t)
        for i,(name,a,b) in enumerate(self.data):
            cx=51+step*(i+.5)
            bw=min(38,step*.60)
            if a+b:
                bh=(h-9)*(a+b)/maximum
                p.setPen(Qt.NoPen)
                p.setBrush(QColor(ui.color("outline")))
                p.drawRoundedRect(QRectF(cx-bw/2,h-bh,bw,bh),2,2)
                p.setBrush(QColor(ui.color("accent")))
                if b:p.drawRoundedRect(QRectF(cx-bw/2,h-bh,bw,bh*b/(a+b)),2,2)
            if (step>47 or i%max(1,int(48/step)+1)==0) and cx<w-14:
                p.setPen(QColor(ui.color("muted")))
                p.drawText(QRectF(cx-27,h+4,54,20),Qt.AlignCenter,name)
        p.end()

class Settings(QDialog):
    def __init__(self,owner,pricing):
        super().__init__(owner)
        self.pricing=pricing
        self.setWindowTitle("计费参数" if pricing else "用量管理")
        ui.native_title(self)
        box=ui.layout(self,vertical=True,gap=13,margin=22)
        box.addWidget(ui.label(self.windowTitle(),20,"ink",True))
        if pricing:self.prices(box)
        else:self.budgets(box)
        self.error=ui.label("",12,"error",wrap=True)
        self.error.hide()
        box.addWidget(self.error)
        bottom=ui.layout()
        box.addLayout(bottom)
        bottom.addStretch()
        bottom.addWidget(ui.button("取消",self.reject))
        bottom.addWidget(ui.button("保存",self.save,"main"))
        self.setMinimumWidth(528)
    def budgets(self,box):
        cfg=usage.limits()
        line=ui.layout()
        box.addLayout(line)
        line.addWidget(ui.label("同时运行的任务数",14,"ink",True))
        line.addStretch()
        self.capacity=combo([(f"{x} 项",x) for x in range(1,usage.MAX_CONCURRENCY+1)])
        self.capacity.setFixedWidth(100)
        self.capacity.setCurrentIndex(cfg['concurrency']-1)
        line.addWidget(self.capacity)
        box.addWidget(info("并发超过 7 项时，优先分给空闲岗位，同岗最多并行 2 项独立任务。续派按顺序执行。暂停或到限后，已开始的请求会继续。"))
        layout=QGridLayout();layout.setSpacing(10)
        box.addLayout(layout)
        for col,header in enumerate(["适用范围","日限额","月限额","暂停派发"]):
            layout.addWidget(info(header),0,col)
        self.scopes={}
        for i,(scope,name) in enumerate(usage.SCOPES.items(),1):
            s=cfg['scopes'][scope]
            fields=[]
            layout.addWidget(ui.label(name,14,"ink",True),i,0)
            for n,key in enumerate(("daily","monthly"),1):
                f=QLineEdit(str(s[key]) if s[key] else "")
                f.setPlaceholderText("不限")
                f.setMaxLength(12);f.setFixedWidth(146)
                f.setToolTip("本期已使用 "+fmt(s["today" if key=="daily" else "month"])+" token")
                layout.addWidget(f,i,n)
                fields.append(f)
            pause=QCheckBox()
            pause.setCursor(Qt.PointingHandCursor)
            pause.setStyleSheet("QCheckBox::indicator {width:17px;height:17px;border-radius:5px;"
                "border:1px solid "+ui.color("muted")+";} QCheckBox::indicator:checked {"
                "background:"+ui.color("button")+";border:2px solid "+ui.color("accent")+";}")
            pause.setChecked(s["paused"])
            layout.addWidget(pause,i,3,Qt.AlignCenter)
            self.scopes[scope]=(fields,pause)
        box.addWidget(info("单位为本机输入和输出 token 的总和，留空或填 0 表示不限。按本地日历日和自然月结算。全队与各服务的限额同时生效。"))
        box.addWidget(info("这是派单前的检查，并行中的请求可能使总量超出限额。离线试跑及历史试测不计入，设置不更改服务商账单。"))
    def prices(self,box):
        cfg=billing.policy()
        box.addWidget(ui.label("智谱企业团队版 · 本机估算",14,"ink",True))
        line=ui.layout()
        self.tier=combo([(t,t) for t in billing.TIERS])
        self.tier.setCurrentText(cfg["tier"])
        self.anchor=QLineEdit(cfg["anchor"])
        self.anchor.setPlaceholderText("下单时间  YYYY-MM-DD HH:MM")
        line.addWidget(self.tier,2);line.addWidget(self.anchor,4)
        box.addLayout(line)
        box.addWidget(info("选填北京时间，用来定位 7 天周期。留空会显示近 7 天。仅按本机已收到的计量估算，不代表整个席位或团队的余额。"))
        box.addWidget(ui.label("DeepSeek 中转单价 · 元 / 百万 token",14,"ink",True))
        grid=QGridLayout()
        self.pr=[]
        for i,title in enumerate(["未命中输入","缓存命中","输出"]):
            grid.addWidget(info(title),0,i)
            field=QLineEdit(str(cfg["rates"][i]) if cfg['rates'] is not None else "")
            field.setPlaceholderText("未配置")
            field.setMinimumWidth(120)
            self.pr.append(field)
            grid.addWidget(field,1,i)
        box.addLayout(grid)
        box.addWidget(info("单价会应用到选择范围内的估算，不改原始计量。全部留空可停用估算。无法从单次账单反推三种单价。"))
    def save(self):
        try:
            if self.pricing:
                vals=[f.text().strip() for f in self.pr]
                if any(vals) and not all(vals):raise ValueError("三个单价需要全部填写或全部留空。")
                billing.save(self.tier.currentData(),self.anchor.text().strip(),list(map(float,vals)) if any(vals) else None)
            else:
                patches={}
                for scope,(edits,paused) in self.scopes.items():
                    d,m=[int(w.text().strip() or '0') for w in edits]
                    patches[scope]=dict(daily=d,monthly=m,paused=paused.isChecked())
                usage.configure(patches,self.capacity.currentData())
        except Exception as e:
            self.error.setText("请核对数字格式。" if isinstance(e,ValueError) and str(e).isascii() else str(e))
            self.error.show()
            return
        self.accept()

class UsagePanel(QWidget):
    def __init__(self,parent=None):
        super().__init__(parent)
        self.last=None
        self.rows=[]
        self.outer=ui.layout(self,vertical=True,gap=15,margin=24)
        head=ui.layout(gap=9)
        self.outer.addLayout(head)
        head.addWidget(ui.label("用量统计",24,"ink",True),1)
        self.export_btn=ui.button("导出 CSV",self.export)
        head.addWidget(self.export_btn)
        head.addWidget(ui.button("计费参数",lambda:self.settings(True)))
        head.addWidget(ui.button("用量管理",lambda:self.settings(False),"main"))
        filterbar=ui.layout(gap=8)
        self.outer.addLayout(filterbar)
        self.span=combo([("今天",1),("近 7 天",7),("近 30 天",30),("本月",0)])
        self.source=combo([("本机派单","pi"),("历史试测","history")])
        self.model=combo([("全部模型",""),("DeepSeek V4.1 Flash",core.DS),("GLM-5.4",core.GLM),("GLM-5.3-Flash",core.FLASH)])
        self.names={}
        self.worker=combo([("全部成员","")])
        for widget,size in [(self.span,2),(self.source,2),(self.model,4),(self.worker,2)]:
            filterbar.addWidget(widget,size)
            widget.currentIndexChanged.connect(self.refresh)
        body,self.contents=ui.panel(vertical=True,margin=(0,0,5,0),gap=12)
        self.viewport=ui.scroll(body)
        self.outer.addWidget(self.viewport,1)
        self.metrics=[]
        bar=ui.layout(gap=9)
        self.contents.addLayout(bar)
        for text in ('总计 Token','输入','输出','输入缓存命中率'):
            card,area=ui.panel('paper',vertical=True,gap=4,margin=(12,10,10,10))
            area.addWidget(ui.label(text,12,"muted"))
            val=ui.Line(21,'ink',True)
            desc=ui.Line(12,'muted')
            area.addWidget(val);area.addWidget(desc)
            self.metrics.append((val,desc))
            bar.addWidget(card,1)
        trend,wrap=ui.panel('paper',vertical=True,margin=(16,12,16,8),gap=5)
        self.contents.addWidget(trend)
        title=ui.layout()
        self.trendtitle=ui.label("",15,"ink",True)
        title.addWidget(self.trendtitle,1)
        title.addWidget(ui.label("■  输入",12,"outline"))
        title.addWidget(ui.label("■  输出",12,"accent"))
        self.chart=Bars()
        wrap.addLayout(title)
        wrap.addWidget(self.chart)
        self.region,self.frame=ui.panel("paper",vertical=True,gap=8,margin=(16,10,16,13))
        self.contents.addWidget(self.region)
        row=ui.layout()
        self.frame.addLayout(row)
        row.addWidget(ui.label("用量明细",15,"ink",True),1)
        self.group=combo([("按模型","model"),("按成员","worker")])
        self.group.setFixedSize(106,31)
        self.group.currentIndexChanged.connect(self.refresh)
        row.addWidget(self.group)
        self.grid=QGridLayout()
        self.grid.setHorizontalSpacing(7);self.grid.setVerticalSpacing(8)
        self.frame.addLayout(self.grid)
        self.credits=info("")
        self.frame.addWidget(self.credits)
        footer,box=ui.panel("paper",vertical=True,gap=8,margin=(16,12,16,13))
        self.contents.addWidget(footer)
        line=ui.layout()
        box.addLayout(line)
        line.addWidget(ui.label("派单限额",15,"ink",True))
        self.limit_tag=ui.label("",12,"accent")
        line.addStretch()
        line.addWidget(self.limit_tag)
        self.local=ui.label("",13,"subtle",wrap=True)
        box.addWidget(self.local)
        self.glm=ui.label("",13,"subtle",wrap=True)
        box.addWidget(self.glm)
        self.notes=info("限额与积分只统计工作台派单，不含历史试测、其他客户端或席位。缓存计入输入，思考计入输出。以服务商账单为准。")
        box.addWidget(self.notes)
        self.contents.addStretch()
    def set_theme(self,dark):
        self.dark=dark
        self.chart.update()
        self.last=None
    def resizeEvent(self,event):
        super().resizeEvent(event)
        n=14 if self.width()<760 or self.height()<675 else 24
        self.outer.setContentsMargins(n,n,n,n)
        for a,b in self.metrics:
            ui.font_style(a,17 if self.width()<740 else 21,'ink',True)
        self.chart.setMinimumHeight(98 if self.height()<750 else 125)
    def settings(self,pricing):
        dialog=Settings(self,pricing)
        if dialog.exec()==QDialog.Accepted:
            self.last=None
            self.refresh()
        dialog.deleteLater()
    def refresh(self,*args):
        source=self.source.currentData()
        n=self.span.currentData()
        now=time.time()
        today=dt.date.today()
        first=today-dt.timedelta(days=n-1) if n else today.replace(day=1)
        config=billing.policy()
        limits=usage.limits()
        with core._db() as db:
            names={r["id"]:r["name"]+("" if r["active"] else "（已解聘）") for r in db.execute("SELECT * FROM members ORDER BY rowid")}
            data=[dict(t) for t in db.execute("SELECT "+core.FIELDS+" FROM tasks WHERE finished IS NOT NULL AND started IS NOT NULL AND source!='local' ORDER BY finished DESC")]
        if names!=self.names:
            self.names=names
            selected=self.worker.currentData()
            self.worker.blockSignals(True)
            self.worker.clear()
            self.worker.addItem("全部成员","")
            for key,name in names.items():
                self.worker.addItem(name,key)
            self.worker.setCurrentIndex(max(0,self.worker.findData(selected)))
            self.worker.blockSignals(False)
            self.last=None
        rows=[t for t in data if t['source']==source and first<=dt.date.fromtimestamp(t['finished'])<=today
              and (not self.worker.currentData() or t["worker"]==self.worker.currentData())
              and (not self.model.currentData() or t["model"]==self.model.currentData())]
        group=self.group.currentData()
        check=(today,source,first,group,self.model.currentData(),self.worker.currentData(),len(data),data[0]['id'] if data else '',config,limits,int(now//60))
        if self.last==check:return
        self.last=check
        self.rows=rows
        self.export_btn.setEnabled(bool(rows))
        summary=billing.summary(rows)
        hit=summary['cached']
        n_thinking=sum(t["thinking"] is not None for t in rows if t["metered"])
        reported="思考量未上报" if not n_thinking else f"已报思考 {fmt(summary['thinking'])} · {n_thinking} 项"
        pairs=[(fmt(summary['total']) if summary['measured'] else '—',f'{summary["measured"]} / {len(rows)} 项已计量'),
               (fmt(summary['inp']) if summary['measured'] else '—',"缓存命中 "+fmt(hit)),
               (fmt(summary['out']) if summary['measured'] else '—',reported),
               (rate(summary['ratio']),"按已上报的输入")]
        for (v,d),(x,y) in zip(self.metrics,pairs):
            v.put(x);d.put(y)
        active=defaultdict(list)
        hourly=n==1
        self.trendtitle.setText("今日用量 · 按小时" if hourly else "每日用量")
        buckets=[[f"{h:02d}时",0,0] for h in range(24)] if hourly else [
            [(first+dt.timedelta(days=i)).strftime("%m/%d"),0,0] for i in range((today-first).days+1)]
        for t in rows:
            stamp=dt.datetime.fromtimestamp(t['finished'])
            active[t[group]].append(t)
            if not t['metered']:continue
            idx=stamp.hour if hourly else (stamp.date()-first).days
            buckets[idx][1]+=t['input'];buckets[idx][2]+=t['output']
        self.chart.data=buckets
        self.chart.update()
        ui.clear(self.grid)
        fields=["模型" if group=='model' else '成员','项数','输入','缓存命中','输出','合计']
        def addrow(i,values):
            for j,x in enumerate(values):
                tone='muted' if not i else ('accent' if j==5 else 'ink')
                w=ui.Line(12 if not i else 13,tone,i>0 and j==5)
                w.put(x)
                w.setToolTip(x)
                if j:w.setAlignment(Qt.AlignRight|Qt.AlignVCenter)
                self.grid.addWidget(w,i,j)
                self.grid.setColumnStretch(j,[32,9,16,15,14,16][j])
        addrow(0,fields)
        for i,(name,items) in enumerate(sorted(active.items(),key=lambda x:-billing.summary(x[1])['total']),1):
            a=billing.summary(items)
            label=self.names[name] if group=="worker" else ("DeepSeek V4.1 Flash" if name==core.DS else name.upper().replace("FLASH","Flash"))
            addrow(i,[label,str(a['count']),fmt(a['inp']),fmt(a['cached']),fmt(a['out']),fmt(a['total'])] if a['measured'] else [label,str(a['count'])]+["—"]*4)
        estimates=[(t['model'],billing.estimate(t,config)) for t in rows]
        visible=[]
        for tag,pred in [("GLM",False),("DeepSeek",True)]:
            values=[v for m,v in estimates if (m==core.DS)==pred and v is not None]
            if values:
                visible.append(f"{tag} 约 ¥{sum(values):.5f}" if pred else f"{tag} 约 {sum(values):,.2f} 积分")
            elif any((m==core.DS)==pred for m,_ in estimates):
                visible.append(tag+(" 未设单价" if pred and not config['rates'] else " 计量不全"))
        self.credits.setText(("所选记录  ·  "+"    /    ".join(visible)+"    ·  缺少计量的记录不估算") if rows else "此范围内没有已结束的任务。")
        cap=limits['scopes']['all']
        self.limit_tag.setText(f"全队并发 {limits['concurrency']} 项  ·  本机")
        def budget(s):
            return f"今日 {s['today']:,} / "+(fmt(s['daily']) if s['daily'] else "不限")+f"     本月 {s['month']:,} / "+(fmt(s['monthly']) if s['monthly'] else "不限")
        text=["全队     "+budget(cap)]
        for k,v in limits['scopes'].items():
            if k!='all' and (v['daily'] or v['monthly']):
                text.append(usage.SCOPES[k]+"     "+budget(v))
            if v['reason']:text.append(v['reason']+"，新任务排队等待。")
        self.local.setText("\n".join(text))
        glms=[(t['finished'],billing.estimate(t,config)) for t in data if t['source']=='pi' and t['model']!=core.DS]
        def amt(since,limit):
            batch=[v for d,v in glms if d>=since]
            vals=[v for v in batch if v is not None]
            if not vals:return "计量不全" if batch else "无派单"
            return f"{sum(vals):,.2f}"+(f" / {limit:,}" if limit else "")+" 分"+("（部分）" if len(vals)<len(batch) else "")
        h,w=billing.TIERS[config['tier']]
        self.glm.setText("智谱企业团队版 · 本机估算     近 5 小时 "+amt(now-18000,h)+"     "+("本周期 " if config['anchor'] else "近 7 天 ")+amt(billing.window(config,now),w))
    def export(self):
        fn,_=QFileDialog.getSaveFileName(self,"导出用量明细",f"小队用量-{dt.date.today()}.csv","CSV 文件 (*.csv)")
        if not fn:return
        try:
            with open(fn,'w',encoding='utf-8-sig',newline='') as f:
                out=csv.writer(f)
                out.writerow(['本地时间','任务编号','岗位','模型','来源','有用量数据','输入','其中命中','输出','其中思考','合计','估算智谱积分','估算人民币'])
                cfg=billing.policy()
                for t in self.rows:
                    value=billing.estimate(t,cfg)
                    val=round(value,7) if value is not None else None
                    ds=t['model']==core.DS
                    out.writerow([dt.datetime.fromtimestamp(t["finished"]).isoformat(timespec="seconds"),t['id'],self.names[t['worker']],t['model'],t['source'],
                         '是' if t['metered'] else '否',t['input'] if t['metered'] else None,t['cached'],t['output'] if t['metered'] else None,t['thinking'],
                         t['input']+t['output'] if t['metered'] else None,None if ds else val,val if ds else None])
        except OSError:
            QMessageBox.warning(self,"导出失败","无法写入文件，请关闭占用它的应用或选择其他目录。")
