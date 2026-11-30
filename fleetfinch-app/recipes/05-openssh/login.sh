dir=$(mktemp -d /tmp/fleetfinch-openssh.XXXXXX) || exit 1
trap 'rm -rf "$dir"' 0
fail() {
  echo "$1"
  cat "$dir/log" 2>/dev/null
  exit 1
}
/usr/bin/ssh-keygen -q -t ed25519 -N '' -C fleetfinch-check -f "$dir/key" >"$dir/log" 2>&1 ||
  fail "ssh-keygen could not make a key"
cp "$dir/key.pub" "$dir/authorized_keys" || fail "the key could not be copied"
{
  echo "AuthorizedKeysFile $dir/authorized_keys"
  echo "StrictModes no"
  cat /etc/ssh/sshd_config
} >"$dir/sshd_config" || fail "the settings could not be written"
{
  printf 'check '
  /usr/bin/ssh-keygen -y -f /etc/ssh/ssh_host_rsa_key
} >"$dir/known_hosts" 2>"$dir/log" || fail "the RSA host key could not be read"
set -- -F none -i "$dir/key" -o IdentitiesOnly=yes -o BatchMode=yes \
  -o PreferredAuthentications=publickey -o StrictHostKeyChecking=yes \
  -o "UserKnownHostsFile=$dir/known_hosts" -o GlobalKnownHostsFile=/dev/null \
  -o HostKeyAlias=check -o "ProxyCommand=/usr/sbin/sshd -i -f $dir/sshd_config"
said=$(/usr/bin/ssh "$@" -n -T -l root check 'echo login-$((6 * 7))' 2>"$dir/log") ||
  fail "ssh could not log in through sshd -i"
[ "$said" = "login-42" ] || fail "the command printed $said"
printf 'fleetfinch %s\n' "$dir" >"$dir/sent"
printf 'put %s %s\nget %s %s\n' "$dir/sent" "$dir/stored" "$dir/stored" "$dir/back" >"$dir/batch"
/usr/bin/sftp "$@" -b "$dir/batch" root@check >"$dir/log" 2>&1 || fail "sftp did not finish"
cmp -s "$dir/sent" "$dir/back" || fail "sftp brought back something else"
echo "logged in through sshd -i with the RSA host key, ran a command and copied a file over sftp"
