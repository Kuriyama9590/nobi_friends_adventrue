"""本机请求的积分和费用估算。单独核算缓存，所有单价均可追溯。"""
import datetime as dt
import math
import json
import time
import core

CN=dt.timezone(dt.timedelta(hours=8))
TIERS={"未指定":(0,0),"团队标准版":(15000,66000),"团队高级版":(35000,155000)}
def policy():
    with core._db() as db:
        entry=db.execute("SELECT value FROM meta WHERE name='billing'").fetchone()
    return json.loads(entry[0]) if entry else dict(tier="未指定",anchor="",rates=None)

def save(tier,anchor,rates):
    if tier not in TIERS:
        raise ValueError("请选择团队套餐档位。")
    if anchor:
        try:
            t=dt.datetime.strptime(anchor,"%Y-%m-%d %H:%M").replace(tzinfo=CN).timestamp()
            if t>time.time(): raise ValueError()
        except ValueError:
            raise ValueError("下单时间请填写已过去的北京时间，例如 2026-11-03 15:20。") from None
    if rates is not None and (len(rates)!=3 or not all(math.isfinite(x) and 0<=x<=100000 for x in rates)):
        raise ValueError("请核对三个单价，须为非负数。")
    with core._db(True) as db:
        db.execute("INSERT OR REPLACE INTO meta(name,value) VALUES('billing',?)",
                   (json.dumps(dict(tier=tier,anchor=anchor,rates=rates)),))

def stamp(row):
    return row["finished"] or row["created"]

def estimate(row,config):
    if not row['metered'] or row["cached"] is None or row['input']<row['cached']:
        return None
    cold=row['input']-row['cached']
    if row['model']==core.DS:
        rates=config['rates']
        if rates is None:return None
        return (cold*rates[0]+row['cached']*rates[1]+row["output"]*rates[2])/1_000_000
    if row['model'] not in (core.FLASH,core.GLM):
        return None
    when=dt.datetime.fromtimestamp(stamp(row),CN)
    peak=when.weekday()<5 and 14<=when.hour<18
    rates=(4.6,1.1,16) if row["model"]==core.GLM else (2.3,0.56,8)
    promo=row["model"]==core.FLASH and dt.date(2026,11,24)<=when.date()<=dt.date(2026,12,24)
    return (cold*rates[0]+row['cached']*rates[1]+row["output"]*rates[2])/10000*(.5 if promo else 1)*(1 if peak else .5)

def window(config,now):
    if not config["anchor"]:
        return now-7*86400
    anchor=dt.datetime.strptime(config["anchor"],"%Y-%m-%d %H:%M").replace(tzinfo=CN).timestamp()
    return anchor+max(0,(now-anchor)//604800)*604800

def summary(rows):
    metered=[r for r in rows if r['metered']]
    full=[r for r in metered if r['cached'] is not None]
    def total(key):return sum((r[key] or 0) for r in metered)
    tokens=total('input')+total('output')
    denominator=sum(r['input'] for r in full)
    return dict(count=len(rows),measured=len(metered),total=tokens,inp=total('input'),out=total('output'),
                cached=total('cached') if full else None,
                thinking=total('thinking') if any(r["thinking"] is not None for r in metered) else None,
                ratio=total('cached')/denominator if denominator else None)
