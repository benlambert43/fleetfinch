#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
LC_ALL=C
TZ=UTC0
export PATH LC_ALL TZ
bin=/usr/bin
version="(GNU diffutils) 3.12"
tab=$(printf '\t')
fail() {
  echo "diffutils check failed: $*"
  exit 1
}
ends() {
  wanted=$1
  shift
  "$@" > said 2>&1 < /dev/null
  status=$?
  [ "$status" = "$wanted" ] || fail "$* ended with status $status, not $wanted: $(cat said)"
}
says() {
  grep -F -e "$1" said > /dev/null || fail "$2 did not say $1 but: $(cat said)"
}
silent() {
  [ ! -s said ] || fail "$1 printed: $(cat said)"
}
prints() {
  "$bin/cmp" -s expected said || fail "$1 printed: $(cat said)"
}
alone() {
  PATH=/nowhere "$@"
}
work=$(mktemp -d "${TMPDIR:-/tmp}/fleetfinch-diffutils.XXXXXX") || fail "mktemp -d"
trap 'rm -rf "$work"' EXIT
cd "$work" || fail "cd $work"
for program in cmp diff diff3 sdiff; do
  ends 0 "$bin/$program" --version
  says "$program $version" "$program --version"
done
printf 'one\ntwo\nthree\n' > base
printf 'one\n2\nthree\n' > mine
printf 'one\ntwo\nthree\nfour\nfive\n' > older
printf 'one\n2\nthree\nfour\nfive\n' > ours
printf 'one\ntwo\nthree\n4\nfive\n' > yours
printf 'one\nTWO\nthree\nfour\nfive\n' > clash
printf 'one\ntwo\n' > short
{ cp "$bin/diff" copy && cp base same; } || fail "cp"
ends 0 "$bin/cmp" "$bin/diff" copy
silent "cmp of two copies of diff"
ends 1 "$bin/cmp" base mine
says "base mine differ: char 5, line 2" "cmp"
ends 1 "$bin/cmp" -s base mine
silent "cmp -s"
ends 1 "$bin/cmp" base short
says "cmp: EOF on 'short' after byte 8, line 2" "cmp"
ends 2 "$bin/cmp" base missing
says "missing: No such file or directory" "cmp"
ends 2 "$bin/cmp" -s base missing
ends 0 "$bin/diff" base same
silent "diff of two copies of a file"
ends 1 "$bin/diff" -u --label old --label new base mine
printf '%s\n' '--- old' '+++ new' '@@ -1,3 +1,3 @@' ' one' '-two' '+2' ' three' > expected
prints "diff -u"
touch -t 202601010000.00 base mine || fail "touch -t"
ends 1 "$bin/diff" -u base mine
printf '%s\n' "--- base${tab}2026-01-01 00:00:00.000000000 +0000" \
  "+++ mine${tab}2026-01-01 00:00:00.000000000 +0000" '@@ -1,3 +1,3 @@' ' one' '-two' '+2' \
  ' three' > expected
prints "diff -u"
ends 1 "$bin/diff" -Nu --label old --label new base missing
printf '%s\n' '--- old' '+++ new' '@@ -1,3 +0,0 @@' '-one' '-two' '-three' > expected
prints "diff -Nu"
ends 2 "$bin/diff" -u base missing
says "missing: No such file or directory" "diff"
ends 1 "$bin/diff" -q base mine
says "Files base and mine differ" "diff -q"
ends 1 "$bin/diff" copy base
says "Binary files copy and base differ" "diff"
mkdir -p left/both right/both || fail "mkdir"
{ cp base left/both/text && cp mine right/both/text && cp base left/alone; } || fail "cp"
ends 1 "$bin/diff" -r left right
printf '%s\n' 'Only in left: alone' 'diff -r left/both/text right/both/text' '2c2' '< two' \
  '---' '> 2' > expected
prints "diff -r"
ends 1 "$bin/diff" -rq left right
printf '%s\n' 'Only in left: alone' 'Files left/both/text and right/both/text differ' > expected
prints "diff -rq"
cp -R left twin || fail "cp -R"
ends 0 "$bin/diff" -r left twin
silent "diff -r of two copies of a folder"
ends 0 alone "$bin/diff3" -m ours older yours
printf 'one\n2\nthree\n4\nfive\n' > expected
prints "diff3 -m"
ends 1 alone "$bin/diff3" -m ours older clash
printf '%s\n' 'one' '<<<<<<< ours' '2' '||||||| older' 'two' '=======' 'TWO' '>>>>>>> clash' \
  'three' 'four' 'five' > expected
prints "diff3 -m"
ends 2 alone "$bin/diff3" ours older missing
ends 0 alone "$bin/sdiff" base same
ends 1 alone "$bin/sdiff" -s -t -w 20 base mine
printf '%s\n' 'two      |  2' > expected
prints "sdiff -s"
printf 'r\n' | alone "$bin/sdiff" -o merged base mine > said 2>&1
status=$?
[ "$status" = 1 ] || fail "sdiff -o ended with status $status, not 1: $(cat said)"
"$bin/cmp" -s mine merged || fail "sdiff -o did not keep the right column: $(cat merged)"
echo "diffutils check passed"
