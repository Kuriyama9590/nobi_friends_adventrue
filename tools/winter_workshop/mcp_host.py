"""One headless job. Invoke the Blender MCP add-on on the main thread over a private SSH pipe.

No socket listener or GUI timer. No persistent add-on installation. The local MCP service
checks safe mode, then this worker accepts only the exact reviewed recipe and inspection.
"""
import hashlib
import json
import os
import re
import sys
from pathlib import Path

import bpy

BASE=Path(__file__).resolve().parent
sys.path.insert(0,str(BASE))
import studio
import blender_mcp

PREFIX="WINTER_MCP "
ADDON_SHA="cf957619f04998be726da94d8b6407f6ff0802715b7302b85cfd13b96938c6eb"


def emit(msg):
    print(PREFIX+json.dumps(msg,ensure_ascii=True,allow_nan=False),flush=True)


def main():
    key,recipe_sha=sys.argv[sys.argv.index("--")+1:]
    dest=Path(os.environ["WD"]).resolve(strict=True)
    if (key not in studio.NAMES or not re.fullmatch(r"[a-f0-9]{64}",recipe_sha)
            or dest.parent != Path(os.environ["R"])/"work" or any(dest.iterdir())):
        raise ValueError("Unexpected work order")
    if hashlib.sha256(Path(blender_mcp.__file__).read_bytes()).hexdigest()!=ADDON_SHA:
        raise RuntimeError("unverified add-on")
    if not bpy.app.background or bpy.app.online_access or bpy.app.version[:2]!=(5,2):
        raise RuntimeError("Blender worker must be offline and headless")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    bridge=blender_mcp.BlenderMCPServer()
    if bridge.running:
        raise RuntimeError("Unexpected listener")
    if key=="snow":
        import snow_model
        snow_model.build(Path(os.environ["R"])/"proof"/"snow01")
    emit({"ready":key,"version":bpy.app.version_string,"cpus":len(os.sched_getaffinity(0))})
    modeled=False
    for _ in range(12):
        line=sys.stdin.buffer.readline(1024*1024)
        if not line or not line.endswith(b"\n"): break
        req=json.loads(line)
        op=req.get("type")
        if op=="execute_code":
            code=req["params"]["code"]
            if modeled or hashlib.sha256(code.encode("utf8")).hexdigest()!=recipe_sha:
                raise ValueError("Unexpected recipe")
            result=bridge.execute_command(req)
            modeled=(result.get("status")=="success" and bpy.context.scene.get("made_by_mcp")==key)
            emit(result)
        elif op in ("get_scene_info","list_scene_items","get_object_info","ping"):
            emit(bridge.execute_command(req))
        elif op=="publish" and modeled:
            if not bpy.context.scene.objects: raise ValueError("empty scene")
            if key=="snow":
                snow_model.release(dest)
            else:
                studio.build(key,dest,from_mcp=True)
            report=json.loads((dest/(key+".json")).read_text(encoding="utf8"))
            report.update(recipe=recipe_sha,editor="Blender "+bpy.app.version_string,addon=ADDON_SHA)
            (dest/(key+".json")).write_text(json.dumps(report,indent=2,ensure_ascii=False),encoding="utf8")
            emit({"status":"success","result":report})
            return
        else:
            raise ValueError("Unsupported request")
    raise RuntimeError("Session closed without a verified model")


if __name__=="__main__": main()
