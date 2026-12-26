"""Run an approved winter prop in MCP for Blender 2.7.0. No local Blender instance.

The command is private to one stdio client. The MCP library, its safe-mode checks and the
Blender add-on stay unmodified. We replace only the connection, using a short-lived SSH pipe.
Set WINTER_PROFILE to a private JSON file outside the source tree. See README.md.
"""
import argparse
import asyncio
import hashlib
import importlib.metadata
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
SLOTS={"east":"2-8,10-11,42-48,50-51", "west":"9,12-19,40,52-59",
       "north":"22-30,62-70","south":"31-39,71-79"}
TASKS=("mill","player","post","radio","sewing","lamp","musicbox","interior","objects","till",
       "sofa","cabinet","snow","exterior","counter","parquet")
SAFE={"BLENDER_MCP_SAFE_MODE":"true","BLENDER_MCP_DISABLE_TELEMETRY":"true",
      "DISABLE_TELEMETRY":"true","PYTHONDONTWRITEBYTECODE":"1","PYTHONUTF8":"1"}


def digest(b):
    return hashlib.sha256(b).hexdigest()


def recipe(key):
    lib=(ROOT/"form.py").read_text(encoding="utf8")
    art=(ROOT/f"hero_{key}.py").read_text(encoding="utf8")
    return lib+"\n"+art+f'\nbpy.context.view_layer.update()\nbpy.context.scene["made_by_mcp"]="{key}"\nprint("MCP_BUILT {key}",len(bpy.context.scene.objects))\n'


def parse():
    os.environ.update(SAFE)
    p=argparse.ArgumentParser()
    p.add_argument("key",choices=TASKS)
    p.add_argument("job")
    p.add_argument("--slot",choices=SLOTS,default="south")
    p.add_argument("--size",type=int,default=1000)
    p.add_argument("--samples",type=int,default=14)
    p.add_argument("--shots",default="main,back")
    p.add_argument("--stdio",action="store_true")
    a=p.parse_args()
    if (not re.fullmatch("[a-z0-9_]{3,34}",a.job) or not 256<=a.size<=2048 or
            not 1<=a.samples<=40 or not 1<=len(a.shots.split(","))<=5 or
            set(a.shots.split(","))-{"main","back","top","front","side","none"}):
        p.error("Invalid job, view or workload")
    if importlib.metadata.version("mcp-for-blender")!="2.7.0":
        raise RuntimeError("This transport is tested against 2.7.0")
    f=Path(os.environ["WINTER_PROFILE"]).resolve(strict=True)
    cfg=json.loads(f.read_text(encoding="utf-8-sig"))
    if (not re.fullmatch(r"/[a-zA-Z0-9/_-]+",cfg["work"]) or
            not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.@-]+",cfg["host"]) or
            not re.fullmatch(r"[a-zA-Z0-9_-]+",cfg["run"])):
        raise ValueError("Invalid private worker profile")
    a.profile=f
    a.cfg=cfg
    a.code=recipe(a.key)
    a.sha=digest(a.code.encode())
    from blender_mcp.safe_mode import validate_code, safe_mode_enabled
    if not safe_mode_enabled():raise RuntimeError("MCP safe mode is required")
    validate_code(a.code)
    return a


def ssh_command(a):
    cfg=a.cfg
    run=cfg["run"]
    body=f"""
set -eu
umask 077
export W="$PWD" OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1 PYTHONDONTWRITEBYTECODE=1
export PATH="$PWD/opt/tools/bin:/usr/bin:/bin:/usr/sbin" LANG=C.UTF-8 LC_ALL=C.UTF-8
export DISABLE_TELEMETRY=true BLENDER_MCP_DISABLE_TELEMETRY=true BLENDER_MCP_SAFE_MODE=true
unset DISPLAY WAYLAND_DISPLAY XAUTHORITY LD_LIBRARY_PATH LD_PRELOAD PYTHONPATH
test "$(cat .worker)" = winter-050
source tools/env
use_run {run}
export WD="$R/work/studio_{a.job}"
mkdir -m 700 "$WD"
export HOME="$R/tmp/session_{a.job}" BTHREADS=12 PIXELS={a.size} SAMPLES={a.samples} SHOTS={a.shots}
export XDG_DATA_HOME="$HOME/data" XDG_CONFIG_HOME="$HOME/config" XDG_CACHE_HOME="$HOME/cache" XDG_RUNTIME_DIR="$HOME" TMPDIR="$HOME"
mkdir -m 700 "$HOME"
cd "$R/tools"
echo "{digest((ROOT/'mcp_host.py').read_bytes())}  mcp_host.py" | sha256sum -c - >/dev/null
echo "{digest((ROOT/'studio.py').read_bytes())}  studio.py" | sha256sum -c - >/dev/null
echo "cf957619f04998be726da94d8b6407f6ff0802715b7302b85cfd13b96938c6eb  blender_mcp.py" | sha256sum -c - >/dev/null
{"echo '"+digest((ROOT/'snow_model.py').read_bytes())+"  snow_model.py' | sha256sum -c - >/dev/null" if a.key=="snow" else ""}
cd "$W"
exec timeout 600 /bin/bash tools/blender --offline-mode --disable-autoexec --python-exit-code 1 --python "$R/tools/mcp_host.py" -- {a.key} {a.sha}
"""
    w=cfg["work"]
    remote=f'set -eu; cd {w}; test "$(pwd -P)" = {w}; exec /bin/bash tools/cpus {SLOTS[a.slot]} /bin/bash --noprofile --norc -c '+shlex.quote(body)
    return ["ssh","-T","-o","BatchMode=yes","-o","ForwardAgent=no","-o","ClearAllForwardings=yes",
            "-o","ConnectTimeout=15","-o","ServerAliveInterval=15","-o","ServerAliveCountMax=4",cfg["host"],remote]


class Job:
    def __init__(self,a):
        self.a=a
        self.proc=subprocess.Popen(ssh_command(a),stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                                   creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
        self.sock=self.proc.stdin
        self.ready=self.read()
        if self.ready.get("ready")!=a.key or not 0<self.ready["cpus"]<=18:
            self.disconnect()
            raise RuntimeError("Worker did not confirm the requested slot")

    def disconnect(self):
        if self.sock is not None:
            self.sock.close()
            self.sock=None
        try:self.proc.wait(timeout=8)
        except subprocess.TimeoutExpired:
            self.proc.terminate()
            self.proc.wait(timeout=5)

    def read(self):
        from collections import deque
        tail=deque(maxlen=15)
        while True:
            line=self.proc.stdout.readline()
            if not line:raise ConnectionError("Worker ended (%s)\n"%self.proc.wait()+"\n".join(tail))
            if line.startswith(b"WINTER_MCP "):
                return json.loads(line[len(b"WINTER_MCP "):])
            tail.append(line.decode("utf8","replace").strip()[:280])

    def send_command(self,command_type,params=None,read_only=False):
        if command_type not in ("get_scene_info","execute_code","publish","ping"):
            raise ValueError("Unavailable for this work order")
        if command_type=="execute_code" and params!={"code":self.a.code}:
            raise ValueError("Only the exact project recipe is allowed")
        msg=json.dumps({"type":command_type,"params":params or {}}).encode("ascii")+b"\n"
        self.sock.write(msg)
        self.sock.flush()
        resp=self.read()
        if resp.get("status")!="success":
            raise RuntimeError(resp.get("message","No successful reply")[:1400])
        if command_type=="publish" and self.proc.wait(timeout=30)!=0:
            raise RuntimeError("Failed to close Blender cleanly")
        return resp["result"]


def serve(a):
    from blender_mcp import server
    conn=Job(a)
    server._blender_connection=conn

    @server.mcp.tool()
    def winter_inspect() -> str:
        """Read the current scene through the add-on, without running any extra Python."""
        return json.dumps({"worker":conn.ready,"scene":conn.send_command("get_scene_info")},ensure_ascii=False)

    @server.mcp.tool()
    def winter_publish() -> str:
        """Save and reopen this unique job, validate geometry, then render only the requested views."""
        return json.dumps(conn.send_command("publish"),ensure_ascii=False)

    try:server.mcp.run(transport="stdio")
    finally:conn.disconnect()


async def build(a):
    from mcp import ClientSession,StdioServerParameters
    from mcp.client.stdio import stdio_client
    env={k:os.environ[k] for k in ("LOCALAPPDATA","APPDATA","TEMP","TMP","SYSTEMROOT","PATH",
                                   "USERPROFILE","HOMEDRIVE","HOMEPATH","WINTER_PROFILE","PROGRAMDATA","WINDIR",
                                   "SYSTEMDRIVE","PROGRAMFILES","COMSPEC","USERNAME","USERDOMAIN",
                                   "ALLUSERSPROFILE","PATHEXT") if k in os.environ}
    env.update(SAFE)
    opts=StdioServerParameters(command=sys.executable,args=["-B","-X","utf8",str(Path(__file__).resolve()),
                            *sys.argv[1:],"--stdio"],env=env)
    local=a.profile.parent/("receipt_"+a.job)
    local.mkdir()
    log=(local/"mcp.log").open("x",encoding="utf8")
    with log:
        async with stdio_client(opts,errlog=log) as (reader,writer):
            async with ClientSession(reader,writer) as session:
                await session.initialize()
                names=[t.name for t in (await session.list_tools()).tools]
                if not {"execute_blender_code","winter_publish","winter_inspect"}.issubset(names):
                    raise RuntimeError("Missing MCP tools")
                async def call(tool,**kw):
                    result=await session.call_tool(tool,arguments=kw)
                    s="\n".join(v.text for v in result.content if v.type=="text")
                    if result.isError:raise RuntimeError(s[:1200])
                    return s
                empty=json.loads(await call("winter_inspect"))
                print("MCP_CONNECTED",a.job,empty["worker"],flush=True)
                made=await call("execute_blender_code",code=a.code)
                if "MCP_BUILT "+a.key not in made:raise RuntimeError(made[:1500])
                print(made[:185],flush=True)
                after=json.loads(await call("winter_inspect"))
                (local/"inspection.json").write_text(json.dumps([empty,after],ensure_ascii=False,indent=2),encoding="utf8")
                result=json.loads(await call("winter_publish"))
                if result["recipe"]!=a.sha or result["id"]!=a.key or not result.get("reopened"):
                    raise ValueError("Incomplete job")
                (local/"receipt.json").write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding="utf8")
                print("MCP_VERIFIED",a.job,result["parts"],result["triangles"],result["dimensions_mm"],result["sha256"],flush=True)


if __name__=="__main__":
    args=parse()
    if args.stdio:serve(args)
    else:asyncio.run(asyncio.wait_for(build(args),timeout=680))
