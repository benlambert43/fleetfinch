#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
version="(GNU findutils) 4.11.0"
fail() {
  echo "findutils check failed: $*"
  exit 1
}
for program in /usr/bin/find /usr/bin/xargs /usr/bin/locate /usr/bin/updatedb /usr/libexec/frcode; do
  case $("$program" --version 2>&1) in
    *"$version"*) ;;
    *) fail "$program --version does not say $version" ;;
  esac
done
work=$(mktemp -d /tmp/fleetfinch-findutils.XXXXXX) || fail "mktemp -d"
trap 'rm -rf "$work"' EXIT
cd "$work" || fail "cd $work"
mkdir -p tree/a/b tree/c || fail "mkdir"
printf 'Fleet Finch\n' > tree/a/b/file
: > tree/c/empty
printf x > "tree/c/with space"
printf y > "tree/c/new
line"
ln -s a/b/file tree/link || fail "ln -s"
{ chmod 0750 tree/a && chmod 0640 tree/a/b/file; } || fail "chmod"
[ "$(find tree -printf x)" = xxxxxxxxx ] || fail "find did not list the 9 entries of the tree"
[ "$(find tree -mindepth 1 -maxdepth 1 -printf x)" = xxx ] || fail "-mindepth 1 -maxdepth 1"
[ "$(find tree/a -maxdepth 0 -printf '%y %m %p')" = "d 750 tree/a" ] || fail "-printf on a folder"
[ "$(find tree/a/b/file -printf '%y %m %s %p %f %h')" = "f 640 12 tree/a/b/file file tree/a/b" ] ||
  fail "-printf on a file said: $(find tree/a/b/file -printf '%y %m %s %p %f %h')"
[ "$(find tree/link -printf '%y %Y %p %l')" = "l f tree/link a/b/file" ] || fail "-printf on a link"
[ "$(find -H tree/link -printf '%y %s')" = "f 12" ] || fail "-H"
listing=$(ls -ld tree/a)
owners=$(printf '%s\n' "$listing" | sed 's/^[^ ]* *[0-9]* *\([^ ]*\) *\([^ ]*\) .*$/\1 \2/')
[ "$(find tree/a -maxdepth 0 -printf '%u %g')" = "$owners" ] || fail "-printf %u %g is not $owners"
[ "$(find tree -name file -type f -perm 0640)" = tree/a/b/file ] || fail "-name -type -perm"
[ "$(find tree -maxdepth 4 \( -path '*/b/file' -o -path tree/c/empty \) -printf x)" = xx ] ||
  fail "-path -o -path"
[ "$(find tree/a -name file -exec cat {} \;)" = "Fleet Finch" ] || fail "-exec ;"
find tree -type f -exec touch -t 201510131200.00 {} + || fail "-exec +"
touch -t 202001010000.00 tree/c/empty || fail "touch -t"
[ "$(find tree -type f -newer tree/a/b/file)" = tree/c/empty ] || fail "-newer"
[ "$(find tree/a/b/file -printf '%TY-%Tm-%Td %TH:%TM')" = "2015-10-13 12:00" ] || fail "-printf %T"
[ "$(find tree/c -name 'with*' -print0 | xargs -0 cat)" = x ] || fail "-print0 | xargs -0, a space"
[ "$(find tree/c -name 'new*' -print0 | xargs -0 cat)" = y ] || fail "-print0 | xargs -0, a new line"
[ "$(find tree/c -name 'with*' -print0 | xargs -0 -n1 sh -c "printf '<%s>' \"\$0\"")" = "<tree/c/with space>" ] ||
  fail "xargs -0 -n1 sh -c"
[ "$(echo 1 2 3 4 5 | xargs -n 2 echo)" = "$(printf '1 2\n3 4\n5')" ] || fail "xargs -n 2"
[ "$(printf 'a\nb\n' | xargs -I % echo '[%]')" = "$(printf '[a]\n[b]')" ] || fail "xargs -I"
[ "$(find /private -maxdepth 1 -xdev -name var)" = /private/var ] || fail "-xdev left out /private/var"
[ "$(find /private -maxdepth 2 -path /private/var/tmp)" = /private/var/tmp ] || fail "-path /private/var/tmp"
[ -z "$(find /private -maxdepth 2 -xdev -path '/private/var/*')" ] || fail "-xdev went into /private/var"
[ "$(find /tmp -maxdepth 0 -printf '%y%Y')" = ld ] || fail "/tmp is not a link to a folder"
updatedb --localpaths="$work/tree" --output="$work/locatedb" || fail "updatedb"
case $(locate -d "$work/locatedb" -S) in
  *"LOCATE02 format"*) ;;
  *) fail "updatedb did not write a LOCATE02 database" ;;
esac
[ "$(locate -d "$work/locatedb" -c '*')" = 9 ] || fail "the database does not hold the 9 entries"
[ "$(locate -d "$work/locatedb" '*/a/b/file')" = "$work/tree/a/b/file" ] || fail "locate a file"
[ "$(locate -d "$work/locatedb" -c 'with space')" = 1 ] || fail "locate a name with a space"
[ "$(locate -d "$work/locatedb" -0 '*/c/new*' | xargs -0 cat)" = y ] || fail "locate -0 | xargs -0"
rm tree/c/empty
[ "$(locate -d "$work/locatedb" -e -c '*/c/*')" = 2 ] || fail "locate -e"
echo "findutils check passed"
