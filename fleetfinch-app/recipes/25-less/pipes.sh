#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-less.XXXXXX)
trap 'rm -rf "$work"' EXIT
lines() {
  for n in 1 2 3 4 5 6 7 8; do
    printf 'Fleet Finch checks less %s\t\303\251\n' "$n"
  done
  printf 'the last line has no end'
}
lines > "$work/text"
lines | /usr/bin/less > "$work/less"
cmp "$work/text" "$work/less"
lines | /usr/bin/more > "$work/more"
cmp "$work/text" "$work/more"
LESS=-S /usr/bin/less "$work/text" > "$work/less"
cmp "$work/text" "$work/less"
MORE=-s /usr/bin/more "$work/text" > "$work/more"
cmp "$work/text" "$work/more"
echo "less pipes passed"
