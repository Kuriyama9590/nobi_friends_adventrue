"""Generate instrumented copies for the offline capture. Runtime scripts stay untouched."""
from pathlib import Path
import argparse
import re

BUILDERS = (
    "home_handmade", "shop_handmade", "snow_architecture", "toy_shopfront",
    "winter_shopfronts", "winter_stalls", "river_handmade", "bridge_handmade",
    "backyard_handmade", "yard_stage", "arcade_gallery", "listening_booth",
)
CALL = re.compile(r"\b([bj])\.(soft|ball|box|cyl|rod|oval|cone|part|snow|tile)\(")
LAMBDA = re.compile(r"^\tvar (\w+)\s*:?=\s*func\s*\((.*)\)\s*->\s*\w+\s*:\s*(?:#.*)?$")
FUNC = re.compile(r"^static func (\w+)\(")


def instrument(name, src):
    out = []
    topic = "build"
    inside = ""
    active = name in ("home_handmade", "shop_handmade")
    for no, line in enumerate(src.splitlines(), 1):
        fun = FUNC.match(line)
        if fun:
            topic = fun[1]
        if line.startswith("\t") and not line.startswith("\t\t") and line.strip() and not line.lstrip().startswith("#"):
            inside = ""
        ref = f"{name}/{inside or topic}/{no}"
        if not line.lstrip().startswith("#"):
            line = CALL.sub(lambda m: f'{m[1]}.tag("{ref}").{m[2]}(', line)
        out.append(line)
        lam = LAMBDA.match(line) if active else None
        if lam and topic == "build":
            inside = lam[1]
            if inside == "wall_basis":
                continue
            args = [s.strip().split(":")[0].split("=")[0].strip() for s in lam[2].split(",")]
            if all(re.fullmatch(r"\w+", s) for s in args):
                out.append(f'\t\tb.cue("{name}/{inside}", [{", ".join(args)}])')
    return "\n".join(out) + "\n"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("project", type=Path)
    args = parser.parse_args()
    src = args.project / "snow_street"
    target = args.project / "builds/verify/workbench"
    target.mkdir(parents=True, exist_ok=True)
    for name in BUILDERS:
        f = name + ".gd"
        original = (src / f).read_text(encoding="utf-8")
        shadow = instrument(name, original)
        (target / f).write_text(shadow, encoding="utf-8")
        print(name, shadow.count(".tag("), shadow.count(".cue("))


if __name__ == "__main__":
    main()
