"""本机计量与派单策略。按额度受理新任务，不强制中断已发出的请求。"""
from collections import Counter
import json
import time
import datetime as dt
import core

SCOPES = {'all':'全队', 'deepseek':'DeepSeek', 'glm':'智谱 GLM'}
MAX_CONCURRENCY = 10
def _read(db):
    row=db.execute("SELECT value FROM meta WHERE name='limits'").fetchone()
    return json.loads(row[0]) if row else {'concurrency':core.LIMIT,'scopes':{
        k:{'daily':0,'monthly':0,'paused':False} for k in SCOPES}}

def _stats(db):
    cfg=_read(db)
    today=dt.date.today()
    day=dt.datetime.combine(today,dt.time.min).timestamp()
    month=dt.datetime.combine(today.replace(day=1),dt.time.min).timestamp()
    for s in cfg['scopes'].values():
        s.update(today=0,month=0,reason='')
    for row in db.execute("""SELECT model, SUM(input+output) month_total,
            SUM(CASE WHEN finished>=? THEN input+output ELSE 0 END) today_total
            FROM tasks WHERE source='pi' AND finished>=? GROUP BY model""",(day,month)):
        for k in ('all',core.provider_for_model(row['model'])):
            cfg['scopes'][k]['month']+=row['month_total']
            cfg['scopes'][k]['today']+=row['today_total']
    for k,s in cfg['scopes'].items():
        if s["paused"]:
            s['reason']=SCOPES[k]+'已暂停'
        elif s['monthly'] and s['month']>=s['monthly']:
            s['reason']=SCOPES[k]+'已达月限'
        elif s['daily'] and s['today']>=s['daily']:
            s['reason']=SCOPES[k]+'已达日限'
    return cfg

def _ready(db,update_wait=True):
    cfg=_stats(db)
    active=Counter(r[0] for r in db.execute("SELECT worker FROM tasks WHERE status IN ('running','cancelling')"))
    cap=max(0,cfg['concurrency']-sum(active.values()))
    # 高并发模式允许同岗分担两份独立工作。先给空闲岗位派单，续派仍按岗位串行。
    per_worker=2 if cfg['concurrency']>7 else 1
    ready=[[],[]]
    serial={r[0] for r in db.execute("SELECT worker FROM tasks WHERE status IN ('running','cancelling') AND parent IS NOT NULL AND parent!=''")}
    for row in db.execute("SELECT id,source,worker,stage,parent,model FROM tasks WHERE status='queued' ORDER BY created,rowid").fetchall():
        reason=None
        if row['source']=='pi':
            reason=cfg['scopes']['all']['reason'] or cfg['scopes'][core.provider_for_model(row['model'])]['reason']
        if update_wait and row['stage']!=(reason or '排队中'):
            stage=reason or '排队中'
            db.execute("UPDATE tasks SET stage=?,updated=? WHERE id=?",(stage,time.time(),row['id']))
            core._event(db,row['id'],stage,'保留在队列，解除限制后可继续。' if reason else '已恢复排队。')
        worker=row['worker']
        if reason or worker in serial or active[worker]>=per_worker:
            continue
        if row['parent']:
            serial.add(worker)
            if active[worker]:
                continue
        ready[active[worker]].append(row['id'])
        active[worker]+=1
    return (ready[0]+ready[1])[:cap]

def limits():
    with core._db() as db:
        return _stats(db)

def configure(changes,concurrency=None):
    with core._db(True) as db:
        cfg=_read(db)
        if concurrency is not None:
            if type(concurrency)!=int or not 1<=concurrency<=MAX_CONCURRENCY:
                raise ValueError(f"并发数需要在 1 到 {MAX_CONCURRENCY} 之间。")
            cfg['concurrency']=concurrency
        for k,patch in changes.items():
            if k not in SCOPES:
                raise ValueError("未知的用量范围。")
            for name,v in patch.items():
                if v is None:
                    continue
                if name=='paused':
                    if type(v)!=bool:
                        raise ValueError("暂停设置无效。")
                elif name not in ('daily','monthly') or type(v)!=int or not 0<=v<=999_999_999_999:
                    raise ValueError("限额应为非负整数，0 表示不限。")
                cfg['scopes'][k][name]=v
        db.execute("INSERT OR REPLACE INTO meta(name,value) VALUES('limits',?)",(json.dumps(cfg),))
        count=len(_ready(db))
        result=_stats(db)
    for _ in range(count):
        core._start()
    return result

def update(scope='all',daily=None,monthly=None,paused=None,concurrency=None):
    return configure({scope:dict(daily=daily,monthly=monthly,paused=paused)},concurrency)
