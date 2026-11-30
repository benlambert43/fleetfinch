#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
set -e
work=$(mktemp -d /tmp/fleetfinch-tar.XXXXXX)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/in/folder" "$work/piped" "$work/unpacked" "$work/control"
for n in 1 2 3 4 5 6 7 8; do
  printf 'Fleet Finch checks tar %s\n' "$n"
done > "$work/in/folder/text"
ln "$work/in/folder/text" "$work/in/folder/same"
ln -s folder/text "$work/in/link"
chmod 0640 "$work/in/folder/text"
chmod 0750 "$work/in/folder"
/bin/tar -cf "$work/plain.tar" -C "$work/in" folder link
/bin/tar -tvf "$work/plain.tar" > "$work/list"
grep -q '^drwxr-x--- .* folder/$' "$work/list"
grep -q -E '^-rw-r----- .* folder/(same|text)$' "$work/list"
grep -q -E ' folder/(same|text) link to folder/(same|text)$' "$work/list"
grep -q ' link -> folder/text$' "$work/list"
cd "$work/in"
tar -cf - folder link | (cd "$work/piped" && tar -xpf -)
tar -cf - folder | (cd "$work/control" && tar -xmf - --warning=no-timestamp)
cmp "$work/in/folder/text" "$work/control/folder/text"
/bin/tar -czf "$work/packed.tar.gz" -C "$work/in" folder link
/bin/tar -tzf "$work/packed.tar.gz" > /dev/null
/bin/tar -xpf "$work/packed.tar.gz" -C "$work/unpacked"
for copy in "$work/piped" "$work/unpacked"; do
  cmp "$work/in/folder/text" "$copy/folder/text"
  inode=$(ls -i "$copy/folder/text")
  other=$(ls -i "$copy/folder/same")
  test "${inode%% /*}" = "${other%% /*}"
  test -L "$copy/link"
  cmp "$work/in/folder/text" "$copy/link"
  case $(ls -ld "$copy/folder") in drwxr-x---*) ;; *) echo "$copy/folder lost its mode"; exit 1 ;; esac
  case $(ls -l "$copy/folder/text") in -rw-r-----*) ;; *) echo "$copy/folder/text lost its mode"; exit 1 ;; esac
done
echo "tar round trip passed"
