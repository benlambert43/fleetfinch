#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-shell-cmds.XXXXXX)
name=fleetfinch-sleeper-$$
sleeper=
trap 'rm -rf "$work"; if [ -n "$sleeper" ]; then kill -9 "$sleeper" 2>/dev/null || :; fi' EXIT
ln -s /bin/sleep "$work/$name"
"$work/$name" 30 &
sleeper=$!
tries=0
until /usr/bin/killall -s "$name" >/dev/null 2>&1; do
  tries=$((tries + 1))
  test "$tries" -lt 20
  sleep 1
done
/usr/bin/renice 5 -p "$sleeper"
/usr/bin/killall -9 "$name"
ended=0
wait "$sleeper" || ended=$?
sleeper=
test "$ended" -eq 137
if /usr/bin/killall -9 "$name" 2>/dev/null; then
  exit 1
fi
ended=0
/usr/bin/script -q /dev/null /bin/sh -c 'test -t 0 && test -t 1 && exit 7' </dev/null >/dev/null ||
  ended=$?
test "$ended" -eq 7
/usr/bin/time -p /bin/sleep 2 2>"$work/timed"
grep -q '^real [1-9][0-9]*\.' "$work/timed"
echo "shell-cmds checks passed"
