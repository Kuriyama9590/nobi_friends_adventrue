"""在临时库中实际操作离屏窗口，禁用派单网络与桌面托盘。"""
import os,sys,time,tempfile
from pathlib import Path


def verify(tmp,out):
    os.environ['NOBI_TEAM_TEST_DATA']=tmp
    os.environ['QT_QPA_PLATFORM']='offscreen'
    import gui as ui
    import core,usage,team_ui
    from PySide6.QtCore import QTimer,Qt
    from PySide6.QtWidgets import QLineEdit,QPlainTextEdit,QPushButton
    assert core.SANDBOX and core.DATA==Path(tmp).resolve()
    core._start=lambda: None
    core._key=lambda key:"offline"
    app=ui.QApplication(['test','-platform','offscreen'])
    assert app.platformName()=='offscreen'
    app.setStyle('Fusion')
    usage.update(concurrency=10)
    now=time.time()
    def seed(key,title,age,length,passed,parent=None,brief=None):
        tid=core.submit(key,title,"按已确认路线检查通行空间，区分已知结果与待测项。",parent=parent,brief=brief)
        with core._db(True) as db:
            core._finish(db,tid,"review","交付示例。图纸上的站位已经核对，五人动态转身留给白模测试。",usage=dict(input=8326,output=2868))
        core.review(tid,passed,"已核对图纸。" if passed else "补充门前错身检查。")
        with core._db(True) as db:
            db.execute("UPDATE tasks SET created=?,started=?,finished=?,updated=? WHERE id=?",
                       (now-age-1,now-age,now-age+length,now-age+length+1,tid))
        return tid
    first=seed('review','冰市通行复核',2200,400,False)
    second=seed('review','冰市侧巷与门前站位',1800,290,True,first,'管事房门口位于南侧，先沿院边绕行，保留高地出口。')
    seed('review','河岸通行检查',1730,330,True)
    seed('art','山谷街景与屋檐',2600,1850,True)
    seed('world','磨坊背后的山路',2550,830,True)
    seed('system','检查桥面高度',3100,1600,True)
    seed('qa','巷口居民错身用例',3200,619,True)
    stat=team_ui.stats([t for t in core.snapshot()['tasks'] if t["worker"]=="review"],now-3600,now)
    assert stat['busy']==800 and stat['seconds']==1020 and stat['passed']=='66.7%' and stat['rate']=='33.3%',stat
    win=ui.MainWindow()
    win.resize(1130,780)
    win.show()
    win.poll.stop()
    def snap(name,widget=win):
        for _ in range(5):app.processEvents()
        assert win.warning.isHidden(),win.warning.text()
        if out: assert widget.grab().save(str(out/(name+'.png')))
    def modal(open_dialog,change,label,stay=False):
        errors=[]
        def act():
            w=app.activeModalWidget()
            try:
                assert w
                change(w)
                btn=next(b for b in w.findChildren(QPushButton) if b.text()==label)
                btn.click()
                if stay:
                    assert w.isVisible() and w.error.isVisible(),w.error.text()
                    w.reject()
                else:
                    assert not w.isVisible(),w.error.text()
            except BaseException as e:
                errors.append(e)
                if w:w.reject()
        QTimer.singleShot(10,act)
        open_dialog()
        if errors: raise errors[0]
    win.people_btn.click()
    people=win.extra["people"]
    people.period.setCurrentIndex(0)
    snap("members")
    def fill(w):
        name,code=w.findChildren(QLineEdit)
        name.setText("地形核对")
        code.setText("terrain")
        w.findChild(ui.WorkerChoice).setCurrentIndex(1)
        w.findChild(QPlainTextEdit).setPlainText("核对地形高度")
        snap("hire",w)
    modal(people.hire.click,fill,"确认新增")
    assert win.workers['terrain']['model']==core.GLM
    def edit(w):
        w.findChild(QLineEdit).setText("坡道核对")
        w.findChild(QPlainTextEdit).setPlainText("核对坡道长度")
    modal(lambda:people.edit(win.workers['terrain']),edit,"保存修改")
    assert win.workers['terrain']['name']=='坡道核对'
    modal(lambda:people.toggle(win.workers['terrain']),lambda w:None,"确认解聘")
    assert not win.workers['terrain']['active']
    people.scope.setCurrentIndex(1)
    assert len(people.cards)==1
    modal(lambda:people.toggle(win.workers['terrain']),lambda w:None,"确认恢复")
    assert win.workers['terrain']['active']
    win.sessions_btn.click()
    page=win.extra["sessions"]
    page.focus(first)
    assert page.record['id']==second and '8,326' in page.input_meter.text() and '512,000' in page.input_meter.text()
    assert len(page.groups[first])==2
    snap("sessions")
    page.round.setCurrentIndex(0)
    assert page.record["id"]==first
    page.round.setCurrentIndex(1)
    win.set_theme(False)
    win.resize(790,530)
    snap("compact")
    print('window compact',win.width(),win.height())
    win.people_btn.click()
    snap("compact-members")
    win.show_usage()
    assert win.pages.currentWidget() is win.usage
    win.resize(1130,780)
    win.sessions_btn.click()
    page.focus(first)
    def payload(tid):
        with core._db() as db:return core._get(db,tid)['payload']
    def follow(w):
        p=w.findChild(team_ui.LessonPicker)
        assert set(p.selection())=={"memo0000","memo0003"}
        p.mode.setCurrentIndex(1)
        p.checks["memo0003"].setChecked(True)
        assert p.selection()==["memo0003"]
        w.findChildren(QPlainTextEdit)[0].setPlainText("续派题目")
        w.findChildren(QPlainTextEdit)[1].setPlainText("只给最新摘要")
        w.viewport.verticalScrollBar().setValue(w.viewport.verticalScrollBar().maximum())
        snap('lessons',w)
    modal(page.follow.click,follow,"确认派发")
    tid=win.selected
    r=core.detail(tid)
    assert r["parent"]==second and len(r["lessons"])==1 and "只给最新摘要" in payload(tid) and "交付示例" not in payload(tid)
    core.cancel(tid)
    win.sessions_btn.click()
    page.focus(first)
    page.round.setCurrentIndex(1)
    def handoff(w):
        p=w.findChild(team_ui.LessonPicker)
        who=w.findChild(ui.WorkerChoice)
        assert who.findData("review")==-1
        assert p.selection()==[]
        w.findChild(QLineEdit).setText("转交")
        w.findChildren(QPlainTextEdit)[0].setPlainText("新任务")
        who.setCurrentIndex(who.findData("qa"))
        p.mode.setCurrentIndex(1)
        p.checks["memo0004"].setChecked(True)
        who.setCurrentIndex(who.findData("art"))
        assert not p.selection() and "memo0004" not in p.checks
        p.mode.setCurrentIndex(2)
    modal(page.handoff.click,handoff,"确认派发",True)
    def send(w):
        handoff(w)
        w.findChildren(QPlainTextEdit)[1].setPlainText("接手材料")
    modal(page.handoff.click,send,"确认派发")
    tid=win.selected
    assert core.detail(tid)['worker']=='art' and core.detail(tid)['session']==[tid]
    assert '交付示例' not in payload(tid) and '接手材料' in payload(tid) and not core.detail(tid)['lessons']
    win.sessions_btn.click()
    page.search.setText(first)
    page.inspect.click()
    assert win.selected==first
    win.navigate(True)
    win.show_usage()
    win.navigate(False)
    snap("board")
    win.close()
    print("通过　成员表单、解聘与恢复、会话轮次、交接隔离、挑选经验、统计去重、窄窗和主题切换")


if __name__=="__main__":
    out=Path(sys.argv[1]) if len(sys.argv)>1 else None
    if out: out.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="team-ui-") as tmp: verify(tmp,out)
