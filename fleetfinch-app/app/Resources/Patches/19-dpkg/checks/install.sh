#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
here=${0%/*}
name=com.fleetfinch.dpkg-check
first="$here/${name}_1.0_iphoneos-arm.deb"
second="$here/${name}_2.0_iphoneos-arm.deb"
work=$(mktemp -d /tmp/fleetfinch-dpkg.XXXXXX)
trap 'rm -rf "$work"' EXIT
admin="$work/admin"
root="$work/root"
shared="$root/usr/share/fleetfinch-dpkg-check"
conffile="$root/etc/fleetfinch-dpkg-check.conf"
mkdir -p "$admin/info" "$admin/updates" "$admin/triggers" "$root"
: > "$admin/status"
: > "$admin/available"
fail() {
  echo "$1"
  exit 1
}
step() {
  "$@" > "$work/said" 2>&1 || { echo "failed: $*"; cat "$work/said"; exit 1; }
}
said() {
  test "$(cat "$work/said")" = "$1" || fail "expected [$1], got [$(cat "$work/said")]"
}
state() {
  step dpkg-query --admindir="$admin" -W -f="\${Version} \${Status}" "$name"
  said "$1"
}
step dpkg-query -W
step dpkg --compare-versions 1:1.0~rc1-1 lt 1:1.0-1
step dpkg --compare-versions 2.0-1 lt 1:1.0
step dpkg --compare-versions 1.0+b1 gt 1.0
step dpkg-deb -f "$first" Package Version Architecture
said "Package: $name
Version: 1.0
Architecture: iphoneos-arm"
step dpkg-deb -c "$second"
grep -q ' \./usr/share/fleetfinch-dpkg-check/version$' "$work/said" || fail "dpkg-deb -c listed no version file"
step dpkg-deb -x "$second" "$work/unpacked"
test "$(cat "$work/unpacked/usr/share/fleetfinch-dpkg-check/version")" = 2.0 || fail "dpkg-deb -x"
set -- --admindir="$admin" --instdir="$root" --force-script-chrootless --log=/dev/null
step dpkg "$@" --dry-run -i "$first"
test ! -e "$shared" || fail "a dry run installed files"
step dpkg "$@" -i "$first"
state "1.0 install ok installed"
test "$(cat "$shared/latest")" = 1.0 || fail "1.0 did not install its files"
step dpkg "$@" -i "$second"
state "2.0 install ok installed"
test "$(cat "$shared/latest")" = 2.0 || fail "2.0 did not replace 1.0's files"
step dpkg-query --admindir="$admin" -W -f="\${Conffiles}" "$name"
said " /etc/fleetfinch-dpkg-check.conf 26fd46c6d0d454b75b707b3a01f67e69"
step dpkg "$@" --verify "$name"
said ""
echo 2.1 > "$shared/version"
step dpkg "$@" --verify "$name"
said "??5??????   /usr/share/fleetfinch-dpkg-check/version"
step dpkg-query --admindir="$admin" -L "$name"
grep -q -x /usr/share/fleetfinch-dpkg-check/latest "$work/said" || fail "dpkg-query -L"
step dpkg-query --admindir="$admin" --control-show "$name" postinst
grep -q DPKG_MAINTSCRIPT_NAME "$work/said" || fail "dpkg-query --control-show"
step dpkg "$@" --audit
said ""
step dpkg "$@" -r "$name"
state "2.0 deinstall ok config-files"
test ! -e "$shared" || fail "removing left the package's files"
test -f "$conffile" || fail "removing took the configuration file"
step dpkg "$@" -P "$name"
test ! -e "$conffile" || fail "purging left the configuration file"
if dpkg-query --admindir="$admin" -W "$name" > /dev/null 2>&1; then
  fail "purging left the package's record"
fi
printf '%s\n' "extrainst_ [install]" "postinst [configure] []" "prerm [upgrade] [2.0]" \
  "extrainst_ [upgrade] [1.0]" "postrm [upgrade] [2.0]" "postinst [configure] [1.0]" \
  "prerm [remove]" "postrm [remove]" "postrm [purge]" > "$work/expected"
cmp -s "$work/expected" "$root/fleetfinch-dpkg-check.log" || fail "the maintainer scripts ran as: $(cat "$root/fleetfinch-dpkg-check.log")"
echo "dpkg install check passed"
