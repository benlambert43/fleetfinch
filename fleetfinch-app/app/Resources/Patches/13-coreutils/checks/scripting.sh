#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
bin=/bin
usr=/usr/bin
fail() {
  echo "coreutils scripting check failed: $*"
  exit 1
}
same() {
  [ "$1" = "$2" ] || fail "$3 said: $1"
}
work=$("$bin/mktemp" -d "${TMPDIR:-/tmp}/fleetfinch-coreutils.XXXXXX") || fail "mktemp -d"
trap '"$bin/rm" -rf "$work"' EXIT
cd "$work" || fail "cd $work"
real=$("$bin/pwd" -P)
same "$("$bin/expr" 6 \* 7 + 1)" 43 "expr 6 * 7 + 1"
same "$("$bin/expr" 17 / 5 \* 5 + 17 % 5)" 17 "expr / and %"
same "$("$bin/expr" 9 \< 10)" 1 "expr 9 < 10"
same "$("$bin/expr" abc \< abd)" 1 "expr abc < abd"
same "$("$bin/expr" "Fleet Finch" : 'Fleet \(F.*\)')" Finch "expr : with a group"
same "$("$bin/expr" "Fleet Finch" : '.*')" 11 "expr : without a group"
same "$("$bin/expr" length "Fleet Finch")" 11 "expr length"
same "$("$bin/expr" substr "Fleet Finch" 7 5)" Finch "expr substr"
same "$("$bin/expr" index "Fleet Finch" n)" 9 "expr index"
"$bin/expr" 0 > /dev/null
same $? 1 "the status of expr 0"
"$bin/expr" 1 + x > /dev/null 2>&1
same $? 2 "the status of expr 1 + x"
"$usr/seq" 1 3000 > lines || fail "seq 1 3000"
"$usr/seq" 3000 -1 1 > down || fail "seq 3000 -1 1"
same "$("$usr/head" -n 2 lines)" "$(printf '1\n2')" "head -n 2"
same "$("$usr/head" -n -2998 lines)" "$(printf '1\n2')" "head -n -2998"
same "$("$usr/head" -c 4 lines)" "$(printf '1\n2')" "head -c 4"
same "$("$usr/tail" -n 2 lines)" "$(printf '2999\n3000')" "tail -n 2"
same "$("$usr/tail" -n +2999 lines)" "$(printf '2999\n3000')" "tail -n +2999"
same "$("$usr/tail" -c 5 lines)" 3000 "tail -c 5"
same "$("$usr/head" -n 3 < lines | "$usr/tail" -n 1)" 3 "head and tail in a pipe"
same "$("$usr/wc" -l < lines)" 3000 "wc -l"
same "$(echo "Fleet Finch checks" | "$usr/wc" -w)" 3 "wc -w"
same "$(echo "Fleet Finch checks" | "$usr/wc" -c)" 19 "wc -c"
same "$(echo "Fleet Finch checks" | "$usr/wc" -m)" 19 "wc -m"
same "$(echo "Fleet Finch" | "$usr/tr" a-z A-Z)" "FLEET FINCH" "tr a-z A-Z"
same "$(echo "Fleet Finch" | "$usr/tr" '[:upper:]' '[:lower:]')" "fleet finch" "tr with classes"
same "$(echo "Fleet Finch" | "$usr/tr" -d 'e ')" FltFinch "tr -d"
same "$(echo "Feeet  Finnch" | "$usr/tr" -s 'en ')" "Fet Finch" "tr -s"
same "$(echo "Fleet 2026" | "$usr/tr" -c -d 0-9)" 2026 "tr -c -d"
same "$(echo "root:*:0:0:System Administrator" | "$usr/cut" -d : -f 1,3)" root:0 "cut -d -f"
same "$(echo "Fleet Finch" | "$usr/cut" -c 7-)" Finch "cut -c"
same "$(echo "Fleet Finch" | "$usr/cut" -b -5)" Fleet "cut -b"
same "$("$usr/basename" /usr/lib/fleetfinch/libz.1.dylib .dylib)" libz.1 "basename with a suffix"
same "$("$usr/basename" -s .gz a/one.gz b/two.gz)" "$(printf 'one\ntwo')" "basename -s"
same "$("$usr/basename" /usr/bin/)" bin "basename of a folder"
same "$("$usr/dirname" /usr/bin/ name)" "$(printf '/usr\n.')" "dirname"
same "$("$usr/sort" -n down | "$usr/head" -n 1)" 1 "sort -n"
same "$("$usr/sort" -n -r lines | "$usr/head" -n 1)" 3000 "sort -n -r"
{ "$usr/sort" -n --parallel=2 -S 16K down > sorted && cmp -s sorted lines; } ||
  fail "sort --parallel=2 -S 16K"
same "$(printf 'b:2\na:10\nc:1\n' | "$usr/sort" -t : -k 2,2n | "$usr/head" -n 1)" c:1 "sort -t -k"
same "$(printf 'b\na\nb\n' | "$usr/sort" -u)" "$(printf 'a\nb')" "sort -u"
same "$(printf 'b\0a\0' | "$usr/sort" -z | "$usr/tr" '\0' ' ')" "a b " "sort -z"
printf 'a\na\nb\nc\nc\nc\n' > runs
same "$("$usr/uniq" -c runs)" "$(printf '      2 a\n      1 b\n      3 c')" "uniq -c"
same "$("$usr/uniq" -d runs)" "$(printf 'a\nc')" "uniq -d"
same "$("$usr/uniq" -u runs)" b "uniq -u"
same "$("$usr/id" -u root) $("$usr/id" -g root) $("$usr/id" -gn root)" "0 0 wheel" "id root"
same "$("$usr/id" -u mobile) $("$usr/id" -un mobile)" "501 mobile" "id mobile"
same "$("$usr/id" -un)" "$("$usr/whoami")" "id -un and whoami"
same "$("$usr/env" -i FLEET=finch "$usr/printenv" FLEET)" finch "env -i"
same "$(FLEET=finch "$usr/env" -u FLEET "$usr/printenv" FLEET)" "" "env -u"
same "$("$usr/env" -C / "$bin/pwd")" / "env -C"
same "$("$usr/printf" '%05.1f|%x|%-3s|%s\n' 3.14159 255 ab Finch)" "003.1|ff|ab |Finch" "printf"
same "$("$usr/printf" '%b' 'a\tb')" "$(printf 'a\tb')" "printf %b"
bracket="$bin/["
{ "$bracket" -d / ']' && "$bracket" 2 -lt 10 ']' && "$bin/test" -f "$bracket"; } || fail "["
{ "$bin/test" -n x && ! "$bin/test" -z x && "$bin/test" 10 -gt 2; } || fail "test"
same "$("$usr/seq" -s , 1 2 9)" 1,3,5,7,9 "seq -s"
same "$("$usr/seq" -w 8 10)" "$(printf '08\n09\n10')" "seq -w"
same "$("$usr/seq" 0.5 0.5 1.5)" "$(printf '0.5\n1.0\n1.5')" "seq with fractions"
same "$(printf 'AB\n' | "$usr/od" -A x -t x1)" "$(printf '000000 41 42 0a\n000003')" "od -A x -t x1"
same "$(printf 'AB\n' | "$usr/od" -c | "$usr/head" -n 1)" "0000000   A   B  \\n" "od -c"
echo "Fleet Finch" > file
{ "$bin/chmod" 640 file && "$bin/touch" -t 201510131200.00 file; } || fail "chmod or touch"
same "$("$usr/stat" -c '%s %a %F %n' file)" "12 640 regular file file" "stat -c"
same "$("$usr/stat" -c %Y file)" "$("$bin/date" -d 2015-10-13T12:00 +%s)" "stat -c %Y"
same "$("$usr/stat" -L -c %F /tmp)" directory "stat -L"
printf 'Fleet Finch' > known
same "$("$usr/md5sum" known)" "46e655a45ad7f24ddc2a8ded71142439  known" "md5sum"
same "$("$usr/sha1sum" known)" "3b47a73cddd823683e793020b7327be29fbaccef  known" "sha1sum"
sha256=383dcd0d940edf9dacb58df7aed9804be8b24c3dae36411ddfb00843069055bb
same "$("$usr/sha256sum" < known)" "$sha256  -" "sha256sum"
sha512=ac3cd239aabb0f921386d920c79954239f70cac6cd23afebd41abb2fe4399d70
sha512=${sha512}c708aac5d9eb65cb75906e897a6e3a7161d138203b1aa6b77c98005716b8abe0
same "$("$usr/sha512sum" known)" "$sha512  known" "sha512sum"
same "$("$usr/cksum" known)" "132817489 11 known" "cksum"
"$usr/sha256sum" known lines > sums || fail "sha256sum"
"$usr/sha256sum" -c --quiet sums || fail "sha256sum -c"
same "$("$usr/base64" known)" RmxlZXQgRmluY2g= "base64"
same "$("$usr/base32" known)" IZWGKZLUEBDGS3TDNA====== "base32"
{ "$usr/base64" lines > coded && "$usr/base64" -d coded > decoded && cmp -s lines decoded; } ||
  fail "base64 round trip"
same "$(echo Finch | "$usr/tee" one two)" Finch "tee"
{ cmp -s one two && same "$("$bin/cat" one)" Finch "tee into files"; } || fail "tee into files"
"$usr/timeout" 1 "$bin/sleep" 20
same $? 124 "the status of timeout 1 sleep 20"
: > growing
"$usr/timeout" 3 "$usr/tail" -s 0.2 -f growing > followed &
follower=$!
"$bin/sleep" 1
echo one >> growing
"$bin/sleep" 1
echo two >> growing
wait "$follower"
same $? 124 "the status of timeout 3 tail -f"
same "$("$bin/cat" followed)" "$(printf 'one\ntwo')" "tail -f"
"$usr/nohup" "$bin/echo" Finch > out 2> /dev/null || fail "nohup"
same "$("$bin/cat" out)" Finch "nohup"
{ "$bin/mkdir" -p real/inner && "$bin/ln" -s real/inner shortcut; } || fail "mkdir or ln"
same "$("$usr/realpath" shortcut)" "$real/real/inner" "realpath"
same "$("$usr/realpath" --relative-to=real shortcut)" inner "realpath --relative-to"
same "$("$usr/realpath" -m missing/../other)" "$real/other" "realpath -m"
"$bin/dd" if=/dev/zero of=real/inner/zeros bs=1024 count=64 2> /dev/null || fail "dd"
same "$("$usr/du" -b real/inner/zeros)" "$(printf '65536\treal/inner/zeros')" "du -b"
same "$("$usr/du" -k -s real)" "$(printf '64\treal')" "du -k -s"
{ "$usr/install" -d -m 0750 opt/bin && "$usr/install" -m 0700 file opt/bin/tool; } ||
  fail "install"
same "$("$usr/stat" -c %a opt/bin opt/bin/tool)" "$(printf '750\n700')" "install -m"
{ "$usr/mkfifo" -m 0600 pipe && [ -p pipe ]; } || fail "mkfifo"
same "$("$usr/nproc")" "$("$usr/nproc" --all)" "nproc"
niceness=$("$usr/nice") || fail "nice"
niceness=$((niceness + 5))
[ "$niceness" -le 19 ] || niceness=19
same "$("$usr/nice" -n 5 "$usr/nice")" "$niceness" "nice -n 5"
same "$("$usr/factor" 18446744073709551617)" "18446744073709551617: 274177 67280421310721" "factor"
same "$("$usr/numfmt" --to=iec 1048576)" 1.0M "numfmt"
"$usr/shuf" -i 1-50 > shuffled || fail "shuf"
same "$("$usr/sort" -n shuffled)" "$("$usr/seq" 1 50)" "shuf"
echo "coreutils scripting check passed"
