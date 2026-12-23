"""派单匹配与串行顺序。只读账本快照，不调用成员服务。"""

FINAL = {"accepted", "stopped"}


def overlaps(a, b):
    return not {p.casefold() for p in a["files"]}.isdisjoint(p.casefold() for p in b["files"])


def same_work(a, b):
    """只在同一看板和权限模式内沿用上下文。显式主题比宽泛的类别更具体。"""
    if any(a.get(k) != b.get(k) for k in ("parent", "owner", "model", "agent")):
        return False
    if a.get("topic") or b.get("topic"):
        return a.get("topic") == b.get("topic")
    return a["category"] == b["category"] or overlaps(a, b)


def lane_tasks(tasks, t):
    return [r for r in tasks if r.get("lane", r["task"]) == t.get("lane", t["task"])]


def last_dispatched(rows):
    return next((r for r in reversed(rows) if r.get("sid")), None)


def queue_decision(rows):
    """按首次登记顺序取队首。被取消的候单没有 sid，不能误作上一轮回复。"""
    waiting = next((r for r in rows if r["state"] == "queued"), None)
    prior = last_dispatched(rows)
    if not waiting:
        return None, ""
    if not waiting["watching"]:
        return None, f'队首 {waiting["task"]} 已停用，取消该项后再继续'
    if not prior:
        return None, "等待首单创建会话"
    if not prior["watching"] or prior["state"] in {"stopped", "stopping"}:
        return None, f'前单 {prior["task"]} 已停用或叫停，请核对并取消待派项'
    if prior["state"] == "accepted" and not prior.get("reply"):
        return None, f'前单 {prior["task"]} 已人工验收但没有可核对的交付回复，请核对并取消待派项后重新派单'
    if prior["state"] not in {"delivered", "passed", "reviewed", "accepted"} or not prior.get("reply"):
        return None, f'等待前单 {prior["task"]} 交付，当前状态 {prior["state"]}'
    for row in rows:
        if row.get("sid") and row["state"] not in FINAL and overlaps(row, waiting):
            return None, f'写入范围重叠，等待 {row["task"]} 终审通过'
    return (prior, waiting), ""


def reusable_lane(tasks, task):
    """按最近登记的相近工作选会话，保留仍在创建中的首单。"""
    if task.get("independent") or task.get("fresh"):
        return None
    for row in reversed(tasks):
        if "lane" not in row or row.get("independent") or row.get("fresh") or not same_work(task, row):
            continue
        group = lane_tasks(tasks, row)
        prior = last_dispatched(group) or group[0]
        # 服务中断后可凭成果人工验收，但没有回复编号就无法安全地发送续单。
        if prior["state"] == "accepted" and not prior.get("reply"):
            continue
        if prior["state"] not in {"stopped", "stopping"}:
            return row["lane"]
    return None
