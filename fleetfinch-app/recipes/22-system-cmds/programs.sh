#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
work=$(mktemp -d /tmp/system-cmds.XXXXXX) || exit 1
trap 'rm -rf "$work"' EXIT
fail() {
  echo "system-cmds: $*"
  exit 1
}
size=$(/usr/sbin/sysctl -n hw.pagesize) || fail "sysctl -n hw.pagesize"
[ "$(/usr/bin/pagesize)" = "$size" ] || fail "pagesize does not print $size"
[ "$(/usr/bin/getconf PAGESIZE)" = "$size" ] || fail "getconf PAGESIZE does not print $size"
/usr/sbin/sysctl -a >"$work/all" || fail "sysctl -a"
grep -q "^kern.ostype: Darwin$" "$work/all" || fail "sysctl -a has no kern.ostype"
/usr/bin/hostinfo | grep -q "^Mach kernel version" || fail "hostinfo"
/sbin/dmesg >/dev/null || fail "dmesg"
/usr/sbin/iostat -c 1 | grep -q "load average" || fail "iostat"
/usr/sbin/mkfile 64k "$work/file" || fail "mkfile"
[ -n "$(find "$work/file" -size 65536c)" ] || fail "mkfile made the wrong size"
echo "Zone Check 1:00 - CHK" >"$work/zone"
/usr/sbin/zic -d "$work/zones" "$work/zone" || fail "zic"
/usr/sbin/zdump "$work/zones/Check" | grep -q " CHK$" || fail "zdump of what zic made"
/usr/sbin/zdump UTC | grep -q " UTC$" || fail "zdump UTC"
echo "system-cmds checks passed"
