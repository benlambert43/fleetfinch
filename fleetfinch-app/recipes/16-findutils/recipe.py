import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "16-findutils"
VERSION = "4.11.0"
PAGE = "https://www.gnu.org/software/findutils/"
ARCHIVE = "findutils-" + VERSION + ".tar.xz"
URL = "https://ftp.gnu.org/gnu/findutils/" + ARCHIVE
SHA256 = "bfd19cb06cc71f3352d567e90284d8cdac02ac89774bbeadf0b533b0c11432fd"
NEEDS = []
PATCHES = ["updatedb-without-sort.patch"]
STOCK = "4.2.33"
DATABASE = "/var/cache/findutils"
SORT = "/usr/bin/sort"
PARTS = ["gl", "lib", "find", "xargs", "locate"]
INSTALLED = ["find", "xargs", "locate"]
FIND = "/usr/bin/find"
PROGRAMS = [FIND, "/usr/bin/xargs", "/usr/bin/locate", "/usr/libexec/frcode"]
SCRIPT = "/usr/bin/updatedb"
LEFT = ["code", "bigram"]
SETTINGS = ["ARFLAGS=crS", "SORT_SUPPORTS_Z=true"]
CHECK = "walk.sh"
PASSED = "findutils check passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  env = build.environment(ac_cv_path_SORT=SORT)
  build.configure(
    source, "--prefix=/usr", "--localstatedir=" + DATABASE, "--disable-nls",
    "--disable-year2038", "--disable-rpath", "--without-selinux",
    "--disable-dependency-tracking", env=env,
  )
  for part in PARTS:
    build.make(os.path.join(source, part), *SETTINGS, env=env)
  for part in INSTALLED:
    build.install(os.path.join(source, part), "install-exec", *SETTINGS, env=env)


def script_last(entry):
  return (entry["path"] == SCRIPT, entry["path"])


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, PROGRAMS + [SCRIPT])
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "findutils",
    "title": "findutils",
    "version": VERSION,
    "about": (
      "GNU findutils %s in place of %s: find, xargs, locate and updatedb in /usr/bin and frcode "
      "in /usr/libexec. updatedb writes its LOCATE02 database to %s/locatedb as before, sorted "
      "with sort -z once the coreutils upgrade has put sort on the device and unsorted while it "
      "has none, and the old %s, which findutils no longer has, stay in /usr/libexec."
      % (VERSION, STOCK, DATABASE, " and ".join(LEFT))
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["findutils"],
    "files": sorted(tools.listed(out), key=script_last),
    "links": [],
    "checks": [
      {"kind": "runs", "program": FIND, "arguments": ["--version"],
       "prints": "find (GNU findutils) " + VERSION, "status": 0},
      {"kind": "runs", "program": FIND,
       "arguments": ["/tmp", "-maxdepth", "0", "-printf", "%y%Y %p %l\\n"],
       "prints": "ld /tmp private/var/tmp", "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  findutils %s: %s" % (VERSION, ", ".join(PROGRAMS + [SCRIPT])))
