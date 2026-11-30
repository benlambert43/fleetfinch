#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-gzip.XXXXXX)
trap 'rm -rf "$work"' EXIT
for n in 1 2 3 4 5 6 7 8; do
  printf 'Fleet Finch checks gzip %s\n' "$n"
done > "$work/text"
cp "$work/text" "$work/kept"
/bin/gzip -9 -n "$work/text"
test ! -e "$work/text"
/bin/gzip -t "$work/text.gz"
/bin/gunzip "$work/text.gz"
cmp "$work/kept" "$work/text"
/bin/gzip -c < "$work/kept" | /bin/zcat > "$work/piped"
cmp "$work/kept" "$work/piped"
printf '\037\213\010\000\000\000\000\000\002\003\163\313\111\115\055\121\160\313\314\113\316\120\110\316\110\115\316\056\126\110\257\312\054\120\060\344\162\303\041\143\204\123\306\030\247\214\011\116\031\123\234\062\146\070\145\314\161\312\130\160\001\000\337\160\070\164\320\000\000\000' > "$work/known.gz"
/bin/zcat "$work/known.gz" > "$work/unpacked"
cmp "$work/kept" "$work/unpacked"
echo "gzip round trip passed"
