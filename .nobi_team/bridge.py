"""小队工作台的 Pi 单次调用。仅回传阶段、最终答复和令牌计数。"""
from __future__ import annotations

import base64
import json
import os
from pathlib import Path
from queue import Empty, Queue
import re
import shutil
import subprocess
import tempfile
import threading
import time
from urllib.request import getproxies
from typing import Callable

import win32api
import win32con
import win32job

_HOME = Path(__file__).resolve().parent
_PI = _HOME / "runtime/node_modules/@earendil-works/pi-coding-agent/dist/bundle/cli.js"
_EXTENSION = _HOME / "pi_extension.ts"
_RUNS = _HOME / "data/pi"
_GLM = "https://open.bigmodel.cn/api/coding/paas/v4"
_MODELS = {
    "glm-5.4": (_GLM, 512_000, 120_000),
    "glm-5.3-flash": (_GLM, 1_000_000, 120_000),
    "deepseek-v4.1-flash-1214": ("https://api.ginka.cloud/v1", 1_000_000, 65_536),
}
_TIMEOUT = 3600
_HEARTBEAT = 15


def context_window(model: str):
    return _MODELS[model][1] if model in _MODELS else None

def _provider(model: str) -> dict:
    endpoint, context, limit = _MODELS[model]
    return {
        "baseUrl": endpoint, "api": "openai-completions", "apiKey": "$NOBI_PI_KEY",
        "compat": {
            "supportsStore": False, "supportsDeveloperRole": False,
            "supportsReasoningEffort": True, "maxTokensField": "max_tokens",
            "thinkingFormat": "deepseek" if model.startswith("deepseek") else "zai",
        },
        "models": [{
            "id": model, "name": model, "input": ["text", "image"],
            "reasoning": True, "thinkingLevelMap": {"max": "max"},
            "contextWindow": context, "maxTokens": limit,
            "cost": {"input": 0, "output": 0, "cacheRead": 0, "cacheWrite": 0},
        }],
    }


def _environment(folder: Path, model: str, key: str) -> dict:
    # Pi 自带的 EnvHttpProxyAgent 读取代理及绕过规则。只传本次提供方的凭据。
    allowed = {
        "SYSTEMROOT", "SYSTEMDRIVE", "WINDIR", "COMSPEC", "PATH", "PATHEXT",
        "PROCESSOR_ARCHITECTURE", "NUMBER_OF_PROCESSORS", "OS",
        "HTTP_PROXY", "HTTPS_PROXY", "NO_PROXY",
    }
    env = {k: v for k, v in os.environ.items() if k.upper() in allowed}
    # 从资源管理器双击 GUI 时，可能只有 Windows 的用户代理配置。
    if not env.get("HTTPS_PROXY") and not env.get("HTTP_PROXY"):
        for scheme, url in getproxies().items():
            if scheme in {"https","http"} and url.startswith(("http://","https://")):
                env[scheme.upper()+"_PROXY"] = url
    for k in ("TMP", "TEMP", "HOME", "USERPROFILE", "LOCALAPPDATA", "APPDATA",
              "PI_CODING_AGENT_DIR"):
        env[k] = str(folder)
    env.update(PI_OFFLINE="1", NO_COLOR="1", NOBI_PI_KEY=key,
               NOBI_PI_PROVIDER=json.dumps(_provider(model)))
    settings = {
        "compaction": {"enabled": False}, "cacheWarming": "off",
        "httpIdleTimeoutMs": _TIMEOUT * 1000,
        "retry": {"enabled": False, "provider": {"maxRetries": 0, "timeoutMs": _TIMEOUT * 1000}},
    }
    (folder / "settings.json").write_text(json.dumps(settings), encoding="utf-8")
    return env


def _image(path: str) -> dict:
    data = Path(path).read_bytes()
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        mime = "image/png"
    elif data.startswith(b"\xff\xd8\xff"):
        mime = "image/jpeg"
    elif data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        mime = "image/webp"
    else:
        raise RuntimeError("附件不是可识别的 PNG、JPEG 或 WebP 图片。")
    url = f"data:{mime};base64," + base64.b64encode(data).decode("ascii")
    return {"type": "image_url", "image_url": {"url": url}}


def _job(pid: int):
    # 即使调度器意外退出，Windows 也会在作业句柄关闭时清理整个子进程树。
    job = win32job.CreateJobObject(None, "")
    info = win32job.QueryInformationJobObject(job, win32job.JobObjectExtendedLimitInformation)
    info["BasicLimitInformation"]["LimitFlags"] |= win32job.JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
    win32job.SetInformationJobObject(job, win32job.JobObjectExtendedLimitInformation, info)
    handle = win32api.OpenProcess(win32con.PROCESS_TERMINATE | win32con.PROCESS_SET_QUOTA, False, pid)
    try:
        win32job.AssignProcessToJobObject(job, handle)
    finally:
        handle.Close()
    return job


def _failure(message: dict) -> str:
    # 服务端错误正文可能回显请求或密钥，只映射到工作台自己的固定提示。
    status = message.get("workbench", {}).get("status")
    if status in (401, 403):
        return "模型服务拒绝访问，请检查密钥及模型使用权限。"
    if status == 402:
        return "模型服务提示额度不足。"
    if status == 429:
        return "模型服务限流或额度用尽，请稍后重试。"
    if status in (400, 413, 422):
        return "模型服务未接受请求，请检查题面长度、模型和图片格式。"
    if status == 404:
        return "模型服务未找到指定接口或模型。"
    if isinstance(status, int) and 400 <= status <= 599:
        return f"模型服务请求失败（HTTP {status}）。"
    if message.get("stopReason") == "length":
        return "回复达到模型输出上限，未能完整交付，请拆分任务。"
    if message.get("stopReason") == "toolUse":
        return "模型尝试调用工具，已阻止。请让它直接输出结果。"
    return "模型未完成回复，请检查网络、代理与服务状态后重试。"


def _record_usage(frame: dict, usage_out: dict):
    """Pi 的流式计数是累积快照。仅保留已上报的数字，避免重复相加。"""
    usage = frame.get("usage")
    if not isinstance(usage, dict):
        return
    reported = frame.get("workbench", {})

    def count(name):
        n = usage.get(name)
        return n if type(n) is int and 0 <= n < 2**53 else 0

    hits = count("cacheRead")
    # Pi 的 input 已扣除缓存读写，output 已包含思考量。
    tokens = {
        "input": count("input") + hits + count("cacheWrite"),
        "output": count("output"),
        "cached": hits,
        "thinking": count("reasoning"),
    }
    for field, number in tokens.items():
        marker = "cacheReported" if field == "cached" else field + "Reported"
        if number or reported.get(marker):
            usage_out[field] = number
            usage_out["metered"] = True


def _result(message: dict, key: str, usage_out: dict) -> dict:
    _record_usage(message, usage_out)
    if message.get("stopReason") != "stop":
        raise RuntimeError(_failure(message))
    answer = "".join(p["text"] for p in message["content"] if p.get("type") == "text")
    # 某些兼容服务把思考段混入普通文本。截断的思考段也不能进入任务记录。
    answer = re.sub(r"<(think|thinking|reasoning)\b[^>]*>.*?(?:</\1\s*>|\Z)", "",
                    answer, flags=re.I | re.S).strip()
    for secret in [key, *(s for s in key.split(".") if len(s) >= 8)]:
        answer = answer.replace(secret, "[已隐藏]")
    if not answer:
        raise RuntimeError("模型没有返回可交付的答复。")
    return {"answer": answer, **usage_out}


def _read(proc, body: bytes, updates: Queue, key: str, usage_out: dict):
    # 始终在独立线程读写管道，等待首个令牌或传输大图时主线程仍可取消。
    try:
        with proc.stdin:
            proc.stdin.write(body)
        stage = ""
        for line in proc.stdout:
            item = json.loads(line)
            kind = item.get("type")
            if kind == "message_update":
                _record_usage(item, usage_out)
                event = item["assistantMessageEvent"]["type"]
                if event in ("thinking_start", "thinking_delta") and not stage:
                    stage = "思考中"
                    updates.put((stage, "模型正在思考。"))
                elif event in ("text_start", "text_delta") and stage != "作答中":
                    stage = "作答中"
                    updates.put((stage, "模型正在生成答复。"))
            elif kind == "message_end" and item["message"].get("role") == "assistant":
                updates.put(("result", _result(item["message"], key, usage_out)))
            elif kind == "agent_start":
                updates.put(("等待响应", "已向模型提交任务，等待响应。"))
    except RuntimeError as exc:
        updates.put(("error", str(exc)))
    except Exception:
        updates.put(("error", "未能读取 Pi 的回复，请检查运行环境和网络。"))
    finally:
        updates.put(("end", None))


def _invoke(proc, body, key, emit, cancelled, usage_out):
    job = None
    reader = None
    started = last = time.monotonic()
    updates = Queue()
    stage = "启动中"
    result = None
    try:
        job = _job(proc.pid)
        reader = threading.Thread(target=_read, args=(proc, body, updates, key, usage_out), daemon=True)
        reader.start()
        while True:
            if cancelled():
                raise RuntimeError("已取消任务。")
            now = time.monotonic()
            if now - started >= _TIMEOUT:
                raise RuntimeError("模型回复超时，已停止本次调用。")
            if now - last >= _HEARTBEAT:
                emit(stage, f"{stage}，已用时 {int(now - started)} 秒。")
                last = now
            try:
                kind, value = updates.get(timeout=0.25)
            except Empty:
                continue
            if kind == "error":
                raise RuntimeError(value)
            if kind == "result":
                result = value
            elif kind == "end":
                if result is None or proc.wait(timeout=5) != 0:
                    raise RuntimeError("Pi 未能正常完成任务，请检查模型配置及运行环境。")
                return result
            else:
                stage = kind
                emit(stage, value)
                last = time.monotonic()
    finally:
        if job is not None:
            job.Close()
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        if reader is not None and reader.is_alive():
            reader.join()


def run(model: str, key: str, prompt: str, images: list[str],
        emit: Callable[[str, str], None], cancelled: Callable[[], bool],
        usage_out: dict | None = None) -> dict:
    """失败或取消时，调用方仍可从 usage_out 读取此前收到的统计，缺失值为 None。"""
    if usage_out is None:
        usage_out = {}
    usage_out.update(metered=False, input=None, output=None, cached=None, thinking=None)
    if model not in _MODELS:
        raise RuntimeError("未配置此模型。")
    if not key or not key.strip():
        raise RuntimeError("请先配置该模型的密钥。")
    packaged = _HOME / "portable/node.exe"
    node = str(packaged) if packaged.is_file() else shutil.which("node.exe")
    if not node or not _PI.is_file() or not _EXTENSION.is_file():
        raise RuntimeError("未找到 Node.js 或小队工作台的 Pi 运行环境。")
    if cancelled():
        raise RuntimeError("已取消任务。")
    args = [
        node, str(_PI), "--offline", "--no-session", "--no-approve", "--no-mcp",
        "--no-extensions", "--no-skills", "--no-themes", "--no-prompt-templates",
        "--no-context-files", "--no-tools", "-e", str(_EXTENSION),
        "--provider", "nobi-workbench", "--model", model, "--thinking", "max",
        "--system-prompt", "小队工作台", "--mode", "json", "--print",
    ]
    try:
        emit("启动中", "正在启动独立的 Pi 进程。")
        content = [{"type": "text", "text": prompt}, *map(_image, images)] if images else prompt
        body = json.dumps(content, ensure_ascii=False).encode("utf-8")
        _RUNS.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=_RUNS) as tmp:
            env = _environment(Path(tmp), model, key.strip())
            with subprocess.Popen(
                args, cwd=tmp, env=env, creationflags=subprocess.CREATE_NO_WINDOW,
                stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            ) as proc:
                return _invoke(proc, body, key.strip(), emit, cancelled, usage_out)
    except RuntimeError:
        raise
    except Exception:
        raise RuntimeError("Pi 调用失败，请检查图片、运行环境和本机权限。") from None
