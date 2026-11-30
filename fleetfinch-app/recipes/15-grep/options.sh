#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-grep.XXXXXX)
trap 'rm -rf "$work"' EXIT
expect() {
  want=$1
  shift
  set +e
  "$@" > "$work/out" 2> "$work/err"
  got=$?
  set -e
  test "$got" = "$want"
  test ! -s "$work/err"
}
same() {
  printf '%b' "$1" > "$work/expected"
  cmp -s "$work/expected" "$work/out"
}
printf 'Fleet Finch\nfleet\nchecks grep\nlast line' > "$work/text"
printf 'one.two\noneXtwo\n' > "$work/dots"
printf 'ssh-ed25519 AAAAC3Nz.finch one@fleet\nssh-rsa AAAAB3Nz+fleet two@finch\n' > "$work/keys"
printf 'fleet\000finch\n' > "$work/binary"
mkdir -p "$work/list/deeper"
printf '/bin/grep\n/bin/sed\n' > "$work/list/a.list"
printf '/usr/bin/xz\n' > "$work/list/deeper/b.list"
expect 0 /bin/grep -c "" "$work/text"
same '4\n'
expect 1 /bin/grep -c "" /dev/null
same '0\n'
expect 0 /bin/grep -q Finch "$work/text"
same ''
expect 1 /bin/grep -q finch "$work/text"
expect 0 /bin/grep -i '^fleet' "$work/text"
same 'Fleet Finch\nfleet\n'
expect 0 /bin/grep -c -i -E '^(fleet|last)( |$)' "$work/text"
same '3\n'
expect 0 /bin/grep -v -e Finch -e line "$work/text"
same 'fleet\nchecks grep\n'
expect 1 /bin/grep -v "" "$work/text"
same ''
expect 0 /bin/grep -n line "$work/text"
same '4:last line\n'
expect 0 /bin/grep -c 'one.two' "$work/dots"
same '2\n'
expect 0 /bin/grep -cF 'one.two' "$work/dots"
same '1\n'
expect 0 /bin/egrep -c '^one(X|Y)two$|^none' "$work/dots"
same '1\n'
expect 1 /bin/fgrep -c 'one|two' "$work/dots"
same '0\n'
expect 0 /bin/fgrep -x 'one.two' "$work/dots"
same 'one.two\n'
expect 0 /bin/grep -qxF 'ssh-rsa AAAAB3Nz+fleet two@finch' "$work/keys"
expect 1 /bin/grep -qxF 'ssh-rsa AAAAB3Nz+fleet' "$work/keys"
expect 0 /bin/grep -vF -e 'AAAAC3Nz.finch' "$work/keys"
same 'ssh-rsa AAAAB3Nz+fleet two@finch\n'
expect 1 /bin/grep -vF -e 'AAAAC3Nz.finch' -e 'AAAAB3Nz+fleet' "$work/keys"
same ''
expect 0 /bin/grep -c finch "$work/binary"
same '1\n'
expect 0 /bin/grep -a -c fleet "$work/binary"
same '1\n'
expect 0 /bin/grep -H -E '^/(bin|usr/bin)/(grep|xz)$' "$work/list/a.list" "$work/list/deeper/b.list"
same "$work/list/a.list:/bin/grep\n$work/list/deeper/b.list:/usr/bin/xz\n"
expect 0 /bin/grep -r -l '^/usr/bin/' "$work/list"
same "$work/list/deeper/b.list\n"
expect 2 /bin/grep -s Finch "$work/missing"
set +e
/bin/grep -q Finch "$work/missing" 2> "$work/err"
got=$?
set -e
test "$got" = 2
test -s "$work/err"
echo "grep options passed"
