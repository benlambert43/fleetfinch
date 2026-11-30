#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
fail() {
  echo "awk check failed: $*"
  exit 1
}
same() {
  [ "$3" = "$(printf '%b' "$2")" ] || fail "$1 printed: $3"
}
work=$(mktemp -d "${TMPDIR:-/tmp}/fleetfinch-awk.XXXXXX") || fail "mktemp -d"
trap 'rm -rf "$work"' EXIT
cd "$work" || fail "cd $work"
printf 'fleet:finch,,9\nfinch\n' > data
printf 'BEGIN { while ((getline line < ARGV[1]) > 0) n++\n  print n, line }\n' > count.awk
same "-F with a regular expression" '1 3 9 1\n2 1 finch 2\n3 3 9 1\n4 1 finch 2' \
  "$(/usr/bin/awk -F '[:,]+' '{ print NR, NF, $NF, FNR }' data data)"
same "-f and getline from a file" '2 finch' "$(/usr/bin/awk -f count.awk data)"
same "printf" '2147483648 -9007199254740992 100000001 17 Af|  3.14|1.234500e+03' \
  "$(/usr/bin/awk 'BEGIN { printf "%d %i %x %o %c%c|%6.2f|%e\n",
    2^31, -2^53, 2^32 + 1, 15, 65, "finch", 3.14159, 1234.5 }')"
same "numbers" '0.3 0 10000000000 0.333333\n0.33 0.667' \
  "$(/usr/bin/awk 'BEGIN { x = 0.1 + 0.2; y = 1 / 3; printf "%s %d ", x, (x == 0.3)
    print 100000 * 100000, y; OFMT = "%.2f"; CONVFMT = "%.3f"; print y, 2 / 3 "" }')"
same "sub, gsub and match" '2 <F>leet <F>inch flEt FLEET-9 x 5 5 3' \
  "$(/usr/bin/awk 'BEGIN { s = "Fleet Finch"; n = gsub(/[Ff]/, "<&>", s); t = "fleet"
    sub(/e+/, "E", t); print n, s, t, toupper("fleet-9"), tolower("X"),
    match("abfleet", /e{2}t/), RSTART, RLENGTH }')"
same "intervals" '1\n2' \
  "$(printf 'aa\nabab\naaaa\nababab\nab\n' | /usr/bin/awk '/^(a{2,3}|(ab){2})$/ { print NR }')"
same "split, delete and in" '4 3 a.-..c.' \
  "$(/usr/bin/awk 'BEGIN { n = split("a:b::c", p, ":"); delete p[2]
    for (i = 1; i <= n; i++) s = s ((i in p) ? p[i] : "-") "."; print n, length(p), s }')"
same "commands" 'fleet finch 3 0\nb\na' \
  "$(/usr/bin/awk 'BEGIN { c = "echo fleet; echo finch"; c | getline a; c | getline b
    printf "%s %s %d ", a, b, system("exit 3"); print close(c)
    print "b\na" | "cat"; close("cat") }')"
same "ENVIRON and -v" 'finch a\tb' \
  "$(FLEET_FINCH=finch /usr/bin/awk -v 'x=a\tb' 'BEGIN { print ENVIRON["FLEET_FINCH"], x }')"
same "srand and rand" '1 1 1 1 1 7' \
  "$(/usr/bin/awk 'BEGIN { first = srand(7); a = rand(); b = rand(); srand(7)
    print first, (a == rand()), (a != b), (a >= 0 && a < 1), (b < 1), srand() }')"
same "math" '1.4142 2.7183 3.1416 -3' \
  "$(/usr/bin/awk 'BEGIN { printf "%.4f %.4f %.4f %d\n", sqrt(2), exp(1), atan2(0, -1), int(-3.7) }')"
echo "awk one-liners passed"
