#!/bin/bash
set -eu
if [[ "${PPID:-1}" = 1 || "$(readlink /proc/self/ns/mnt)" = "${WORKER_PARENT_NS:?}" ]];then echo "isolated mount namespace required";exit 11;fi
test "$(findmnt -n -o PROPAGATION /)" = private
mount -t tmpfs -o mode=1777,nosuid,nodev,size=256M tmpfs /tmp
mkdir -m 1777 /tmp/.X11-unix
mount -t overlay overlay -o "ro,lowerdir=$W/opt/stack/usr/bin:/usr/bin" /usr/bin
if test -d /var/lib/xkb; then mount -t tmpfs -o mode=0700,nosuid,nodev,size=4M tmpfs /var/lib/xkb;fi
test -x /usr/bin/xkbcomp
exec bash "$W/tools/vis.sh" "$@"
