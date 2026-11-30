#!/bin/sh
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
version=$(/usr/bin/cfversion 2>&1) || { echo "cfversion failed"; exit 1; }
case "$version" in
  [0-9][0-9][0-9][0-9].[0-9][0-9]) ;;
  *) echo "cfversion printed $version"; exit 1 ;;
esac
if [ "${version%.*}" -lt 1240 ]; then
  echo "cfversion printed $version, which is older than iOS 9"
  exit 1
fi
identifier=$(/usr/bin/uiduid 2>&1) || { echo "uiduid failed"; exit 1; }
case "$identifier" in
  "" | *[!0-9A-Fa-f-]*) echo "uiduid printed no device identifier"; exit 1 ;;
esac
answers=$(/usr/bin/gssc ProductType ProductVersion 2>/dev/null) || { echo "gssc failed"; exit 1; }
case "$answers" in
  *"ProductType: "?*"ProductVersion: "[0-9]*) ;;
  *) echo "gssc printed no product type and version"; exit 1 ;;
esac
echo "cfversion, uiduid and gssc passed"
