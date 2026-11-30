#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-sed.XXXXXX)
trap 'rm -rf "$work"' EXIT
printf 'Fleet Finch\nchecks\nsed\nhere\n' > "$work/text"
cp "$work/text" "$work/kept"
chmod 750 "$work/text"
/bin/sed -i.old -e '2s/checks/edits/' -e '3y/sed/SED/' -e '/^here$/d' "$work/text"
printf 'Fleet Finch\nedits\nSED\n' > "$work/expected"
cmp "$work/expected" "$work/text"
cmp "$work/kept" "$work/text.old"
test -n "$(find "$work/text" -perm 0750)"
/bin/sed -i -n '/^Fleet/,/^edits$/p' "$work/text"
printf 'Fleet Finch\nedits\n' > "$work/expected"
cmp "$work/expected" "$work/text"
test -z "$(find "$work" -name 'sed*')"
/bin/sed -E -e '$!N' -e 's/^(Fleet) (Finch)\n(.*)$/\2 \1 \3/' "$work/kept" > "$work/joined"
printf 'Finch Fleet checks\nsed\nhere\n' > "$work/expected"
cmp "$work/expected" "$work/joined"
echo "sed in place passed"
