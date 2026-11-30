#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-xz.XXXXXX)
trap 'rm -rf "$work"' EXIT
cat /usr/bin/xz /usr/bin/lzmainfo /usr/lib/fleetfinch/liblzma.5.dylib > "$work/sample"
xz -1 -k "$work/sample"
xz -t "$work/sample.xz"
xzdec "$work/sample.xz" > "$work/back"
cmp "$work/sample" "$work/back"
lzma -1 -c < "$work/sample" > "$work/sample.lzma"
lzma -dc < "$work/sample.lzma" > "$work/back"
cmp "$work/sample" "$work/back"
lzmadec "$work/sample.lzma" > "$work/back"
cmp "$work/sample" "$work/back"
lzmainfo "$work/sample.lzma" > /dev/null
echo "xz round trip passed"
