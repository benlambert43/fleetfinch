#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-bash.XXXXXX)
trap 'rm -rf "$work"' EXIT
cat > "$work/keygen" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
  case $1 in
    -f) : > "$2"; shift ;;
  esac
  shift
done
EOF
cat > "$work/sshd" <<'EOF'
#!/bin/sh
echo "sshd $# $*"
EOF
cat > "$work/wrapper" <<EOF
#!/bin/sh

[ ! -f $work/key ] && $work/keygen -q -t rsa -f $work/key -N "" -C "" < /dev/null > /dev/null 2> /dev/null

exec $work/sshd \$@
EOF
chmod 755 "$work/keygen" "$work/sshd" "$work/wrapper"
first=$("$work/wrapper" -i < /dev/null)
test -f "$work/key"
second=$(/bin/bash "$work/wrapper" -i -d < /dev/null)
test "$first" = "sshd 1 -i"
test "$second" = "sshd 2 -i -d"
echo "bash runs the SSH wrapper"
