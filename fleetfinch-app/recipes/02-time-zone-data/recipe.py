import os
import re
import shutil
import struct

import tools

NAME = "02-time-zone-data"
VERSION = "2026f"
STOCK_VERSION = "2016e"
PAGE = "https://www.iana.org/time-zones"
RELEASES = "https://data.iana.org/time-zones/releases/"
ARCHIVES = {
  "tzdata" + VERSION + ".tar.gz": "01b4a91cec5167ed48c11e8ab78f2048cead78ce94b0cafcad0ae8c5a3044d3d",
  "tzcode" + VERSION + ".tar.gz": "5a18da01393679ef2559214dc687563f7f3d05691f6f58b7fbc0166f3e796cd6",
}
NEEDS = []
FOLDER = "/usr/share/zoneinfo.default"
DATA = [
  "africa", "antarctica", "asia", "australasia", "europe", "northamerica", "southamerica",
  "etcetera", "factory", "backward",
]
TABLES = ["zone.tab", "iso3166.tab"]
STAMP = "+VERSION"
KEPT = {
  "Canada/East-Saskatchewan": "America/Regina",
  "US/Pacific-New": "America/Los_Angeles",
  "posixrules": "America/New_York",
}
CHECK = "checks/zones.sh"
MARKER = "time zone data " + VERSION + " is in use"
READ_ONLY = "0444"
MOST_TIMES = 370
MOST_TYPES = 32
MOST_CHARS = 50
HEAD = 44
EXPECTED = re.compile(r"^  (\S+) (\d+) ([+-]\d{4})", re.M)


def stage(build):
  source = os.path.join(build.root, "source")
  for archive, sha256 in ARCHIVES.items():
    build.unpack(tools.fetch(RELEASES + archive, sha256, archive), source)
  with open(os.path.join(source, "version")) as handle:
    assert handle.read() == VERSION + "\n"
  kept = os.path.join(build.root, "kept.zi")
  with open(kept, "w") as handle:
    handle.writelines("Link\t%s\t%s\n" % (KEPT[name], name) for name in sorted(KEPT))
  build.run(["make", "CC=cc", "zic"], cwd=source, env=build.environment(CC="cc"))
  folder = os.path.join(build.stage, FOLDER.lstrip("/"))
  build.run(["./zic", "-b", "fat", "-d", folder] + DATA + [kept], cwd=source)
  for name in TABLES:
    shutil.copyfile(os.path.join(source, name), os.path.join(folder, name))
  with open(os.path.join(folder, STAMP), "w") as handle:
    handle.write(VERSION + "\n")


def counts(data):
  assert data[:4] == b"TZif"
  return struct.unpack(">6l", data[20:HEAD])


def offset_at(data, when):
  times = counts(data)[3]
  moments = struct.unpack(">%dl" % times, data[HEAD:HEAD + 4 * times])
  kinds = data[HEAD + 4 * times:HEAD + 5 * times]
  passed = [kind for moment, kind in zip(moments, kinds) if moment <= when]
  start = HEAD + 5 * times + 6 * (passed[-1] if passed else 0)
  return struct.unpack(">l", data[start:start + 4])[0]


def written(offset):
  sign = "-" if offset < 0 else "+"
  return sign + "%02d%02d" % (abs(offset) // 3600, abs(offset) % 3600 // 60)


def build(out, here):
  with open(os.path.join(here, "stock.txt")) as handle:
    stock = set(handle.read().split())
  with tools.Tree(NAME) as stage:
    folder = os.path.join(stage, FOLDER.lstrip("/"))
    made = set()
    for base, _, names in os.walk(folder):
      made.update(os.path.relpath(os.path.join(base, name), folder) for name in names)
    if stock - made:
      raise SystemExit(VERSION + " does not make " + ", ".join(sorted(stock - made)))
    links = tools.take(stage, out, [FOLDER + "/*"])
  assert not links
  root = os.path.join(out, "files", FOLDER.lstrip("/"))
  zones = sorted(made - set(TABLES) - {STAMP})
  for name in zones:
    with open(os.path.join(root, name), "rb") as handle:
      isut, isstd, leaps, times, types, chars = counts(handle.read())
    if times > MOST_TIMES or not 0 < types <= MOST_TYPES or chars > MOST_CHARS or leaps:
      raise SystemExit(name + " holds more in its 32-bit data than iOS 9 reads")
    assert isut in (0, types) and isstd in (0, types)

  with open(os.path.join(here, "zones.sh")) as handle:
    script = handle.read()
  expected = EXPECTED.findall(script)
  assert expected and VERSION in script and MARKER in script
  for zone, when, offset in expected:
    with open(os.path.join(root, zone), "rb") as handle:
      found = written(offset_at(handle.read(), int(when)))
    if found != offset:
      raise SystemExit(CHECK + " expects " + offset + " for " + zone + " at " + when + ", and " +
                       VERSION + " says " + found)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, "zones.sh"), os.path.join(out, CHECK))
  tools.inspect(out)

  rank = {FOLDER + "/" + name: 1 for name in TABLES}
  rank[FOLDER + "/" + STAMP] = 2
  files = tools.listed(out, modes={path: READ_ONLY for path in rank})
  new = sorted(made - stock)
  tools.write_manifest(out, {
    "id": "time-zone-data",
    "title": "Time zone data",
    "version": VERSION,
    "about": (
      "The rules of tz release %s for %d zone names, %d of them new since %s, written in the "
      "full form iOS 9 reads to %s, where /usr/share/zoneinfo leads, with zone.tab, iso3166.tab "
      "and +VERSION, for the C library's time functions and the programs that use them. "
      "Foundation and the apps take their rules from ICU's own copy, %s, inside its data file, "
      "which this upgrade leaves as it is."
      % (VERSION, len(zones), len(new), STOCK_VERSION, FOLDER, STOCK_VERSION)
    ),
    "source": ", ".join(ARCHIVES) + ", " + PAGE,
    "needs": [],
    "upgrades": [],
    "files": sorted(files, key=lambda each: (rank.get(each["path"], 0), each["path"])),
    "links": [],
    "removes": [],
    "restarts": [],
    "checks": [{"kind": "script", "path": CHECK, "prints": MARKER}],
  })
  print("  time zone data %s: %d zones in %s, new since %s: %s" % (
    VERSION, len(zones), FOLDER, STOCK_VERSION, ", ".join(new)))
