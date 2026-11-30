#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-bzip2.XXXXXX)
trap 'rm -rf "$work"' EXIT
cat /bin/bzip2 /bin/bzip2recover /usr/lib/fleetfinch/libbz2.1.0.dylib > "$work/sample"
/bin/bzip2 -1 -k "$work/sample"
/bin/bunzip2 -t "$work/sample.bz2"
/bin/bzcat "$work/sample.bz2" > "$work/back"
cmp "$work/sample" "$work/back"
echo "bzip2 round trip passed"
