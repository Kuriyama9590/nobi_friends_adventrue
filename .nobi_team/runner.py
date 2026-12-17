"""按需启动的队列执行器。在同一个写事务中检查并发配额并接单，防止重复领取。"""
import os
import tempfile
import threading
import time
from pathlib import Path
import core
import usage

def claim():
    with core._db(True) as db:
        waiting=usage._ready(db)
        if not waiting:
            return
        row=core._get(db,waiting[0])
        if not row:
            return
        now=time.time()
        db.execute("UPDATE tasks SET status='running',started=?,updated=?,heartbeat=?,pid=?,stage='准备中' WHERE id=?",
                   (now,now,now,os.getpid(),row['id']))
        core._event(db,row['id'],"准备中","已由本地后台进程接手。",now)
        return dict(row)

def demo(emit,stop):
    for stage,msg in [('准备中','读取合成测试数据。'),('校验中','检查费用是否超过现有数量。'),
                      ('核对中','确认失败时原背包未被改写。')]:
        emit(stage,msg)
        if stop.wait(2):
            return {}
    bag={"A":2}
    copy=bag.copy()
    ok=copy['A']>=3
    if ok:
        copy['A']-=3
        bag=copy
    if ok or bag!={"A":2}:
        raise RuntimeError("离线校验失败。")
    return dict(answer="本地演示完成。背包有 2 个 A，尝试消耗 3 个，交易失败，仍保留 2 个。未发送模型请求。")

def run(row):
    ident=row['id']
    done=threading.Event()
    stop=threading.Event()
    def beat():
        last=time.monotonic()
        while not done.wait(.45):
            with core._db() as db:
                state=db.execute("SELECT status,pid FROM tasks WHERE id=?",(ident,)).fetchone()
            if not state or state['status']!='running' or state['pid']!=os.getpid():
                stop.set()
                return
            if time.monotonic()-last>6:
                with core._db(True) as db:
                    db.execute("UPDATE tasks SET heartbeat=? WHERE id=? AND pid=?",(time.time(),ident,os.getpid()))
                last=time.monotonic()
    thread=threading.Thread(target=beat,daemon=True)
    thread.start()
    result={}
    message=""
    key=""
    def scrub(text):
        return core._scrub(str(text).replace(key,'[已隐藏]') if key else text)
    def emit(stage,message):
        stage=scrub(stage)[:60]
        with core._db(True) as db:
            t=time.time()
            if db.execute("UPDATE tasks SET stage=?,updated=?,heartbeat=? WHERE id=? AND status='running' AND pid=?",
                          (stage,t,t,ident,os.getpid())).rowcount:
                core._event(db,ident,stage,scrub(message)[:450],t)
    try:
        if row["source"]=='local':
            result=demo(emit,stop)
        else:
            import bridge
            key=core._key(core.provider_for_model(row['model']))
            if not key:
                raise RuntimeError("该模型的凭据已清除，请先前往设置。")
            with tempfile.TemporaryDirectory(dir=core.DATA,prefix="attachments-") as folder:
                images=[]
                with core._db() as db:
                    for item in db.execute("SELECT * FROM images WHERE task=? ORDER BY seq",(ident,)):
                        path=Path(folder)/(str(item["seq"])+item["ext"])
                        path.write_bytes(item["content"])
                        images.append(str(path))
                if not stop.is_set():
                    result=bridge.run(row['model'],key,row['payload'],images,emit,stop.is_set,usage_out=result)
        if not result.get("answer","").strip():
            message="模型没有返回可用答复。"
    except RuntimeError as e:
        message=scrub(e)[:540] or "模型请求失败。"
    except Exception as e:
        message="本地执行错误（"+type(e).__name__+"）。请检查运行环境。"
    finally:
        done.set()
        thread.join(timeout=3)
    with core._db(True) as db:
        status=core._get(db,ident)['status']
        if status=='cancelling' or stop.is_set() and status=='running':
            core._finish(db,ident,'cancelled',usage=result)
        elif status=='running':
            core._finish(db,ident,'failed' if message else 'review',scrub(result.get("answer","")),message,result)

def main():
    core._reap()
    while row:=claim():
        try:
            run(row)
        except Exception as exc:
            with core._db(True) as db:
                if core._get(db,row['id'])['status'] in ('running','cancelling'):
                    core._finish(db,row['id'],'failed',error='后台进程异常：'+type(exc).__name__)

if __name__=='__main__':
    main()
