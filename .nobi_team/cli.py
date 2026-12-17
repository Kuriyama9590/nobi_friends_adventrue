"""小队工作台的独立命令行入口。"""

import argparse
import getpass
import json
import math
import re
import sys
import time
import warnings
from datetime import date

import core
import usage


PENDING = {"queued", "running", "cancelling"}
SOURCES = {"pi": "模型任务", "history": "历史试测", "local": "本地演示"}
NOTICE = "题面、附件和适用的经验会发往该员工使用的外部模型服务。请勿提交密钥或隐私信息。"


class UsageError(ValueError):
    """调用者可通过修改参数修正的错误。"""


class Parser(argparse.ArgumentParser):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs, add_help=False, allow_abbrev=False,
                         formatter_class=argparse.RawDescriptionHelpFormatter)
        self._positionals.title = "参数"
        self._optionals.title = "选项"
        self.add_argument("-h", "--help", action="help", help="显示用法并退出")
        self.add_argument("--json", action="store_true", default=argparse.SUPPRESS,
                          help="以 UTF-8 输出 JSON，持续观察时每次更新占一行")

    def format_help(self):
        return super().format_help().replace("usage: ", "用法　", 1)

    def error(self, message):
        # 不回显未知参数，防止误输的密钥出现在终端记录中。
        prefix = "the following arguments are required: "
        reason = "缺少参数 " + message[len(prefix):] if message.startswith(prefix) else "参数不完整或无法识别"
        raise UsageError(f"{reason}。请用 {self.prog} -h 查看用法。")


def output(data, as_json, *, error=False):
    # 外部答复只作为文本显示，过滤响铃和终端控制序列的引导符。
    text = json.dumps(data, ensure_ascii=False) if as_json else re.sub(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]", "", data)
    print(text, file=sys.stderr if error else sys.stdout, flush=True)


def build_parser():
    parser = Parser(prog="team.cmd", description="小队工作台　无需启动桌面端。省略命令时查看当前状态。",
                    epilog=NOTICE + '\n\n示例\n  team.cmd demo\n  team.cmd watch 任务编号\n'
                    '  team.cmd run system --title "检查实现" --task "列出风险" --file game/project.godot\n'
                    '  team.cmd result 任务编号 --json')
    commands = parser.add_subparsers(dest="command", title="命令", metavar="操作")

    def command(name, help_text, description=None):
        return commands.add_parser(name, help=help_text, description=description or help_text)

    def task_id(cmd, optional=False):
        cmd.add_argument("id", nargs="?" if optional else None, metavar="任务编号",
                         help="可从 status 查看" + ("，省略时查看全队" if optional else ""))

    command("workers", "列出员工、分工和模型").add_argument("--all",action="store_true",help="包含已解聘成员")
    add=command("hire","新增成员，使用已配置的模型服务")
    add.add_argument("worker",metavar="成员编号")
    add.add_argument("--name",required=True,metavar="名称")
    add.add_argument("--model",required=True,choices=(core.DS,core.GLM,core.FLASH))
    add.add_argument("--description",required=True,metavar="职责",help="随任务发给模型，不能含隐私")
    for name,desc in (("dismiss","解聘并保留历史记录"),("restore","恢复原成员")):
        command(name,desc).add_argument("worker",metavar="成员编号")
    command("backup", "在工作台目录创建加密的连接备份，密码在终端隐藏输入")
    command("unlock", "用密码恢复缺失的连接，保留本机已配置的连接")
    keys = command("keys", "查看密钥配置，或为当前 Windows 用户保存、清除密钥",
                   "不显示已存密钥。保存时在交互式终端隐藏输入。\n"
                   "team.cmd keys set glm\nteam.cmd keys clear deepseek\n"
                   "清除本机保存的密钥不会修改环境变量。")
    keys.add_argument("action", choices=("set", "clear"), nargs="?", help="保存或清除密钥")
    keys.add_argument("provider", choices=("glm", "deepseek"), nargs="?", help="模型服务")
    task_id(command("status", "查看全队状态或某项任务的进度记录"), optional=True)
    watch = command("watch", "持续查看变化，指定任务后在执行结束时退出",
                    "只输出有变化的状态。按 Ctrl+C 停止观察，不会取消任务。\n"
                    "首次显示已有记录，后续只追加新的事件。指定任务进入待复核或结束状态后退出。超时返回 124。")
    task_id(watch, optional=True)
    watch.add_argument("--interval", type=float, default=2, metavar="秒", help="刷新间隔，默认 2 秒，最短 0.1 秒")
    watch.add_argument("--timeout", type=float, metavar="秒", help="最长观察时间，默认不限")
    demo = command("demo", "派发固定的本地演示，不调用模型")
    demo.add_argument("worker", nargs="?", metavar="员工编号", help="可从 workers 查看")
    for name, desc in (("run", "派发新任务"), ("resume", "续派给原员工")):
        new = command(name, desc, NOTICE + ("\n仅支持有答复的模型任务。默认沿用上次题面、答复和复核意见，不会重发原附件。用 --brief 只带摘要。"
                                           if name == "resume" else ""))
        if name == "run":
            new.add_argument("worker", metavar="员工编号", help="可从 workers 查看")
        else:
            task_id(new)
        new.add_argument("--title", required=name == "run", metavar="标题", help="任务标题，续派时可沿用原题")
        prompt = new.add_mutually_exclusive_group(required=True)
        prompt.add_argument("--task", metavar="需求", help="任务正文")
        prompt.add_argument("--task-file", metavar="路径", help="仓库内的 UTF-8 .md 或 .txt，- 表示标准输入")
        new.add_argument("--file", action="append", metavar="路径", help="发给模型的仓库内附件，可重复指定，最多 8 个")
        new.add_argument("--brief", metavar="摘要", help="发送负责人核对的交接摘要，最多 3000 字符，替代上一轮全部正文和复核意见")
        memory=new.add_mutually_exclusive_group()
        memory.add_argument("--lesson", dest="lessons", action="append", metavar="经验编号", help="只带指定的全员或本人经验，可重复")
        memory.add_argument("--no-lessons", dest="lessons", action="store_const", const=[], help="本单不带历史经验")

    task_id(command("cancel", "申请取消排队中或执行中的任务"))
    task_id(command("result", "查看答复和复核意见，JSON 还包含完整任务记录"))
    review = command("review", "复核任务并记录意见")
    task_id(review)
    review.add_argument("decision", choices=("approve", "reject"), help="approve 通过，reject 退回")
    review.add_argument("--note", default="", metavar="意见", help="复核说明")
    report = command("usage", "按日期、员工、模型和来源筛选词元用量",
                     "以本地完成日期为准，未完成时按创建日期。日期范围含首尾两天，可只指定一端。\n"
                     "模型任务、历史试测和本地演示分开汇总。缓存命中计入输入，思考词元计入输出。\n"
                     "team.cmd usage --from 2026-12-01 --to 2026-12-16 --worker system --source pi")
    report.add_argument("--date", type=calendar_day, metavar="年-月-日", help="仅看指定日期，如 2026-12-16")
    report.add_argument("--from", dest="start", type=calendar_day, metavar="年-月-日", help="起始日期")
    report.add_argument("--to", dest="end", type=calendar_day, metavar="年-月-日", help="结束日期")
    report.add_argument("--worker", metavar="员工编号", help="可从 workers 查看")
    report.add_argument("--model", metavar="模型编号", help="完整模型编号，可从 workers 查看")
    report.add_argument("--source", choices=SOURCES, help="pi 模型任务，history 历史试测，local 本地演示")
    limits = command("limits", "查看和调整用量限额、并发数，暂停或恢复模型任务",
                     "不加选项时仅查看。全队和各服务分别限额，按本机模型任务已报告的输入和输出总量计算。\n"
                     "历史试测和本地演示不占额度。到限或暂停时新任务等待，已开始的任务继续执行，可能超出限额。\n"
                     "team.cmd limits --daily 100000 --concurrency 2\n"
                     "team.cmd limits --scope glm --pause\nteam.cmd limits --scope glm --resume")
    limits.add_argument("--scope", choices=usage.SCOPES, default="all", help="限额与暂停的范围，默认全队")
    limits.add_argument("--daily", type=int, metavar="词元数", help="每日限额，0 表示不限")
    limits.add_argument("--monthly", type=int, metavar="词元数", help="每月限额，0 表示不限")
    limits.add_argument("--concurrency", type=int, metavar="数量", help=f"全队共用的并发数，范围 1 至 {usage.MAX_CONCURRENCY}")
    switch = limits.add_mutually_exclusive_group()
    switch.add_argument("--pause", dest="paused", action="store_const", const=True, help="暂停接手新的模型任务")
    switch.add_argument("--resume", dest="paused", action="store_const", const=False, help="解除暂停，仍受限额约束")
    lessons = command("lessons", "列出全部经验，或查看适用于指定员工的经验")
    lessons.add_argument("worker", nargs="?", metavar="员工编号", help="含全员经验")
    learn = command("learn", "保存已核实的经验供后续任务使用",
                    "只保存经复核且允许发给外部模型的内容。任务会按可用篇幅优先带入最近的适用经验。")
    learn.add_argument("--title", required=True, metavar="标题", help="经验标题")
    learn.add_argument("--body", required=True, metavar="正文", help="原因与避免方法")
    learn.add_argument("--worker", default="", metavar="员工编号", help="仅供这位员工使用，默认全员")
    learn.add_argument("--task", default="", metavar="任务编号", help="经验来自哪项任务")
    command("forget", "删除一条经验").add_argument("id", metavar="经验编号", help="可从 lessons 查看")
    parser.set_defaults(command="status", id=None)
    return parser


def calendar_day(value):
    try:
        day = date.fromisoformat(value)
        if day.isoformat() == value:
            return day
    except ValueError:
        pass
    raise UsageError("请按年-月-日输入有效日期，例如 2026-12-16。")


def stamp(timestamp):
    return time.strftime("%m-%d %H:%M:%S", time.localtime(timestamp))


def summary(task):
    state = core.STATUS.get(task["status"], task["status"])
    source = SOURCES.get(task["source"], task["source"])
    if task["stage"] and task["stage"] != state:
        state += " · " + task["stage"]
    return f'{task["id"]}  {state}  {task["worker"]} · {source}  {task["title"]}  {stamp(task["updated"])}'


def describe(task, *, result=False):
    tokens = "尚未报告用量"
    if task["source"] == "local":
        tokens = "未调用模型"
    elif task["metered"]:
        tokens = f'输入 {task["input"]:,}　输出 {task["output"]:,}'
        if task["cached"] is not None:
            tokens += f'　缓存命中 {task["cached"]:,}'
        if task["thinking"] is not None:
            tokens += f'　其中思考 {task["thinking"]:,}'
    lines = [summary(task), f'{task["model"]}　{tokens}']
    if task["parent"]:
        lines.append(f'原任务　{task["parent"]}')
    if len(task.get("session",()))>1:
        lines.append("会话链　"+" → ".join(task["session"]))
    if task.get("brief"):
        lines.append("交接摘要（不带旧对话）　"+task["brief"])
    if not result:
        if task["files"]:
            lines.append("附件　" + "、".join(task["files"]))
        if task["lessons"]:
            lines.append("已带入经验　" + "、".join(task["lessons"]))
        lines.extend(f'{stamp(event["time"])}　{event["stage"]}　{event["message"]}' for event in task["events"])
    if task["error"]:
        lines.append("错误　" + task["error"])
    if task["note"]:
        lines.append("复核意见　" + task["note"])
    if result:
        lines.extend(["", task["answer"] or "尚无答复。"])
    elif task["answer"]:
        lines.append(f'查看答复　team.cmd result {task["id"]}')
    return "\n".join(lines)


def overview(state):
    tasks = state["tasks"]
    busy = sum(t["status"] in {"running", "cancelling"} for t in tasks)
    waiting = sum(t["status"] == "queued" for t in tasks)
    review = sum(t["status"] == "review" for t in tasks)
    lines = [f'小队工作台　执行 {busy}/{state["limit"]}　排队 {waiting}　待复核 {review}　共 {len(tasks)} 项']
    if not tasks:
        lines.append("还没有任务。用 team.cmd workers 查看分工，或用 team.cmd demo 体验本地队列。")
    else:
        for i, task in enumerate(tasks):
            if i < 12 or task["status"] in PENDING or task["status"] == "review":
                lines.append(summary(task))
        if len(lines) - 1 < len(tasks):
            lines.append("用 team.cmd status --json 查看全部记录。")
    return "\n".join(lines)


def observe(args, as_json):
    watch = args.command == "watch"
    if watch and (not math.isfinite(args.interval) or args.interval < 0.1):
        raise UsageError("刷新间隔至少为 0.1 秒。")
    if watch and args.timeout is not None and (not math.isfinite(args.timeout) or args.timeout <= 0):
        raise UsageError("观察时间必须为正数。")
    deadline = time.monotonic() + args.timeout if watch and args.timeout else None
    previous = None
    while True:
        state = core.detail(args.id) if args.id else core.snapshot()
        if state != previous:
            update = state
            if args.id and previous:
                update = dict(state, events=state["events"][len(previous["events"]):])
            if as_json:
                hidden = {"prompt", "answer"} if args.id else {"lessons"}
                output({k: v for k, v in update.items() if k not in hidden}, True)
            else:
                output(describe(update) if args.id else overview(update), False)
            previous = state
        if not watch or (args.id and state["status"] not in PENDING):
            return 0
        delay = args.interval
        if deadline is not None:
            delay = min(delay, deadline - time.monotonic())
            if delay <= 0:
                output({"error": "观察超时"} if as_json else "观察超时，未取消任务。", as_json, error=True)
                return 124
        time.sleep(delay)


def usage_rows(args):
    if args.date and (args.start or args.end):
        raise UsageError("--date 与 --from、--to 不能同时使用。")
    if args.start and args.end and args.start > args.end:
        raise UsageError("起始日期不能晚于结束日期。")
    start, end = args.date or args.start, args.date or args.end
    state = core.snapshot()
    tasks = state["tasks"]
    workers = state["workers"]
    if args.worker is not None and args.worker not in ({w["id"] for w in workers} | {t["worker"] for t in tasks}):
        raise UsageError("员工编号无效，请用 team.cmd workers 查看。")
    if args.model is not None and args.model not in ({w["model"] for w in workers} | {t["model"] for t in tasks}):
        raise UsageError("找不到这个模型，请用 team.cmd workers 查看完整编号。")

    groups = {}
    for task in tasks:
        if args.worker and task["worker"] != args.worker:
            continue
        if args.model and task["model"] != args.model:
            continue
        if args.source and task["source"] != args.source:
            continue
        if start or end:
            day = date.fromtimestamp(task["finished"] if task["finished"] is not None else task["created"])
            if (start and day < start) or (end and day > end):
                continue
        key = task["source"], task["model"]
        row = groups.setdefault(key, dict(source=key[0], model=key[1], tasks=0, metered_count=0,
                                          input=0, output=0, total=0, cached=None, cached_count=0,
                                          cached_input=0, cache_rate=None, thinking=None, thinking_count=0))
        row["tasks"] += 1
        if not task["metered"] or task["source"] == "local":
            continue
        row["metered_count"] += 1
        row["input"] += task["input"]
        row["output"] += task["output"]
        row["total"] += task["input"] + task["output"]
        if task["cached"] is not None:
            row["cached"] = (row["cached"] or 0) + task["cached"]
            row["cached_count"] += 1
            row["cached_input"] += task["input"]
        if task["thinking"] is not None:
            row["thinking"] = (row["thinking"] or 0) + task["thinking"]
            row["thinking_count"] += 1
    for row in groups.values():
        if not row["metered_count"] and row["source"] != "local":
            row["input"] = row["output"] = row["total"] = None
        if row["cached_input"]:
            row["cache_rate"] = row["cached"] / row["cached_input"]
        elif not row["cached_count"]:
            row["cached_input"] = None
    return list(groups.values())


def usage_text(rows):
    lines = []
    for r in rows:
        source = SOURCES.get(r["source"], r["source"])
        label = f'{source}　{r["model"]}　{r["tasks"]} 项'
        if r["source"] == "local":
            lines.append(label + "　未调用模型")
            continue
        if not r["metered_count"]:
            lines.append(label + "　用量未报告")
            continue
        cached = "未报告"
        if r["cached"] is not None:
            rate = r["cache_rate"]
            ratio = ""
            if rate is not None:
                if 0 < rate < 0.001:
                    ratio = "，低于 0.1%"
                elif 0.999 < rate < 1:
                    ratio = "，高于 99.9%"
                else:
                    ratio = f"，{rate:.1%}"
            cached = f'{r["cached"]:,} / {r["cached_input"]:,}（{r["cached_count"]} 项有记录{ratio}）'
        thinking = "未报告" if r["thinking"] is None else f'{r["thinking"]:,}（{r["thinking_count"]} 项有记录）'
        lines.append(f'{label}，其中 {r["metered_count"]} 项有用量　输入 {r["input"]:,}　输出 {r["output"]:,}'
                     f'　合计 {r["total"]:,}\n  输入中缓存命中 {cached}　输出中思考 {thinking}')
    return "\n".join(lines) or "还没有用量记录。"


def manage_limits(args):
    if all(v is None for v in (args.daily, args.monthly, args.paused, args.concurrency)):
        return usage.limits()
    try:
        return usage.update(scope=args.scope, daily=args.daily, monthly=args.monthly,
                            paused=args.paused, concurrency=args.concurrency)
    except ValueError as exc:
        raise UsageError(str(exc)) from None


def limits_text(config):
    def cap(value):
        return f"{value:,}" if value else "不限"

    lines = [f'全队并发数 {config["concurrency"]}　仅计本机模型任务已报告的输入和输出词元']
    for scope, data in config["scopes"].items():
        reason = "　" + data["reason"] if data["reason"] else ""
        lines.append(f'{usage.SCOPES[scope]}　今日 {data["today"]:,} / {cap(data["daily"])}'
                     f'　本月 {data["month"]:,} / {cap(data["monthly"])}{reason}')
    return "\n".join(lines)


def manage_keys(args):
    if args.action:
        if not args.provider:
            raise UsageError("请指定服务 glm 或 deepseek。")
        value = ""
        if args.action == "set":
            if not sys.stdin.isatty() or not sys.stderr.isatty():
                raise UsageError("请在交互式终端隐藏输入密钥，不能用命令行参数或管道传入。")
            with warnings.catch_warnings():
                warnings.simplefilter("error", getpass.GetPassWarning)
                try:
                    value = getpass.getpass(f"请输入 {args.provider} 密钥（不回显）　").strip()
                except (getpass.GetPassWarning, EOFError):
                    raise UsageError("无法隐藏输入，密钥未更改。") from None
            if not value:
                raise UsageError("密钥不能为空。要清除请用 keys clear。")
        core.set_key(args.provider, value)
    return core.snapshot()["keys"]


def submit(args):
    if args.command == "demo":
        return core.demo(args.worker)
    if args.task_file == "-":
        try:
            # 正文限 64,000 字，多读一个字检查超长，另留一个位置容纳 BOM。
            prompt = sys.stdin.read(64_002).removeprefix("\ufeff")
        except UnicodeDecodeError:
            raise UsageError("请用 UTF-8 编码传入任务正文。") from None
    elif args.task_file is not None:
        prompt = core.read_prompt_file(args.task_file)
    else:
        prompt = args.task
    if not prompt.strip():
        raise UsageError("任务正文不能为空。")
    if args.command == "resume":
        parent = core.detail(args.id)
        if parent["source"] != "pi" or not parent["answer"]:
            raise UsageError("只能续派已有答复的模型任务。")
        worker = parent["worker"]
        title = parent["title"] if args.title is None else args.title
    else:
        worker, title = args.worker, args.title
    return core.submit(worker, title, prompt, files=args.file, parent=args.id,brief=args.brief,lessons=args.lessons)


def execute(args, as_json):
    def send(data, text):
        output(data if as_json else text, as_json)

    command = args.command
    if command in ("backup", "unlock"):
        from migration import interactive
        message = interactive(command)
        send({"result": message}, message)
        return 0
    if command in ("status", "watch"):
        return observe(args, as_json)
    if command in ("hire","dismiss","restore"):
        if command=="hire":
            core.hire(args.worker,args.name,args.model,args.description)
        else:
            core.set_active(args.worker,command=="restore")
        send({"id":args.worker,"active":command!="dismiss"},args.worker+(" 已解聘，保留记录。" if command=="dismiss" else " 已在岗。"))
    elif command == "workers":
        workers = core.workers(args.all)
        send(workers, "\n".join(
            f'{w["id"]}　{w["name"]}　{w["model"]}　{"已解聘" if not w["active"] else "已配置" if w["ready"] else "缺少密钥"}\n  {w["description"]}'
            for w in workers))
    elif command == "keys":
        keys = manage_keys(args)
        message = "\n".join(f'{k}　{"已配置" if ready else "未配置"}' for k, ready in keys.items())
        if args.action == "clear" and keys.get(args.provider):
            message += "\n已清除本机保存的密钥，环境变量仍然生效。"
        send(keys, message)
    elif command in ("run", "resume", "demo"):
        if not as_json and command != "demo":
            output(NOTICE, False)
        task = submit(args)
        send({"id": task}, f"已派发任务 {task}。用 team.cmd watch {task} 查看进度。")
    elif command == "result":
        task = core.detail(args.id)
        send(task, describe(task, result=True))
    elif command == "cancel":
        core.cancel(args.id)
        send({"id": args.id, "ok": True}, f"已申请取消任务 {args.id}。")
    elif command == "review":
        approved = args.decision == "approve"
        core.review(args.id, approved, args.note)
        send({"id": args.id, "approved": approved}, f'任务 {args.id} {"已通过" if approved else "已退回"}。')
    elif command == "usage":
        rows = usage_rows(args)
        send(rows, usage_text(rows))
    elif command == "limits":
        config = manage_limits(args)
        send(config, limits_text(config))
    elif command == "lessons":
        state = core.snapshot()
        rows = state["lessons"]
        if args.worker:
            if args.worker not in {w["id"] for w in state["workers"]}:
                raise UsageError("员工编号无效，请用 team.cmd workers 查看。")
            rows = [r for r in rows if not r["worker"] or r["worker"] == args.worker]
        send(rows, "\n".join(
            f'{r["id"]}　{r["worker"] or "全员"}　{r["title"]}　{r["task"]}\n{r["body"]}' for r in rows
        ) or "还没有适用的经验。")
    elif command == "learn":
        lesson = core.learn(args.title, args.body, args.worker, args.task)
        send({"id": lesson}, f"已保存经验 {lesson}，后续任务会优先带入最近的适用经验。")
    elif command == "forget":
        core.forget(args.id)
        send({"id": args.id, "ok": True}, f"已删除经验 {args.id}。")
    return 0


def main(argv):
    as_json = "--json" in argv
    try:
        args = build_parser().parse_args(argv)
        return execute(args, getattr(args, "json", False))
    except KeyboardInterrupt:
        return 130
    except BrokenPipeError:
        return 1
    except Exception as exc:
        message = str(exc) or "操作失败。"
        output({"error": message} if as_json else "错误　" + message, as_json, error=True)
        return 2 if isinstance(exc, UsageError) else 1


if __name__ == "__main__":
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")
    raise SystemExit(main(sys.argv[1:]))
