#!/bin/bash
set -eu
umask 077
export GLBASE="$W/opt/stack/usr"
export LD_LIBRARY_PATH="$GLBASE/lib64${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export PATH="$GLBASE/bin:$PATH"
export VK_ICD_FILENAMES="$W/opt/lvp.json" VK_DRIVER_FILES="$W/opt/lvp.json" LP_NUM_THREADS="${LP_NUM_THREADS:-3}" LIBGL_ALWAYS_SOFTWARE=1 LIBGL_DRIVERS_PATH="$GLBASE/lib64/dri" GALLIUM_DRIVER=llvmpipe
export XDG_SESSION_TYPE=x11
dir=$(mktemp -d "$XDG_RUNTIME_DIR/render.XXXXXXXX")
export XAUTHORITY="$dir/Xauthority"
display="${SCREEN_INDEX:-176}"
if test -e "/tmp/.X11-unix/X$display" || test -e "/tmp/.X$display-lock";then echo "display occupied";exit 5;fi
export DISPLAY=":$display"
touch "$XAUTHORITY"
python3 -c 'import secrets;print("add :'"$display"' MIT-MAGIC-COOKIE-1",secrets.token_hex(16))'|xauth -q -
Xvfb "$DISPLAY" -screen 0 2048x1280x24 -nolisten tcp -noreset -auth "$XAUTHORITY" -extension GLX >"$dir/x.log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; rm -f -- "$XAUTHORITY"' EXIT
for t in $(seq 1 100); do
 if ! kill -0 "$pid" 2>/dev/null;then tail -n 14 "$dir/x.log";exit 8;fi
 if test -S "/tmp/.X11-unix/X$display";then break;fi
 sleep .05
done
sleep .2
if ! kill -0 "$pid" 2>/dev/null || ! test -S "/tmp/.X11-unix/X$display"; then tail -n 14 "$dir/x.log";exit 9;fi
"$@"
