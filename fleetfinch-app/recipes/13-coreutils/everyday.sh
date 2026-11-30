#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
bin=/bin
usr=/usr/bin
version="coreutils) 9.12"
fail() {
  echo "coreutils check failed: $*"
  exit 1
}
sweep() {
  folder=$1
  shift
  for name in "$@"; do
    case $("$folder/$name" --version 2>&1) in
      *"$version"*) ;;
      *) fail "$folder/$name --version does not say $version" ;;
    esac
  done
}
sweep "$bin" cat chgrp chmod chown cp date dd dir echo false kill ln ls mkdir mknod mktemp mv pwd \
  readlink rm rmdir sleep stty touch true uname vdir '[' expr hostname link unlink
sweep "$usr" df dirname b2sum base32 base64 basename basenc cksum comm csplit cut dircolors du \
  env expand factor fmt fold groups head hostid id install join logname md5sum mkfifo nice nl \
  nohup nproc numfmt od paste pathchk pinky pr printenv printf ptx realpath seq sha1sum \
  sha224sum sha256sum sha384sum sha512sum shred shuf sort split stat sum tac tail tee timeout tr \
  truncate tsort tty unexpand uniq uptime users wc who whoami yes
{ "$bin/test" -x "$bin/test" && "$bin/test" 2 -lt 10 && ! "$bin/test" -n ""; } || fail "test"
work=$("$bin/mktemp" -d "${TMPDIR:-/tmp}/fleetfinch-coreutils.XXXXXX") || fail "mktemp -d"
trap '"$bin/rm" -rf "$work"' EXIT
cd "$work" || fail "cd $work"
real=$("$bin/pwd" -P)
"$bin/mkdir" -p a/b/c || fail "mkdir -p"
"$bin/echo" "Fleet Finch checks coreutils" > a/b/c/text || fail "echo"
"$bin/cat" a/b/c/text a/b/c/text > twice || fail "cat"
[ "$(grep -c "Fleet Finch" twice)" = 2 ] || fail "cat did not join two files"
{ "$bin/cp" -p a/b/c/text copy && cmp -s a/b/c/text copy; } || fail "cp -p"
"$bin/touch" -t 201510131200.00 copy || fail "touch -t"
[ "$("$bin/date" -r copy +%Y%m%d%H%M%S)" = 20151013120000 ] || fail "date -r"
{ "$bin/chown" 0:0 copy && "$bin/chmod" 4750 copy; } || fail "chown or chmod"
case $("$bin/ls" -ln copy) in
  "-rwsr-x--- 1 0 0 29 Oct 13  2015 copy") ;;
  *) fail "ls -ln copy said: $("$bin/ls" -ln copy)" ;;
esac
{ "$bin/chown" 501:501 copy && "$bin/chgrp" 0 copy; } || fail "chown or chgrp"
case $("$bin/ls" -ln copy) in
  "-rw"?"r-x--- 1 501 0 29 "*) ;;
  *) fail "chown and chgrp left: $("$bin/ls" -ln copy)" ;;
esac
"$bin/ln" -s a/b/c/text link || fail "ln -s"
[ "$("$bin/readlink" link)" = a/b/c/text ] || fail "readlink"
[ "$("$bin/readlink" -f link)" = "$real/a/b/c/text" ] || fail "readlink -f"
{ "$bin/mv" copy moved && [ ! -e copy ] && cmp -s moved a/b/c/text; } || fail "mv"
{ "$bin/cp" -R a tree && cmp -s tree/b/c/text a/b/c/text; } || fail "cp -R"
{ "$bin/rm" -rf tree link && [ ! -e tree ] && [ ! -h link ]; } || fail "rm -rf"
"$bin/dd" if=moved of=part bs=4 count=3 2> /dev/null || fail "dd"
[ "$("$bin/cat" part)" = "Fleet Finch " ] || fail "dd copied the wrong bytes"
{ made=$("$bin/mktemp" "$work/file.XXXXXX") && [ -f "$made" ]; } || fail "mktemp"
{ "$bin/mknod" fifo p && [ -p fifo ]; } || fail "mknod"
[ "$("$usr/dirname" a/b/c/text)" = a/b/c ] || fail "dirname"
[ "$("$bin/date" -u -d @1767225600 '+%Y-%m-%d %H:%M:%S')" = "2026-01-01 00:00:00" ] || fail "date -d"
[ "$("$bin/uname" -s)" = Darwin ] || fail "uname"
[ "$("$bin/echo" -n x)" = x ] || fail "echo -n"
{ "$bin/sleep" 0 && "$bin/true" && ! "$bin/false" && "$bin/kill" -0 $$; } || fail "sleep, true, false or kill"
[ "$("$usr/df" -k / /private/var | grep -c -E " /(private/var)?$")" = 2 ] || fail "df -k"
{ "$bin/rm" a/b/c/text && "$bin/rmdir" -p a/b/c && [ ! -e a ]; } || fail "rmdir -p"
echo "coreutils check passed"
