"""仅在隔离库、离屏 Qt 和离线队列中验证成员生命周期与会话。"""
import os
import tempfile
from concurrent.futures import ThreadPoolExecutor


def denied(fn,*args,**kw):
    try:
        fn(*args,**kw)
    except ValueError:
        return
    raise AssertionError("本次操作应被拒绝")


def verify(folder):
    os.environ["NOBI_TEAM_TEST_DATA"]=folder
    os.environ["QT_QPA_PLATFORM"]="offscreen"
    import core,usage,runner,cli,gui,usage_ui
    assert core.SANDBOX and core.DATA==core.Path(folder).resolve()
    core._start=lambda:None
    core._key=lambda p:"offline"
    app=gui.QApplication(["session_test","-platform","offscreen"])
    assert app.platformName()=="offscreen"
    assert usage.limits()["concurrency"]==2
    for n in (0,11,True):
        denied(usage.update,concurrency=n)
    usage.update(concurrency=10)
    win=gui.MainWindow()
    win.refresh()
    assert len(win.members)==7
    win.show_usage()
    assert win.usage and win.usage.worker.count()==8
    dialog=usage_ui.Settings(win,False)
    assert dialog.capacity.count()==10 and dialog.capacity.currentData()==10
    dialog.close()
    assert cli.main(["hire","slope","--name","山路核对","--model",core.GLM,"--description","检查坡道与平台"])==0
    win.refresh()
    assert win.usage.worker.count()==9 and len(win.members)==8
    new=cli.build_parser().parse_args(["run","slope","--task","上轮问题","--title","旧地图","--no-lessons"])
    first=cli.submit(new)
    def payload(task):
        with core._db() as db:
            return core._get(db,task)['payload']
    assert "检查坡道与平台" in payload(first) and not core.detail(first)["lessons"]
    denied(core.set_active,"slope",False)
    assert runner.claim()["id"]==first
    with core._db(True) as db:
        core._finish(db,first,"review","上轮答案",usage=dict(input=17,output=33))
    denied(core.set_active,"slope",False)
    core.review(first,False,"原复核记录")
    denied(core.submit,"qa","其他","试图串题",parent=first)
    denied(core.submit,"slope","其他","跨成员经验",lessons=["memo0003"])
    denied(core.submit,"slope","其他","超长交接",brief="长"*3001)
    second=cli.submit(cli.build_parser().parse_args(["resume",first,"--task","改图","--brief","仅带新证据","--lesson","memo0000"]))
    assert core.detail(second)['session']==[first,second]
    assert "仅带新证据" in payload(second) and all(s not in payload(second) for s in ["上轮问题","上轮答案","原复核记录"])
    assert len(core.detail(second)["lessons"])==1
    third=core.submit("slope","另一题","独立材料")
    assert core.detail(third)["session"]==[third] and "仅带新证据" not in payload(third)
    assert runner.claim()["id"]==second and runner.claim() is None
    with core._db(True) as db: core._finish(db,second,"review","第二次答复")
    core.review(second,True)
    core.cancel(third)
    assert cli.main(["dismiss","slope"])==0
    assert len(core.workers())==7 and core.detail(second)['brief']=="仅带新证据"
    assert usage.limits()['scopes']['glm']['month']==50
    denied(core.submit,"slope","题","问")
    denied(core.hire,"slope","新",core.DS,"非原成员")
    win.refresh()
    win.navigate(False)
    win.choose_task(second)
    win.refresh()
    assert win.warning.isHidden() and win.worker_box("").findData("slope")==-1
    assert cli.main(["restore","slope"])==0
    win.refresh()
    assert win.worker_box("").findData("slope")!=-1
    assert core.detail(first)["note"]=="原复核记录"
    print("成员增减、恢复、会话隔离、摘要、经验、计量及离屏界面通过")
    usage.update(scope="glm",paused=True)
    tasks=[core.submit(k,"任务","独立") for k in ["review","review","system","system","world","world","qa","qa","advisor","advisor","art","art"]]
    with core._db() as db: assert len(usage._ready(db,False))==4
    usage.update(scope="glm",paused=False)
    with core._db() as db:
        ids=usage._ready(db,False)
        assert ids[:6]==tasks[::2] and len(ids)==10
    with ThreadPoolExecutor(max_workers=12) as pool:
        taken=[r["id"] for r in pool.map(lambda _:runner.claim(),range(12)) if r]
    assert len(taken)==len(set(taken))==10
    core.cancel(taken[0])
    assert not runner.claim()
    usage.update(concurrency=2)
    assert not runner.claim()
    print("12 单并发争抢，10 单独立领取，暂停与取消占位、降低并发通过")
    win.close()


if __name__=="__main__":
    with tempfile.TemporaryDirectory(prefix="nobi-members-") as tmp:
        verify(tmp)
