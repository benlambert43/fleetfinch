import os
import shutil

import tools

NAME = "24-uikittools-ng"
VERSION = "2.1.8"
PAGE = "https://github.com/ProcursusTeam/uikittools-ng"
ARCHIVE = "uikittools-ng-" + VERSION + ".tar.gz"
URL = PAGE + "/archive/refs/tags/v" + VERSION + ".tar.gz"
SHA256 = "694fdc49582c1b3921cf36377de7e82b5f5d5801da38a30ccbc0e1d5593c0561"
NEEDS = []
HERE = os.path.dirname(os.path.abspath(__file__))
STOCK = "1.1.12"
FOLDER = "/usr/bin/"
PATCHES = ["uicache.diff", "uiopen.diff", "sbdidlaunch.diff", "locale.diff", "gssc.diff"]
WANTED = [
  "ent.plist", "gssc.h", "info", "ldrestart.c", "mgask.m", "mgask.plist", "sbdidlaunch.c",
  "sbreload-launchd.c", "sbreload.m", "sbreload.plist", "uicache.m", "uicache.plist", "uiopen.m",
  "uiopen.plist",
]
INFO = [
  "info/deviceinfo.c", "info/ecid.m", "info/uid.m", "info/serial.m", "info/locale.m",
  "info/cfversion.c",
]
GESTALT = ["-framework", "CoreFoundation", "-framework", "Foundation", "-lMobileGestalt"]
SERVICES = ["-framework", "Foundation", "-framework", "MobileCoreServices"]
PROGRAMS = [
  ("cfversion", INFO, GESTALT, "ent.plist"),
  ("gssc", ["mgask.m"], GESTALT, "mgask.plist"),
  ("ldrestart", ["ldrestart.c"], [], "ent.plist"),
  ("sbdidlaunch", ["sbdidlaunch.c"], ["-framework", "CoreFoundation"], "ent.plist"),
  ("sbreload", ["sbreload.m", "sbreload-launchd.c"], ["-framework", "Foundation"], "sbreload.plist"),
  ("uicache", ["uicache.m"], SERVICES, "uicache.plist"),
  ("uiopen", ["uiopen.m"], SERVICES, "uiopen.plist"),
]
COPIES = {"uiduid": "cfversion"}
NAMES = sorted([each[0] for each in PROGRAMS] + list(COPIES))
FLAGS = ["-fobjc-arc", "-DNLS=0", "-Wno-unguarded-availability-new", "-I."]
ENTITLEMENTS = "entitlements"
KEPT = "iomfsetgamma"
CHECK = "prints.sh"
PASSED = "cfversion, uiduid and gssc passed"


def stage(build):
  source = os.path.join(build.root, "source")
  tools.unpack(tools.fetch(URL, SHA256, ARCHIVE), source, WANTED)
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  os.makedirs(os.path.join(source, "xpc"))
  shutil.copyfile(os.path.join(HERE, "xpc.h"), os.path.join(source, "xpc", "xpc.h"))
  programs = os.path.join(build.stage, FOLDER.strip("/"))
  entitlements = os.path.join(build.stage, ENTITLEMENTS)
  os.makedirs(programs)
  os.makedirs(entitlements)
  for name, sources, libraries, plist in PROGRAMS:
    build.run(["ios-cc"] + FLAGS + build.cflags + sources +
              ["-o", os.path.join(programs, name)] + libraries, cwd=source)
    shutil.copyfile(os.path.join(source, plist), os.path.join(entitlements, name + ".plist"))
  for name, original in COPIES.items():
    shutil.copy(os.path.join(programs, original), os.path.join(programs, name))
    shutil.copyfile(os.path.join(entitlements, original + ".plist"),
                    os.path.join(entitlements, name + ".plist"))


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [FOLDER + name for name in NAMES])
    tools.seal(out, entitlements={
      FOLDER + name: os.path.join(stage, ENTITLEMENTS, name + ".plist") for name in NAMES
    })
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "uikittools-ng",
    "title": "uikittools-ng",
    "version": VERSION,
    "about": (
      "uicache, uiopen, sbreload, sbdidlaunch and ldrestart from uikittools-ng %s in %s in "
      "place of those of uikittools %s, with its deviceinfo as cfversion and uiduid and its "
      "mgask as gssc, changed where iOS 9.3.5 lacks what they call; uicache with no option "
      "still rebuilds the whole list of apps. The old %s stays, since uikittools-ng has "
      "nothing like it." % (VERSION, FOLDER.rstrip("/"), STOCK, KEPT)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["uikittools"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "runs", "program": FOLDER + "uicache", "arguments": ["--help"],
       "prints": "--unregister <path>", "status": 0},
      {"kind": "runs", "program": FOLDER + "uiopen", "arguments": ["--help"],
       "prints": "Open URLs and open iOS applications by bundle ID", "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  uikittools-ng %s: %s in %s, %s kept" % (VERSION, ", ".join(NAMES), FOLDER.rstrip("/"),
                                                     KEPT))
