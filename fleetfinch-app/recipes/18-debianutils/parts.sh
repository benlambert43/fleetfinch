#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-run-parts.XXXXXX)
trap 'rm -rf "$work"' EXIT
parts="$work/parts"
mkdir "$parts"
for name in 10-first 20_second 30-third.sh 40-plain 50-last; do
  printf '#!/bin/sh\necho %s "$@"\n' "$name" > "$parts/$name"
done
chmod 0755 "$parts/10-first" "$parts/20_second" "$parts/30-third.sh" "$parts/50-last"
chmod 0644 "$parts/40-plain"
/bin/run-parts --test "$parts" > "$work/tested"
printf '%s\n' "$parts/10-first" "$parts/20_second" "$parts/50-last" > "$work/expected"
cmp "$work/expected" "$work/tested"
/bin/run-parts --list "$parts" > "$work/listed"
printf '%s\n' "$parts/10-first" "$parts/20_second" "$parts/40-plain" "$parts/50-last" > "$work/expected"
cmp "$work/expected" "$work/listed"
/bin/run-parts --arg=fleet --arg=finch "$parts" > "$work/ran"
printf '%s\n' "10-first fleet finch" "20_second fleet finch" "50-last fleet finch" > "$work/expected"
cmp "$work/expected" "$work/ran"
/bin/run-parts --report --reverse "$parts" > "$work/reported"
printf '%s\n' "$parts/50-last:" "50-last" "$parts/20_second:" "20_second" "$parts/10-first:" "10-first" > "$work/expected"
cmp "$work/expected" "$work/reported"
printf '#!/bin/sh\nexit 3\n' > "$parts/60-fails"
chmod 0755 "$parts/60-fails"
status=0
/bin/run-parts "$parts" > /dev/null 2> "$work/said" || status=$?
test "$status" = 3
grep -q "60-fails exited with return code 3" "$work/said"
echo "run-parts passed"
