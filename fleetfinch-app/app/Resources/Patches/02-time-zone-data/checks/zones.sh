read -r found </usr/share/zoneinfo/+VERSION
if [ "$found" != 2026f ]; then
  echo "/usr/share/zoneinfo/+VERSION says ${found:-nothing}, not 2026f"
  exit 1
fi
wrong=0
set -- \
  America/Sao_Paulo 1736942400 -0300 \
  Europe/Istanbul 1736942400 +0300 \
  Asia/Tehran 1751371200 +0330 \
  America/Mexico_City 1751371200 -0600 \
  Pacific/Fiji 1768478400 +1200 \
  America/Havana 1794744000 -0400 \
  Asia/Gaza 1743854400 +0200 \
  America/Santiago 1776686400 -0400 \
  America/Ciudad_Juarez 1751371200 -0600 \
  Europe/Kyiv 1751371200 +0300 \
  America/Denver 1751371200 -0600 \
  America/Denver 1768478400 -0700
while [ $# -ge 3 ]; do
  offset=$(TZ=$1 /bin/date -d "@$2" +%z 2>&1)
  if [ "$offset" != "$3" ]; then
    echo "$1 at $2 is $offset by /bin/date, not $3"
    wrong=1
  fi
  shift 3
done
if [ $wrong -ne 0 ]; then
  exit 1
fi
echo "time zone data 2026f is in use"
